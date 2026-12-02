# 🧭 item 451 (02/12) — o RASTRO de cada paciente: de qual fonte veio, COMO isso foi
# reconhecido (evidência) e, para quem fica sem origem, o MOTIVO.
# Pedido do Guilherme: "'Outros' carrega 70–80% dos fechamentos e cirurgias… você
# não está mensurando nada". Medido em nov/26: dos 169 "Outros" que agendaram, 79
# chegaram com a mensagem pronta do anúncio do Google, 24 escreveram no número do
# Google sem clique gravado, 27 tiveram a conversa aberta pela clínica, 23 foram
# cadastrados pela equipe. O carimbo "Passou na clínica" é posto no balcão no dia da
# cirurgia e NÃO diz como a pessoa chegou.
#
# A ordem (a primeira que casar vence):
#   1. clique    carimbo automático (Crm::AcquisitionChannel, Fontes.key_for) que não
#                é da equipe nem "sem rastro"; página com source desconhecido não conta
#   2. equipe    "Médico ou parceiro" / "Indicação de paciente" → parceiros
#   3. 1ª conversa (a mais antiga, fora o simulador) e a 1ª mensagem pública dela:
#                caixa de parceiro → parceiros (evidência caixa) · paciente com a
#                mensagem pronta de anúncio → fonte do padrão (mensagem) · paciente
#                começou → fonte da caixa (Crm::Acquisition::Caixas) · clínica começou
#                → segue, com o motivo provisório clinica_abriu
#   4. equipe    google_anuncio/meta_anuncio/instagram_perfil/google_busca
#   5. Sem origem (`outros`) com o motivo
# Só leitura, em lote: 1 consulta para o "como chegou" da equipe, 1 para a 1ª
# conversa e 1 para a 1ª mensagem — e só de quem NÃO tem clique. O
# Crm::AcquisitionChannel não muda (é o 1º toque do clique, lido aqui).
# 🧭 item 454 (02/12): o Financeiro & CAC, a linha do tempo de custo, o Agente de
# Campanhas e a Central de Criativos também passam por esta regra, pelo adaptador
# Crm::Acquisition::Canal (3 canais) e pelo Crm::Acquisition::SemClique.
class Crm::Acquisition::Rastro
  FONTES = Crm::Acquisition::Fontes
  CAIXAS = Crm::Acquisition::Caixas
  Trace = Struct.new(:fonte, :evidencia, :motivo, keyword_init: true)

  EVIDENCIAS = %w[clique mensagem caixa equipe].freeze
  # mensagens prontas dos anúncios (fácil de aumentar): fonte → padrões
  PATTERNS = {
    'google_ads' => [/gostaria de solicitar (informa|os pre)/i]
  }.freeze
  PARTNER_TEAM_KEYS = %w[parceiro indicacao].freeze
  TEAM_FONTES = {
    'google_anuncio' => 'google_ads', 'meta_anuncio' => 'meta_ads',
    'instagram_perfil' => 'instagram_organico', 'google_busca' => 'google_organico'
  }.freeze
  TEAM_MOTIVOS = {
    'balcao' => 'equipe_balcao', 'whatsapp_direto' => 'equipe_whatsapp_direto',
    'ligacao' => 'equipe_ligacao', 'outro' => 'equipe_outro'
  }.freeze
  MOTIVOS = [
    ['clinica_abriu', 'Conversa aberta pela clínica'],
    ['equipe_balcao', 'Equipe marcou: passou na clínica'],
    ['equipe_whatsapp_direto', 'Equipe marcou: WhatsApp direto'],
    ['equipe_ligacao', 'Equipe marcou: ligação'],
    ['equipe_outro', 'Equipe marcou: outro'],
    ['sem_conversa', 'Cadastrado pela equipe, sem conversa'],
    ['sem_pista', 'Escreveu sem nenhuma pista']
  ].freeze
  MOTIVO_LABELS = MOTIVOS.to_h.freeze
  # a 1ª mensagem que conta: pública, do paciente ou da clínica (activity/template fora)
  MESSAGE_TYPES = [Message.message_types[:incoming], Message.message_types[:outgoing]].freeze

  def initialize(account)
    @account = account
  end

  # { contact_id => Trace } — results = { contact_id => Crm::AcquisitionChannel::Result }
  def for_contacts(ids, results)
    ids = ids.compact.uniq
    clicks, rest = ids.partition { |id| click?(results[id]) }
    traces = clicks.index_with { |id| Trace.new(fonte: FONTES.key_for(results[id]), evidencia: 'clique') }
    return traces if rest.empty?

    team = team_keys(rest)
    firsts = first_touches(rest - team.select { |_, key| PARTNER_TEAM_KEYS.include?(key) }.keys)
    rest.each { |id| traces[id] = trace(team[id], firsts[id]) }
    traces
  end

  def self.motivo_label(key)
    MOTIVO_LABELS[key.to_s]
  end

  private

  def click?(result)
    result.present? && result.team_key.blank? && FONTES.key_for(result) != 'outros'
  end

  # por que ficou "Sem origem" (clinica_abriu > equipe_* > sem_conversa > sem_pista)
  def motivo_for(team_key, first)
    return 'clinica_abriu' if first && first[:from] == 'clinica'
    return TEAM_MOTIVOS[team_key] if TEAM_MOTIVOS.key?(team_key)

    first.nil? ? 'sem_conversa' : 'sem_pista'
  end

  # first = nil (sem conversa) ou { inbox:, from: 'paciente'|'clinica'|nil, text: }
  def trace(team_key, first)
    return Trace.new(fonte: 'parceiros', evidencia: 'equipe') if PARTNER_TEAM_KEYS.include?(team_key)

    by_talk = talk_trace(first)
    return by_talk if by_talk
    return Trace.new(fonte: TEAM_FONTES[team_key], evidencia: 'equipe') if TEAM_FONTES.key?(team_key)

    Trace.new(fonte: 'outros', motivo: motivo_for(team_key, first))
  end

  def talk_trace(first)
    return nil if first.nil?

    caixa = caixas[first[:inbox]]
    return Trace.new(fonte: 'parceiros', evidencia: 'caixa') if caixa == 'parceiros'
    return nil unless first[:from] == 'paciente'

    pattern = pattern_fonte(first[:text])
    return Trace.new(fonte: pattern, evidencia: 'mensagem') if pattern
    return Trace.new(fonte: caixa, evidencia: 'caixa') if FONTES::KEYS.include?(caixa)

    nil
  end

  def pattern_fonte(text)
    return nil if text.blank?

    PATTERNS.find { |_, patterns| patterns.any? { |pattern| text.match?(pattern) } }&.first
  end

  def caixas
    @caixas ||= CAIXAS.map(@account)
  end

  def ignored_inbox_ids
    caixas.select { |_, fonte| fonte == CAIXAS::IGNORE }.keys
  end

  # o "como chegou" da equipe, mesmo quando há carimbo de página (que o Result esconde)
  def team_keys(ids)
    @account.contacts.where(id: ids).pluck(:id, Arel.sql("additional_attributes->'canal_origem'->>'key'"))
            .to_h.compact.transform_values(&:to_s)
  end

  # { contact_id => { inbox:, from:, text: } } da 1ª conversa de cada um
  def first_touches(ids)
    return {} if ids.empty?

    convs = first_conversations(ids)
    messages = first_messages(convs.values.map(&:first))
    convs.transform_values do |conv_id, inbox_id|
      type, text = messages[conv_id]
      from = { 'incoming' => 'paciente', 'outgoing' => 'clinica' }[type]
      { inbox: inbox_id, from: from, text: text.to_s }
    end
  end

  # { contact_id => [conversation_id, inbox_id] } — a conversa mais antiga, fora o simulador
  def first_conversations(ids)
    scope = Conversation.unscope(:order).where(account_id: @account.id, contact_id: ids)
    skip = ignored_inbox_ids
    scope = scope.where.not(inbox_id: skip) if skip.any?
    scope.select('DISTINCT ON (conversations.contact_id) conversations.contact_id, conversations.id, conversations.inbox_id')
         .order(Arel.sql('conversations.contact_id, conversations.created_at ASC, conversations.id ASC'))
         .to_h { |conv| [conv.contact_id, [conv.id, conv.inbox_id]] }
  end

  # { conversation_id => [message_type, content] } — a 1ª mensagem pública de cada conversa.
  # Conteúdo nulo (anexo, áudio) conta como mensagem sem padrão.
  def first_messages(conversation_ids)
    return {} if conversation_ids.empty?

    Message.unscope(:order).where(account_id: @account.id, conversation_id: conversation_ids, private: false, message_type: MESSAGE_TYPES)
           .select('DISTINCT ON (messages.conversation_id) messages.conversation_id, messages.message_type, messages.content')
           .order(Arel.sql('messages.conversation_id, messages.created_at ASC, messages.id ASC'))
           .to_h { |msg| [msg.conversation_id, [msg.message_type, msg.content]] }
  end
end
