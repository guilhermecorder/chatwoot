# 📡 RADAR DO AGENDAMENTO (item 434, 30/11/2026). Pedido do Guilherme: "a gente
# precisa passar esse radar na coluna de Envio de Orçamento para poder sempre
# conduzir essas pessoas… a inteligência passa 2, 3 vezes por dia, 8 da manhã,
# 11 da manhã, 2 da tarde, talvez 6 da tarde… ela olha, entende, termina de
# conduzir. Se for para agendar, já agenda. Se for para finalizar a conversa,
# realmente finaliza".
#
# O que é: PASSADAS em horário fixo (padrão 08:00, 11:00, 14:00 e 18:00 de São
# Paulo, dias úteis) sobre as conversas das colunas do Atendente de Agendamento
# em que o paciente falou nos últimos dias e ainda não tem consulta. Em cada
# conversa quem decide é a IA LENDO A CONVERSA INTEIRA (não regra de texto) e
# devolve um veredito:
#   agendar_agora  o paciente já escolheu dia, hora e unidade e nada foi gravado
#   retomar        parou na oferta, numa dúvida ou a um passo
#   encerrar       disse que não quer / resolveu em outro lugar
#   adiou          pediu um tempo (com a data, se ele deu)
#   equipe         precisa de uma pessoa (caso clínico, encaixe, pediu humano)
#   nada           conversa andando, equipe conduzindo ou nada pendente
#
# Peças:
#   Crm::SchedulingRadar::Reader  a leitura por IA (veredito estruturado e conferido)
#   Crm::SchedulingRadar::Pass    a passada de uma conta (lê, decide, age ou só registra)
#   Crm::SchedulingRadarJob       roda a passada (chamado pelo cron do vigia, a cada 15 min)
#   este módulo                   configuração, horários, resumo da conversa e carimbos
#
# Onde fica guardado (sem migration):
#   conversation.additional_attributes['cevico_radar_agendamento'] = a última leitura
#     (o que a IA leu, o que decidiu, o que foi feito, custo) + as 5 anteriores
#   ai_config['scheduling_radar']        = configuração (desligado por padrão)
#   ai_config['scheduling_radar_state']  = placar das passadas e contadores do dia
#
# CONVIVÊNCIA (quem faz o quê, para ninguém mandar duas mensagens ao mesmo paciente):
#   Resgate (5 min)      paciente com a última palavra sem resposta, até 2 h: devolve ao Atendente.
#   Follow-up (2 min)    primeiro toque rápido (15 min) e etapas longas (7 e 30 dias). Com o radar
#                        ATIVO na coluna, as cutucadas de texto do meio (3 h, 13 h, 20 h) não saem.
#   Radar (4 passadas)   lê a conversa e conduz: retoma, agenda, encerra, anota o adiamento ou chama
#                        a equipe. A leitura dele fica no MESMO lugar da leitura do follow-up
#                        (Crm::FollowupClosure), então os robôs obedecem ao que o radar leu.
#   Vigia (15 min)       com o radar ligado, as regras de texto ficam em repouso: o vigia só fecha os
#                        casos que se resolveram (consulta gravada, equipe assumiu, paciente voltou) e
#                        confere se a retomada pedida saiu. A lista "Quase agendou" é a mesma.
#
# Quem NUNCA entra: caixa de parceiro (Oftalmofácil), simulador, celular de teste
# da equipe, IA desligada de vez, etiqueta de parada, quem já tem consulta.
module Crm::SchedulingRadar # rubocop:disable Metrics/ModuleLength
  module_function

  W = Crm::SchedulingWatch
  TZ = W::TZ
  KEY = 'cevico_radar_agendamento'.freeze
  CONFIG_KEY = 'scheduling_radar'.freeze
  STATE_KEY = 'scheduling_radar_state'.freeze
  AGENT_KEY = 'radar_agendamento'.freeze # chave do leitor no "Gasto da IA"
  NAME = 'Radar do agendamento'.freeze
  # marca da mensagem modelo enviada pelo radar (o follow-up e a leitura a reconhecem)
  MESSAGE_MARK = 'cevico_radar_agendamento'.freeze

  MODES = %w[sombra ativo].freeze
  DEFAULT_TIMES = %w[08:00 11:00 14:00 18:00].freeze
  DEFAULT_MODEL = 'gpt-6-luna'.freeze
  DEFAULT_TEMPLATE = 'retomar_agendamento'.freeze
  HOURS = (8...20) # o radar só passa e só manda mensagem entre 8h e 20h de São Paulo
  PASS_GRACE = 90.minutes     # a rodada do cron atrasou? a passada das 11h ainda sai até 12h30
  TAKEOVER_GRACE = 60.minutes # tempo que a passada tem para terminar antes de as cutucadas voltarem
  PASSES_KEPT = 40
  HISTORY_KEPT = 5
  FIRST_TOUCH_HOURS = 1.0 # etapa do follow-up com prazo menor que isto = "primeiro toque" (continua saindo)
  TRANSCRIPT_SCAN = 160   # mensagens lidas do banco por conversa
  TRANSCRIPT_LINES = 70   # falas que vão para a IA (as mais recentes)
  TRANSCRIPT_CHARS = 14_000
  LINE_CHARS = 600
  LIST_LIMIT = 200

  # veredito → rótulo da tela, tipo do caso na lista "Quase agendou" (nil = não vira caso)
  VEREDITOS = {
    'agendar_agora' => { rotulo: 'Escolheu o horário e não foi gravado', caso: 'sistema', curto: 'com horário escolhido sem gravar' },
    'retomar' => { rotulo: 'Parou no meio do agendamento', caso: 'sistema', curto: 'parados no meio do agendamento' },
    'equipe' => { rotulo: 'Precisa de uma pessoa da equipe', caso: 'equipe', curto: 'esperando uma pessoa da equipe' },
    'encerrar' => { rotulo: 'Encerrar: não quer', caso: nil, curto: 'encerrados' },
    'adiou' => { rotulo: 'Adiou: chamar de volta', caso: nil, curto: 'adiados' },
    'nada' => { rotulo: 'Nada a fazer', caso: nil, curto: 'sem ação' }
  }.freeze
  # o que o radar fez (ou faria, na sombra) com a conversa
  ACOES = {
    'agendar' => 'Devolveu ao Atendente para agendar',
    'retomou' => 'Devolveu ao Atendente para retomar',
    'modelo' => 'Enviou a mensagem modelo',
    'precisa_modelo' => 'Fora das 24 h e sem modelo aprovado',
    'tarefa' => 'Abriu tarefa para a equipe',
    'encerrou' => 'Encerrou (os lembretes param)',
    'adiou' => 'Anotou a chamada de volta',
    'aguardando' => 'Aguardando a vez',
    'limite' => 'Já foi chamado: não insiste',
    'nada' => 'Nada a fazer'
  }.freeze
  # chave → [padrão, mínimo, máximo]
  LIMITS = {
    'days' => [7, 1, 30],                # alcance: fala do paciente nos últimos N dias
    'quiet_minutes' => [45, 15, 240],    # conversa com mensagem há menos que isto = "andando"
    'team_hours' => [3, 1, 72],          # equipe falou há menos que isto = "equipe conduzindo"
    'resumes_per_day' => [1, 0, 3],      # retomadas por conversa por dia
    'messages_per_inbox' => [30, 0, 200], # teto diário de mensagens do radar por caixa
    'bookings_per_day' => [15, 0, 100],  # teto diário de conversas devolvidas para AGENDAR
    'templates_per_pass' => [5, 0, 30],  # mensagens modelo por caixa em cada passada
    'template_days' => [7, 1, 60],       # no máximo um modelo por conversa a cada N dias
    'reads_per_pass' => [200, 20, 600]   # leituras da IA por passada
  }.freeze
  TASK_CAP = 30                # tarefas abertas pelo radar por dia
  MAX_RESUMES_PER_SILENCE = 1  # retomadas da IA por silêncio do paciente (depois, só a mensagem modelo)

  Entry = Struct.new(:id, :who, :text, :at, keyword_init: true)
  View = Struct.new(:falas, :fingerprint, :last_in, :last_real_at, :last_team_at, keyword_init: true)

  WHO_LABELS = {
    paciente: 'PACIENTE', ia: 'ATENDENTE (IA)', equipe: 'EQUIPE (pessoa)', rotina: 'EQUIPE (mensagem padrão, sem conteúdo)',
    nota_equipe: 'NOTA INTERNA DA EQUIPE', auto: 'AUTOMÁTICA (modelo, lembrete ou cutucada)', nota_agendou: 'SISTEMA',
    nota_humano: 'SISTEMA'
  }.freeze
  WEEKDAYS = %w[dom seg ter qua qui sex sáb].freeze

  # ── configuração ────────────────────────────────────────────────────────
  def config(ai_config) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    raw = (ai_config || {})[CONFIG_KEY]
    raw = {} unless raw.is_a?(Hash)
    model = raw['model'].to_s.strip
    template = raw.key?('template') ? raw['template'].to_s.strip.downcase.gsub(/[^a-z0-9_]/, '').first(80) : DEFAULT_TEMPLATE
    {
      'enabled' => raw['enabled'] == true,
      'mode' => MODES.include?(raw['mode']) ? raw['mode'] : 'sombra',
      'times' => clean_times(raw['times']),
      'weekend' => raw['weekend'] == true,
      # nil = todas as colunas do Atendente de Agendamento; lista = só estas
      'stage_ids' => raw['stage_ids'].is_a?(Array) ? raw['stage_ids'].map(&:to_i).select(&:positive?).uniq : nil,
      'no_card' => raw.key?('no_card') ? raw['no_card'] == true : true,
      'model' => Crm::LlmCatalog.valid_id?(model) ? model : DEFAULT_MODEL,
      'template' => template
    }.merge(LIMITS.keys.index_with { |key| limit(raw, key) })
  end

  def limit(raw, key)
    default, min, max = LIMITS.fetch(key)
    value = Integer(raw[key].to_s.strip, 10, exception: false)
    value.nil? ? default : value.clamp(min, max)
  end

  def clean_times(raw)
    Array(raw).filter_map { |t| clean_time(t) }.uniq.sort.first(6).presence || DEFAULT_TIMES
  end

  # "8:00" → "08:00"; só entre 08:00 e 19:59 (o horário permitido do radar)
  def clean_time(text)
    hh, mm = text.to_s.strip.match(/\A(\d{1,2}):(\d{2})\z/)&.captures&.map(&:to_i)
    return nil unless hh && HOURS.cover?(hh) && mm.between?(0, 59)

    format('%<h>02d:%<m>02d', h: hh, m: mm)
  end

  def state(ai_config)
    value = (ai_config || {})[STATE_KEY]
    value.is_a?(Hash) ? value : {}
  end

  def enabled?(ai_config)
    config(ai_config)['enabled']
  end

  def active?(ai_config)
    cfg = config(ai_config)
    cfg['enabled'] && cfg['mode'] == 'ativo'
  end

  def agent_config(ai_config)
    (ai_config || {}).dig('agents', W::AGENT_KEY) || {}
  end

  # caixas do radar: as do Atendente de Agendamento, menos parceiros e simulador
  def inbox_ids(account, ai_config)
    W.inbox_ids(account, ai_config)
  end

  # a coluna (ou "sem card") está no radar?
  def stage_covered?(cfg, agent_cfg, stage_id)
    return cfg['no_card'] && agent_cfg['no_card'] == true if stage_id.nil?

    allowed = Array(agent_cfg['stage_ids']).map(&:to_i)
    chosen = cfg['stage_ids'] ? allowed & cfg['stage_ids'] : allowed
    chosen.include?(stage_id.to_i)
  end

  # ── horários das passadas ───────────────────────────────────────────────
  def radar_day?(cfg, local)
    cfg['weekend'] || !local.on_weekend?
  end

  def slot_time(local, hhmm)
    hh, mm = hhmm.split(':').map(&:to_i)
    local.change(hour: hh, min: mm)
  end

  def slot_label(time, hhmm)
    "#{time.to_date} #{hhmm}"
  end

  # a passada que está NA VEZ agora ("2026-11-30 11:00") ou nil
  def due_slot(cfg, now = Time.current)
    local = now.in_time_zone(TZ)
    return nil unless radar_day?(cfg, local)

    hit = cfg['times'].reverse.find do |hhmm|
      at = slot_time(local, hhmm)
      local >= at && local < at + PASS_GRACE
    end
    hit && slot_label(local, hit)
  end

  # [hora, rótulo] da última passada marcada até agora (olha até 7 dias para trás)
  def last_scheduled(cfg, now = Time.current)
    local = now.in_time_zone(TZ)
    8.times do |back|
      day = local - back.days
      next unless radar_day?(cfg, day)

      hit = cfg['times'].reverse.find { |hhmm| slot_time(day, hhmm) <= local }
      return [slot_time(day, hit), slot_label(day, hit)] if hit
    end
    nil
  end

  def pass_entry(state, slot)
    (state['passes'].is_a?(Hash) ? state['passes'] : {})[slot]
  end

  # a passada deste horário ainda não aconteceu (nem começou)?
  def pass_pending?(ai_config, slot)
    pass_entry(state(ai_config), slot).blank?
  end

  # ── convivência com o "Follow-up 24h" ───────────────────────────────────
  # etapa que o radar substitui: cutucada de TEXTO (fixo ou escrito pela IA),
  # depois do primeiro toque e antes das etapas longas. Mensagem modelo fica.
  def replaces_step?(step)
    return false if step['template_params'].present?

    hours = Crm::FollowupBot.step_delay_hours(step)
    hours >= FIRST_TOUCH_HOURS && hours < Crm::FollowupBotJob::LONG_STEP_HOURS
  end

  # o radar ATIVO conduz esta conversa agora? Só então as cutucadas do meio
  # deixam de sair. Segurança: vale só em dia de passada e só enquanto a última
  # passada marcada rodou até o fim no modo ativo (ou ainda está no prazo de
  # rodar). Se o radar parar, as cutucadas voltam sozinhas.
  def conducts?(account, conversation, ai_config:, now: Time.current)
    cfg = config(ai_config)
    return false unless cfg['enabled'] && cfg['mode'] == 'ativo'
    return false unless radar_day?(cfg, now.in_time_zone(TZ))
    return false unless inbox_ids(account, ai_config).include?(conversation.inbox_id)
    return false unless stage_covered?(cfg, agent_config(ai_config), Crm::StageEngine.stage_id_for(conversation))

    healthy?(cfg, state(ai_config), now)
  end

  def healthy?(cfg, state, now = Time.current)
    at, slot = last_scheduled(cfg, now)
    return false if at.nil?

    entry = pass_entry(state, slot)
    return entry['status'] == 'ok' && entry['mode'] == 'ativo' if entry.present? && entry['status'] != 'rodando'

    now < at + TAKEOVER_GRACE # ainda não rodou (ou está rodando): tem até 1 h
  end

  # ── a conversa resumida (para a IA e para as travas) ────────────────────
  def view(conversation) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    messages = conversation.messages.where(message_type: %i[incoming outgoing activity])
                           .includes(:attachments, :sender).reorder(id: :desc).limit(TRANSCRIPT_SCAN).to_a.reverse
    entries = messages.filter_map { |message| entry(message) }
    real = entries.select { |e| %i[paciente ia equipe nota_equipe].include?(e.who) }
    last_in = entries.reverse.find { |e| e.who == :paciente }
    last_out = real.reverse.find { |e| e.who != :paciente }
    View.new(falas: entries, fingerprint: "#{last_in&.id.to_i}:#{last_out&.id.to_i}", last_in: last_in,
             last_real_at: real.last&.at, last_team_at: entries.reverse.find { |e| %i[equipe nota_equipe].include?(e.who) }&.at)
  end

  def entry(message)
    who = who_of(message)
    return nil if who.nil?

    marks = who == :paciente ? message.attachments.map { |a| Crm::MediaReadingService.transcript_label(a) } : []
    text = [message.content.to_s.strip.presence, marks.presence&.join(' ')].compact.join(' ')
    text.blank? ? nil : Entry.new(id: message.id, who: who, text: text, at: message.created_at)
  end

  # quem falou. Além do que o vigia já separa (paciente, IA, equipe, notas do
  # sistema), o radar mostra à IA as mensagens automáticas e as de rotina.
  def who_of(message)
    from = W.author(message)
    return (message.private? ? :nota_equipe : :equipe) if from == :equipe
    return from if from
    return nil if message.activity? || message.incoming? || message.private?

    :auto
  end

  # o texto que a IA lê: as falas mais recentes, com quem falou e quando
  def transcript(view)
    lines = view.falas.last(TRANSCRIPT_LINES).map do |e|
      at = e.at.in_time_zone(TZ)
      "[#{WEEKDAYS[at.wday]} #{at.strftime('%d/%m %H:%M')}] #{WHO_LABELS[e.who]}: #{e.text.squish.truncate(LINE_CHARS)}"
    end
    lines.shift while lines.size > 6 && lines.sum(&:size) > TRANSCRIPT_CHARS
    lines.join("\n")
  end

  # ── o carimbo da leitura na conversa ────────────────────────────────────
  def stamp(conversation)
    value = (conversation.additional_attributes || {})[KEY]
    value.is_a?(Hash) ? value : {}
  end

  # grava sob trava; o bloco recebe o carimbo FRESCO e devolve o novo (nil = não mexe)
  def write_stamp!(conversation)
    saved = nil
    Cevico::AttributeMerge.merge!(conversation) do |attrs|
      current = attrs[KEY].is_a?(Hash) ? attrs[KEY] : {}
      updated = yield(current.deep_dup)
      saved = updated || current
      updated ? attrs.merge(KEY => updated) : attrs
    end
    saved
  end

  # ── mensagem modelo da retomada (fora das 24 h do WhatsApp) ──────────────
  # [{ name, language, category, body }, nil] quando a caixa tem o modelo
  # APROVADO e o radar sabe preenchê-lo (só o nome em {{1}}); senão [nil, motivo]
  def template_for(inbox, name) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return [nil, 'sem mensagem modelo escolhida no radar'] if name.blank?
    return [nil, 'a caixa não é de WhatsApp'] unless inbox&.whatsapp?

    found = Array(inbox.channel.try(:message_templates)).select { |t| t.is_a?(Hash) && t['name'] == name }
    template = found.find { |t| t['status'].to_s.casecmp?('approved') }
    return [nil, "o modelo #{name} não está aprovado nesta caixa"] if template.nil?

    parts = Array(template['components']).select { |c| c.is_a?(Hash) }
    body = parts.find { |c| c['type'].to_s.casecmp?('body') }&.dig('text').to_s
    vars = body.scan(/\{\{\s*(\w+)\s*\}\}/).flatten.uniq
    header = parts.find { |c| c['type'].to_s.casecmp?('header') }
    extra = parts.reject { |c| c['type'].to_s.casecmp?('body') }.any? { |c| c.to_json.include?('{{') }
    media = header.present? && !header['format'].to_s.casecmp?('text')
    if (vars - ['1']).any? || extra || media
      return [nil,
              "o modelo #{name} tem variável ou mídia que o radar não sabe preencher (ele só preenche o nome)"]
    end

    [{ 'name' => name, 'language' => template['language'], 'category' => template['category'], 'body' => body, 'vars' => vars }, nil]
  end

  # ── leitura para a tela ─────────────────────────────────────────────────
  def read_conversations(account, since: 7.days.ago)
    account.conversations.where("(conversations.additional_attributes -> '#{KEY}') IS NOT NULL")
           .where("(conversations.additional_attributes -> '#{KEY}' ->> 'lido_at') >= ?", since.utc.iso8601)
           .includes(:contact, :inbox)
           .order(Arel.sql("conversations.additional_attributes -> '#{KEY}' ->> 'lido_at' DESC")).limit(LIST_LIMIT)
  end

  def row(conversation) # rubocop:disable Metrics/AbcSize
    st = stamp(conversation)
    kase = W.stamp(conversation)
    {
      conversation_id: conversation.display_id, name: conversation.contact&.name.to_s.presence || 'Paciente',
      inbox: conversation.inbox&.name, veredito: st['veredito'], rotulo: VEREDITOS.dig(st['veredito'], :rotulo) || st['veredito'],
      leitura: st['leitura'], detalhe: st['detalhe'], confianca: st['confianca'], lido_at: st['lido_at'], passada: st['passada'],
      modo: st['modo'], acao: st['acao'], acao_rotulo: ACOES[st['acao']] || st['acao'], feito: st['feito'] == true,
      acao_at: st['acao_at'], nota: st['nota'], custo: st['custo'], modelo: st['modelo'],
      caso_status: (kase['status'] if kase['fonte'] == 'radar'), historico: Array(st['historico']).first(HISTORY_KEPT)
    }
  end

  # as últimas passadas, da mais nova para a mais antiga
  def passes(ai_config, limit: 12)
    list = state(ai_config)['passes']
    return [] unless list.is_a?(Hash)

    list.map { |slot, entry| entry.merge('slot' => slot) }.sort_by { |e| e['started_at'].to_s }.last(limit).reverse
  end

  # ── registro ────────────────────────────────────────────────────────────
  def log_event!(settings, conversation, type, note)
    W.log_event!(settings, conversation, type, note)
  end
end
