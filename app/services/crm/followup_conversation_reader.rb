# 🧠 FOLLOW-UP INTELIGENTE (13/10, pedido dele: "o robô ainda está meio
# burrinho — não entende que a conversa acabou"). Caso real: Adriano
# (Instagram, 13/10) — paciente "Ainda não", a IA se despediu ("qualquer dia é
# só me chamar aqui") e 25 min depois o robô mandou "Oi, pode falar?".
#
# Antes da 1ª cutucada de cada silêncio, este leitor diz EM QUE PÉ a conversa
# parou — uma leitura por silêncio (guardada na conversa), não a cada rodada:
#   aberta    → ficou pergunta/proposta da clínica sem resposta: cutucada faz sentido
#   encerrada → despedida, agradecimento final, consulta marcada, dúvida resolvida
#   adiada    → "ainda não", "vou pensar", "depois eu vejo": volta UMA vez, dias depois,
#               por mensagem modelo (decisão B dele, 13/10)
#   recusou   → "não tenho interesse", "já fiz em outro lugar": para e etiqueta
#
# Sem chave da API ou com a IA fora do ar, cai na REGRA (frases típicas) — o
# robô nunca fica sem leitura. O agente é INTERNO (só lê): trava operacional.
class Crm::FollowupConversationReader # rubocop:disable Metrics/ClassLength
  include Crm::AiAgentConfig

  AGENT_KEY = 'followup_leitor'.freeze
  SITUACOES = %w[aberta encerrada adiada recusou].freeze
  # 🔁 item 437 (30/11): o TIPO do adiamento escolhe a mensagem modelo e o dia
  # da chamada de volta ("me chama em janeiro" sai em janeiro, "agora não" em
  # 30 dias, "é longe" oferece o Tatuapé, "vou tentar pelo convênio" em 20 dias).
  TIPOS = %w[data pensar agora_nao longe convenio].freeze
  VOLTAR_MAX_DAYS = 365
  MAX_MESSAGES = 16
  OUTPUT_SCHEMA = {
    type: 'object',
    properties: {
      situacao: { type: 'string', enum: SITUACOES },
      motivo: { type: 'string', description: 'Para a EQUIPE: 1 frase curta (até 12 palavras) com o porquê' },
      tipo: { type: 'string', enum: TIPOS + ['nenhum'], description: 'Só em adiada: o tipo do adiamento; nos outros casos, nenhum' },
      voltar_em: { type: 'string', description: 'Só em adiada com data ou prazo dito pelo paciente: AAAA-MM-DD. Senão, vazio.' }
    },
    required: %w[situacao motivo tipo voltar_em],
    additionalProperties: false
  }.freeze

  SYSTEM_PROMPT = <<~TXT.freeze
    Você lê o fim de uma conversa entre um paciente e a clínica de olhos CEVICO (WhatsApp/Instagram) e decide se um
    robô de follow-up deve mandar uma "cutucada" para o paciente que está em silêncio. Mandar cutucada para quem já
    encerrou a conversa irrita o paciente e faz a clínica ser denunciada como spam. Classifique a SITUAÇÃO:

    - "aberta": a ÚLTIMA fala da clínica deixou algo para o paciente responder — uma pergunta, uma proposta de
      horário, um orçamento com pergunta, um pedido de dado — ou o paciente demonstrou interesse e parou no meio.
    - "encerrada": a conversa terminou de forma natural — despedida ("é só me chamar", "fico à disposição",
      "boa consulta"), agradecimento final do paciente ("obrigado", "ok, combinado"), consulta marcada ou confirmada,
      dúvida respondida sem nada pendente.
    - "adiada": o paciente disse que não é agora, sem recusar de vez — "ainda não", "vou pensar", "depois eu vejo",
      "mês que vem", "vou falar com meu marido", "agora não posso".
    - "recusou": o paciente disse com clareza que não quer — "não tenho interesse", "já fiz em outro lugar",
      "desisti", "não vou fazer", "achei caro, não vou fazer".

    DECIDA NESTA ORDEM (a primeira que valer é a resposta):
      1. A última fala do PACIENTE recusa de vez? → "recusou" (mesmo que a clínica tenha se despedido depois).
      2. A última fala do PACIENTE adia ("ainda não", "vou pensar"...)? → "adiada" (mesmo com despedida da clínica depois).
      3. A ÚLTIMA fala da clínica deixou pergunta/proposta sem resposta? → "aberta".
      4. Senão → "encerrada".
    Exemplo: PACIENTE "Ainda não" → CLÍNICA "Sem problemas, é só me chamar" = "adiada".
    Exemplo: PACIENTE "Já fiz em outra clínica, obrigado" → CLÍNICA "Ótima recuperação!" = "recusou".

    SÓ QUANDO FOR "adiada", diga também o TIPO do adiamento (nos outros casos, tipo = "nenhum" e voltar_em vazio):
    - "data": o paciente deu uma data ou prazo — "me chama em janeiro", "depois do dia 15", "mês que vem", "meio do ano",
      "depois das férias de julho". Calcule e preencha voltar_em (AAAA-MM-DD, a partir da data de HOJE informada):
      mês dito = dia 5 daquele mês (o próximo que vier); "mês que vem" = dia 5 do mês seguinte; "meio do ano" = 05/07;
      "semana que vem" = a segunda-feira seguinte; "depois do dia 15" = o dia 16. Se o próprio mês já é o atual, use o ano que vem
      só quando o dia já passou.
    - "convenio": vai tentar a cirurgia ou a consulta pelo convênio / plano de saúde.
    - "longe": achou a clínica longe, mora longe, só pode no sábado por causa da distância.
    - "agora_nao": "agora não", "ainda não é o momento", "não estou podendo agora" — sem prazo e sem outro motivo.
    - "pensar": "vou pensar", "vou ver com meu marido", "vou me organizar", "me chama mais pra frente" — sem data.
    Responda em JSON: {"situacao": "...", "motivo": "...", "tipo": "...", "voltar_em": ""}.
  TXT

  # ── TIPO do adiamento pela REGRA (reserva sem IA e conferência da IA) ──
  CONVENIO = /conv[eê]nio|plano\s+de\s+sa[uú]de/i
  LONGE = /\blonge\b|dist[aâ]ncia|distante/i
  AGORA_NAO = /agora\s+n[aã]o|ainda\s+n[aã]o|no\s+momento\s+n[aã]o|n[aã]o\s+[eé]\s+o\s+momento|n[aã]o\s+(estou|t[oô])\s+podendo/i
  MESES = %w[janeiro fevereiro março abril maio junho julho agosto setembro outubro novembro dezembro].freeze
  MES_RE = /\b(#{(MESES + ['marco']).join('|')})\b/i
  MES_QUE_VEM = /m[eê]s\s+que\s+vem|pr[oó]ximo\s+m[eê]s/i
  MEIO_DO_ANO = /meio\s+do\s+ano/i

  # { tipo:, voltar_em: } pela frase do paciente (tipo nil quando nada casa)
  def self.rule_postponement(text, now = Time.current)
    text = text.to_s
    date = rule_date(text, now)
    return { tipo: 'data', voltar_em: date } if date
    return { tipo: 'convenio', voltar_em: nil } if CONVENIO.match?(text)
    return { tipo: 'longe', voltar_em: nil } if LONGE.match?(text)
    return { tipo: 'agora_nao', voltar_em: nil } if AGORA_NAO.match?(text)

    { tipo: nil, voltar_em: nil }
  end

  def self.rule_date(text, now)
    today = now.in_time_zone('America/Sao_Paulo').to_date
    month = if (found = text[MES_RE])
              MESES.index(found.downcase.sub('marco', 'março')).to_i + 1
            elsif MES_QUE_VEM.match?(text)
              today.next_month.month
            elsif MEIO_DO_ANO.match?(text)
              7
            end
    return nil unless month

    date = Date.new(today.year, month, 5)
    date = date.next_year if date <= today
    valid_date(date.iso8601, now)
  end

  # data futura e dentro de um ano, senão nil
  def self.valid_date(value, now = Time.current)
    date = Date.iso8601(value.to_s.strip)
    today = now.in_time_zone('America/Sao_Paulo').to_date
    date > today && date <= today + VOLTAR_MAX_DAYS ? date.iso8601 : nil
  rescue ArgumentError, TypeError
    nil
  end

  # ── REGRA (sem IA): frases típicas. Também é a reserva quando a IA falha ──
  RECUSOU = /n[aã]o\s+tenho\s+(mais\s+)?interesse|n[aã]o\s+(quero|vou)\s+(mais\s+)?(fazer|operar)|
    j[aá]\s+(fiz|operei|marquei|agendei)\b.{0,40}?\boutr[ao]s?\b|desist[iu]|n[aã]o\s+me\s+interessa/ix
  ADIADA = /ainda\s+n[aã]o|vou\s+pensar|preciso\s+pensar|depois\s+(eu\s+)?(vejo|falo|te\s+chamo|retorno|aviso)|
    mais\s+pra\s+frente|m[eê]s\s+que\s+vem|outra\s+hora|agora\s+n[aã]o|no\s+momento\s+n[aã]o|
    vou\s+(ver|falar)\s+com|quando\s+(eu\s+)?puder/ix
  DESPEDIDA = /[eé]\s+s[oó]\s+(me\s+)?chamar|fico\s+([àa]\s+)?disposi|estou\s+por\s+aqui|estamos\s+por\s+aqui|
    boa\s+consulta|at[eé]\s+(mais|logo|breve|l[aá])|tenha\s+um\s+([oó]timo|bom|excelente)|fico\s+tranquil|
    qualquer\s+(d[uú]vida|coisa)[^?]*$|disponha|por\s+nada|imagina/ix
  AGRADECEU = /\A\s*(obrigad[oa]|muito\s+obrigad|valeu|ok|okay|blz|beleza|combinado|perfeito|certo|t[aá]\s+bom|
    👍|🙏|😊|❤️)[\s!.,👍🙏😊❤️]*\z/ix

  def self.rule_verdict(last_patient_text, last_clinic_text)
    patient = last_patient_text.to_s
    clinic = last_clinic_text.to_s
    return 'recusou' if RECUSOU.match?(patient)
    return 'adiada' if ADIADA.match?(patient)
    return 'aberta' if clinic.include?('?')
    return 'encerrada' if DESPEDIDA.match?(clinic) || AGRADECEU.match?(patient)

    'aberta'
  end

  def initialize(conversation:)
    @conversation = conversation
    @account = conversation.account
  end

  # { situacao:, motivo:, fonte: 'ia' | 'regra' }
  def call # rubocop:disable Metrics/AbcSize
    return rule_result('sem chave da API') if api_key.blank?

    transcript = build_transcript
    return rule_result('conversa vazia') if transcript.blank?

    parsed = ask_ai(transcript)
    situacao = parsed.is_a?(Hash) ? parsed['situacao'].to_s : ''
    return rule_result(parsed[:error] || 'resposta inválida') unless SITUACOES.include?(situacao)

    situacao = refine(situacao)
    { situacao: situacao, motivo: parsed['motivo'].to_s.squish.truncate(140), fonte: 'ia' }
      .merge(postponement(situacao, parsed))
  rescue StandardError => e
    Rails.logger.warn "[Crm::FollowupConversationReader] #{e.class}: #{e.message}"
    rule_result(e.message)
  end

  # leitura curta: 20 s bastam (não segura a rodada do robô)
  def client
    @client ||= llm_client(timeout: 20)
  end

  private

  def agent_key
    AGENT_KEY
  end

  def system_prompt
    SYSTEM_PROMPT + OPERATIONAL_GUARDRAIL
  end

  def ask_ai(transcript)
    message = client.messages.create(
      model: model, max_tokens: 300, system_: cached_system(system_prompt),
      output_config: output_config_for({ type: 'json_schema', schema: OUTPUT_SCHEMA }),
      messages: [{ role: 'user', content: "HOJE: #{Time.current.in_time_zone('America/Sao_Paulo').strftime('%d/%m/%Y')}\n\n" \
                                          "CONVERSA (da mais antiga para a mais recente):\n#{transcript}\n\nQual é a situação?" }]
    )
    record_usage(message)
    parse_structured_response(message)
  end

  # rede de segurança: a IA disse "encerrada", mas a última fala do paciente é
  # recusa/adiamento clara pelas frases → vale a fala do paciente (garante a
  # etiqueta da recusa e a reativação de quem adiou). Nunca mexe num "aberta".
  def refine(situacao)
    return situacao unless situacao == 'encerrada'

    by_rule = self.class.rule_verdict(last_text(:incoming, limit: 1), '')
    %w[recusou adiada].include?(by_rule) ? by_rule : situacao
  end

  def rule_result(why)
    patient = last_text(:incoming)
    clinic = last_text(:outgoing)
    situacao = self.class.rule_verdict(patient, clinic)
    { situacao: situacao, motivo: "regra de frases (#{why.to_s.truncate(60)})", fonte: 'regra' }.merge(postponement(situacao, {}))
  end

  # 🔁 item 437: tipo e data do adiamento. A data da IA só vale se for futura e
  # dentro de um ano; sem ela, a regra de frases tenta achar o mês dito. Fora
  # de "adiada" não há tipo.
  def postponement(situacao, parsed)
    return { tipo: nil, voltar_em: nil } unless situacao == 'adiada'

    date = self.class.valid_date(parsed['voltar_em'])
    return { tipo: 'data', voltar_em: date } if date

    tipo = parsed['tipo'].to_s
    # a IA deu um tipo sem data (vale o dela); senão (sem IA, "data" sem data
    # válida, tipo estranho) a regra de frases decide, com o mês dito se houver
    return { tipo: tipo, voltar_em: nil } if TIPOS.include?(tipo) && tipo != 'data'

    rule = self.class.rule_postponement(last_text(:incoming))
    { tipo: rule[:tipo] || 'pensar', voltar_em: rule[:voltar_em] }
  end

  def public_messages
    @conversation.messages.where(message_type: %i[incoming outgoing], private: false)
  end

  # últimas falas de um lado (as cutucadas do robô não contam como fala da clínica)
  def last_text(type, limit: 3)
    scope = public_messages.where(message_type: type)
    scope = scope.where("messages.additional_attributes ->> 'cevico_followup_bot_id' IS NULL") if type == :outgoing
    scope.reorder(created_at: :desc).limit(limit).pluck(:content).compact.reverse.join(' ')
  end

  def build_transcript
    messages = public_messages.reorder(created_at: :desc).limit(MAX_MESSAGES).to_a.reverse
    lines = messages.filter_map do |m|
      text = m.content.to_s.strip
      next if text.blank?

      who = if m.incoming?
              'PACIENTE'
            elsif m.additional_attributes&.dig('cevico_followup_bot_id').present?
              'CLÍNICA (cutucada automática)'
            else
              'CLÍNICA'
            end
      "[#{m.created_at.in_time_zone('America/Sao_Paulo').strftime('%d/%m %H:%M')}] #{who}: #{text.truncate(400)}"
    end
    lines.empty? ? nil : lines.join("\n")
  end
end
