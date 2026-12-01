# 🗂️ TRIAGEM DA LIFE: a regra que põe cada conversa em UMA fila. Função pura: recebe os fatos
# (Crm::LifeTriage::Facts::Fact) e o contexto da conta (Crm::LifeTriage::Context) e devolve um Item. Não lê banco.
#
# Ordem (a primeira que casa vence):
#   1. encerrada        etiqueta de parada/perda, cartão em "Sem Interesse" ou leitura do follow-up recusou/encerrada
#   2. para_voce        a IA pediu gente e nenhuma pessoa respondeu; ou o cliente falou por último com a IA parada
#                       (equipe assumiu, IA desligada de vez)
#   3. fechou           cliente da casa (contrato, instalação, pós-venda) sem nada esperando resposta
#   4. follow_up        pediu um tempo; ou a última fala do cliente é só cortesia (obrigado, ok, 👍, votos) depois de
#                       a LIFE já ter falado; ou a empresa falou por último e o cliente está calado há 3 h ou mais
#   5. ia_cuidando      a IA (ou uma pessoa) está no meio da conversa
#   6. sem_atendimento  o resto: o cliente falou por último e ninguém é dono da conversa
#
# Temperatura (só nas filas de trabalho), a mesma do Meu Painel 3: minutos de HORÁRIO COMERCIAL esperando.
#   quente  até 4 h úteis, ou até 1 dia útil para quem já passou do orçamento (perto de fechar)
#   morno   até 3 dias úteis (5 perto de fechar)
#   frio    depois disso
class Crm::LifeTriage::Classifier # rubocop:disable Metrics/ClassLength
  CLINIC_TALKING = 3.hours
  CLIENT_GRACE = 15.minutes
  BUSINESS_DAY = 540 # minutos que o Meu Painel 3 conta como um dia útil (a mesma régua, para as duas telas concordarem)
  HOT = 240
  WARM_DAYS = 3
  WARM_DAYS_FUNDO = 5

  PAUSE_TEAM_REASONS = Crm::ResponderAutoResumeJob::REASONS
  TEMP_RANK = { 'quente' => 0, 'morno' => 1, 'frio' => 2 }.freeze

  ROTULOS = {
    'ninguem_respondeu' => 'Ninguém respondeu', 'ia_chamou' => 'A IA chamou você', 'com_a_equipe' => 'Com a equipe',
    'ia_desligada' => 'IA desligada',
    'ia_conversando' => 'IA conversando', 'equipe_conversando' => 'Equipe conversando',
    'sem_resposta' => 'Sem resposta', 'adiou' => 'Pediu um tempo', 'cortesia' => 'Só agradeceu',
    'recusou' => 'Não quis', 'encerrada' => 'Conversa encerrada',
    'so_ia' => 'Só com a IA', 'com_pessoa' => 'Com uma pessoa'
  }.freeze

  RESUMOS = {
    'ia_chamou' => 'A IA pediu uma pessoa nesta conversa e ninguém respondeu ainda.',
    'com_a_equipe' => 'Uma pessoa da equipe assumiu a conversa e o cliente está esperando resposta.',
    'ia_desligada' => 'A IA está desligada para este cliente e ele está esperando resposta.',
    'ia_conversando' => 'A IA está conversando com o cliente.',
    'equipe_conversando' => 'Uma pessoa da equipe está conversando com o cliente.',
    'adiou' => 'O cliente pediu um tempo; a LIFE chama de volta.',
    'sem_resposta' => 'A LIFE falou por último e o cliente ainda não respondeu.',
    'cortesia' => 'O cliente só agradeceu ou se despediu. Não há pergunta esperando resposta.',
    'recusou' => 'O cliente disse que não quer.',
    'encerrada' => 'A conversa foi encerrada.',
    'so_ia' => 'Cliente da casa. Fechou só com a IA, sem nenhuma pessoa.',
    'com_pessoa' => 'Cliente da casa. Fechou com a ajuda de uma pessoa da equipe.'
  }.freeze

  Item = Struct.new(
    :fact, :fila, :sub, :etapa, :etapa_nome, :etapa_key, :etapa_cor, :funil, :fundo, :status, :motivo, :rotulo, :precisa_gente, :resumo,
    :desde, :minutos, :temperatura, :temperatura_motivo, :quem_falou, :ia_ativa, :proximo_toque, :visto_por, :visto_at,
    keyword_init: true
  ) do
    def working?
      Crm::LifeTriage::WORKING.include?(fila)
    end

    def seen?
      status == 'visto'
    end

    def teve_pessoa
      fact.teve_pessoa == true
    end
  end

  # [temperatura, o porquê em palavras]
  def self.temperature_for(minutes, fundo) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    if minutes <= HOT || (fundo && minutes <= BUSINESS_DAY)
      ['quente', fundo ? 'perto de fechar e esperando há menos de 1 dia útil' : 'esperando há menos de 4 horas úteis']
    elsif minutes <= WARM_DAYS * BUSINESS_DAY || (fundo && minutes <= WARM_DAYS_FUNDO * BUSINESS_DAY)
      ['morno', fundo ? 'perto de fechar, esperando há até 5 dias úteis' : 'esperando há até 3 dias úteis']
    else
      ['frio', 'esperando há mais tempo: vale retomar com cuidado']
    end
  end

  # "5 min", "2 h", "3 dias" (tempo de relógio)
  def self.clock(minutes)
    minutes = [minutes.to_f, 0.0].max.round
    return "#{minutes} min" if minutes < 60

    hours = (minutes / 60.0).round
    hours < 48 ? "#{hours} h" : "#{(hours / 24.0).round} dias"
  end

  def initialize(context)
    @ctx = context
  end

  # nil = fora da triagem
  def call(fact)
    return nil if excluded?(fact)

    stage = @ctx.stage(fact.stage_id) || {}
    key = stage[:key] || 'sem'
    item = Item.new(fact: fact, ia_ativa: ai_active?(fact), quem_falou: fact.last_kind, etapa_nome: stage[:nome],
                    etapa_cor: stage[:cor], funil: stage[:funil],
                    etapa_key: key, fundo: Crm::LifeTriage::Context::FUNDO_KEYS.include?(key))
    place(item, fact)
    item.etapa = Crm::LifeTriage::Context::ETAPA_BY_KEY[key] || (fact.quote_entered ? 'orcamento' : 'novo_contato')
    finish(item, fact)
  end

  # simulada, celular de teste, contato de parceiro, ou conversa sem nenhuma mensagem pública
  def excluded?(fact)
    fact.simulated || fact.test_contact || fact.last_public_id.nil? || @ctx.excluded_contact_ids.include?(fact.contact_id)
  end

  private

  # ── a fila ──────────────────────────────────────────────────────────────
  def place(item, fact)
    closed(item, fact) || for_you(item, fact) || won(item, fact) || parked(item, fact) || caring(item, fact) || nobody(item, fact)
  end

  def set(item, fila, sub: nil, motivo: nil, desde: nil, proximo: nil) # rubocop:disable Metrics/ParameterLists
    item.fila = fila
    item.sub = sub
    item.motivo = motivo || sub
    item.desde = desde
    item.proximo_toque = proximo
    item
  end

  # 1. encerrada
  def closed(item, fact) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    labels = fact.labels
    refused_label = labels.include?(Crm::FollowupClosure::REFUSAL_LABEL)
    stop_label = labels.include?('nao_perturbe') || labels.any? { |l| l.start_with?('perda_') }
    lost_stage = item.etapa_key == Crm::LifeTriage::Context::LOST_KEY
    reading = valid_reading(fact)
    return nil unless stop_label || lost_stage || %w[recusou encerrada].include?(reading['situacao'])

    sub = refused_label || lost_stage || reading['situacao'] == 'recusou' ? 'recusou' : 'encerrada'
    set(item, 'encerrada', sub: sub, desde: parse_time(reading['at']) || last_public_at(fact))
  end

  # 2. para você (precisa de gente)
  def for_you(item, fact)
    return set(item, 'para_voce', motivo: 'ia_chamou', desde: fact.request_at) if fact.request_at
    return nil unless client_last?(fact)

    motivo = stopped_ai_motivo(fact)
    motivo && set(item, 'para_voce', motivo: motivo, desde: fact.last_in_at)
  end

  # a IA está parada nesta conversa por um motivo que chama gente?
  def stopped_ai_motivo(fact)
    return 'ia_desligada' if fact.blocked

    wa = fact.wa_state
    ig = fact.ig_state
    reason = (wa['paused'] && wa['reason'].to_s) || (ig['paused'] && ig['reason'].to_s)
    PAUSE_TEAM_REASONS.include?(reason) || wa['urgente'] ? 'com_a_equipe' : nil
  end

  # 3. fechou (cliente da casa, sem nada esperando)
  def won(item, fact)
    return nil unless Crm::LifeTriage::Context::WON_KEYS.include?(item.etapa_key) && !client_last?(fact)

    set(item, 'fechou', sub: fact.teve_pessoa ? 'com_pessoa' : 'so_ia', desde: last_public_at(fact))
  end

  # 4. em follow-up (estacionada, ninguém precisa agir agora)
  def parked(item, fact)
    reading = valid_reading(fact)
    if reading['situacao'] == 'adiada'
      return set(item, 'follow_up', sub: 'adiou', desde: parse_time(reading['at']) || last_public_at(fact),
                                    proximo: parse_time(reading['reativar_em']))
    end
    return set(item, 'follow_up', sub: 'cortesia', desde: fact.last_in_at) if fact.courtesy
    return nil unless clinic_last?(fact) && fact.last_out_at && fact.last_out_at <= @ctx.now - CLINIC_TALKING

    set(item, 'follow_up', sub: 'sem_resposta', desde: fact.last_out_at)
  end

  # 5. IA (ou uma pessoa) cuidando
  def caring(item, fact) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    clinic_recent = clinic_last?(fact) && fact.last_out_at && fact.last_out_at > @ctx.now - CLINIC_TALKING
    client_recent = client_last?(fact) && fact.last_in_at && fact.last_in_at > @ctx.now - CLIENT_GRACE
    return set(item, 'ia_cuidando', sub: 'ia_conversando', desde: last_public_at(fact)) if item.ia_ativa && client_recent
    return nil unless clinic_recent

    set(item, 'ia_cuidando', sub: fact.last_kind == 'equipe' ? 'equipe_conversando' : 'ia_conversando', desde: fact.last_out_at)
  end

  # 6. sem atendimento
  def nobody(item, fact)
    set(item, 'sem_atendimento', motivo: 'ninguem_respondeu', desde: fact.last_in_at || fact.last_activity_at)
  end

  # ── acabamento: rótulo, resumo, temperatura, visto ──────────────────────
  def finish(item, fact)
    item.rotulo = ROTULOS[item.motivo] || item.motivo
    item.precisa_gente = item.working?
    item.resumo = resumo(item, fact)
    if item.working?
      temperature(item)
      seen(item, fact)
    else
      item.status = item.fila
    end
    item
  end

  def resumo(item, fact)
    return RESUMOS[item.motivo] || item.rotulo unless item.fila == 'sem_atendimento'
    return 'O cliente ainda não escreveu.' if fact.last_in_at.nil?

    who = fact.last_out_at.nil? ? 'e a LIFE nunca respondeu' : 'e ninguém respondeu'
    "O cliente escreveu há #{self.class.clock((@ctx.now - fact.last_in_at) / 60.0)} #{who}."
  end

  def temperature(item)
    desde = item.desde || @ctx.now
    minutes = Crm::TeamResponse.business_minutes(desde, @ctx.now)
    item.minutos = minutes
    item.temperatura, item.temperatura_motivo = self.class.temperature_for(minutes, item.fundo)
  end

  # visto pela triagem: o carimbo vale enquanto a última mensagem pública é a mesma
  def seen(item, fact)
    stamp = fact.triagem
    if stamp.present? && stamp['msg'].to_i == fact.last_public_id
      item.status = 'visto'
      item.visto_por = stamp['visto_por']
      item.visto_at = stamp['visto_at']
    else
      item.status = 'aberto'
    end
  end

  # ── sinais ──────────────────────────────────────────────────────────────
  # leitura do follow-up que vale para o silêncio ATUAL (a 'key' é o id da última fala real da empresa)
  def valid_reading(fact)
    data = fact.leitura
    data.present? && data['key'].to_i == fact.last_clinic_id.to_i ? data : {}
  end

  # 🤖 um atendente de IA está ATIVO nesta conversa? Ligado, ao vivo agora, cobre a caixa e a coluna (ou o "sem
  # cartão"), conversa aberta, sem pausa e sem "IA desligada de vez". Na LIFE a pausa por atendimento humano some
  # sozinha (Crm::ResponderAutoResumeJob), então pausa gravada = IA parada agora.
  def ai_active?(fact)
    return false if fact.blocked || !fact.open || fact.wa_state['paused']

    @ctx.ai_covers?(fact.inbox_id, fact.stage_id)
  end

  # o cliente falou por último E espera resposta (cortesia depois de a LIFE falar não é espera)
  def client_last?(fact)
    fact.last_kind == 'cliente' && !fact.courtesy
  end

  def clinic_last?(fact)
    fact.last_kind.present? && fact.last_kind != 'cliente'
  end

  def last_public_at(fact)
    [fact.last_in_at, fact.last_out_at].compact.max || fact.last_activity_at
  end

  def parse_time(value)
    return nil if value.blank?
    return value.in_time_zone if value.respond_to?(:in_time_zone) && !value.is_a?(String)

    Time.zone.parse(value.to_s)
  rescue ArgumentError, TypeError
    nil
  end
end
