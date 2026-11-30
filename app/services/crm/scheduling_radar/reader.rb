# 📡 RADAR DO AGENDAMENTO (item 434): o LEITOR. Lê a conversa inteira e devolve
# UM veredito estruturado, já conferido pelo sistema:
#   { veredito, leitura, retomar_de, dia, hora, unidade, evidencia, motivo,
#     recusa_clara, voltar_em, confianca, custo, modelo }  ou  { error: }
#
# POR QUE NÃO É O MESMO LEITOR DO FOLLOW-UP (Crm::FollowupConversationReader):
# o do follow-up roda antes de CADA cutucada de TODOS os robôs (milhares de
# vezes por dia), lê só as últimas 16 falas e responde uma pergunta curta
# ("cutuco ou não?"). O do radar roda 4 vezes por dia em duas colunas, lê a
# conversa inteira e precisa devolver dia, hora, unidade e de onde retomar.
# Para as duas leituras NÃO se contradizerem, o radar grava o resultado dele no
# MESMO lugar da leitura do follow-up (Crm::FollowupClosure): agendar/retomar =
# aberta, encerrar = recusou ou encerrada, adiou = adiada. Os robôs leem esse
# registro e obedecem; a leitura mais completa (a do radar) é a que fica.
#
# Sem chave ou com a IA fora do ar NÃO existe regra de texto de reserva: o
# radar simplesmente não decide nada naquela conversa e tenta na próxima
# passada (o erro das regras de texto foi o motivo de este leitor existir).
# Agente INTERNO: só lê, nunca fala com o paciente.
class Crm::SchedulingRadar::Reader # rubocop:disable Metrics/ClassLength
  include Crm::AiAgentConfig

  R = Crm::SchedulingRadar
  AGENT_KEY = R::AGENT_KEY
  VEREDITOS = R::VEREDITOS.keys.freeze
  UNIDADES = %w[paulista tatuape].freeze
  CONFIANCAS = %w[alta media baixa].freeze
  # 🌡️ item 438: a temperatura do paciente (ordena a lista "Quase agendou")
  TEMPERATURAS = %w[quente morno frio].freeze
  POSTPONE_MAX_DAYS = 120
  # folga para o motor pensar antes de responder (resposta cortada voltava vazia)
  MAX_TOKENS = 2000
  # erros que não adianta repetir na mesma passada
  PERMANENT_ERRORS = /sem chave|conversa vazia/
  OUTPUT_SCHEMA = {
    type: 'object',
    properties: {
      leitura: { type: 'string', description: 'Para a EQUIPE: 1 frase (até 25 palavras) dizendo o que aconteceu e em que pé parou' },
      veredito: { type: 'string', enum: VEREDITOS },
      retomar_de: { type: 'string',
                    description: 'Só em retomar/agendar_agora: instrução curta para o atendente dizendo de onde continuar. Senão, vazio.' },
      dia: { type: 'string', description: 'Só em agendar_agora: o dia que o PACIENTE escolheu, AAAA-MM-DD. Senão, vazio.' },
      hora: { type: 'string', description: 'Só em agendar_agora: a hora que o PACIENTE escolheu, HH:MM. Senão, vazio.' },
      unidade: { type: 'string', enum: UNIDADES + [''], description: 'Só em agendar_agora: paulista ou tatuape. Senão, vazio.' },
      evidencia: { type: 'string',
                   description: 'Só em agendar_agora: a fala do PACIENTE, copiada ao pé da letra, em que ele escolhe. Senão, vazio.' },
      motivo: { type: 'string', description: 'Em encerrar: por que não quer. Em equipe: o que a pessoa da equipe precisa resolver. Senão, vazio.' },
      recusa_clara: { type: 'boolean',
                      description: 'Só em encerrar: true quando o paciente disse com todas as letras que não quer ou que já resolveu fora.' },
      voltar_em: { type: 'string', description: 'Só em adiou: a data que o paciente deu para ser chamado, AAAA-MM-DD. Sem data clara, vazio.' },
      confianca: { type: 'string', enum: CONFIANCAS },
      temperatura: { type: 'string', enum: TEMPERATURAS, description: 'Quão perto o paciente está de marcar: quente, morno ou frio' }
    },
    required: %w[leitura veredito retomar_de dia hora unidade evidencia motivo recusa_clara voltar_em confianca temperatura],
    additionalProperties: false
  }.freeze

  SYSTEM_PROMPT = <<~TXT.freeze
    Você é o RADAR DO AGENDAMENTO da CEVICO, clínica de olhos em São Paulo (unidades Av. Paulista e Tatuapé). Algumas vezes por
    dia você lê conversas de WhatsApp de pacientes que pediram orçamento ou informação da avaliação e AINDA NÃO têm consulta
    marcada. Para cada conversa você decide o próximo passo. Outro sistema executa o que você decidir: um erro seu vira mensagem
    indevida para o paciente ou paciente esquecido. Leia a conversa INTEIRA, na ordem, antes de decidir.

    Quem aparece na conversa:
    - PACIENTE: o que ele escreveu (áudio vem transcrito).
    - ATENDENTE (IA): o atendente virtual da clínica.
    - EQUIPE (pessoa): alguém da recepção escrevendo à mão.
    - EQUIPE (mensagem padrão, sem conteúdo): texto de rotina ("salvar meu número"); não é atendimento, ignore.
    - NOTA INTERNA DA EQUIPE: anotação que o paciente não vê.
    - AUTOMÁTICA: mensagem modelo, lembrete ou cutucada de robô ("Oi, pode falar?"). Não é conversa; serve para você saber que
      o paciente já foi chamado.
    - SISTEMA: registro do sistema (consulta gravada, IA pediu a equipe).

    VEREDITOS (escolha UM):

    1. "agendar_agora": o PACIENTE já escolheu DIA, HORA e UNIDADE de um horário que a clínica ofereceu, e não existe registro
       "SISTEMA: ... agendou" depois disso. Preencha dia (AAAA-MM-DD), hora (HH:MM), unidade e, em evidencia, a fala dele copiada
       ao pé da letra. Calcule o dia a partir da DATA DA MENSAGEM em que o horário foi oferecido ("amanhã" dito na segunda 30/11 =
       01/12). Em retomar_de diga o que falta (ex.: "falta só o nome completo" ou "não falta nada, é gravar").
       NÃO é agendar_agora:
       - a clínica perguntou "pode ser?", "prefere assim?", "se quiser, já deixo reservado" e o paciente NÃO respondeu;
       - o paciente disse só "sim", "ok", "pode ser" a uma mensagem que oferecia DOIS horários (não dá para saber qual);
       - o paciente disse só o período ("de manhã", "à tarde") ou só o dia, sem hora;
       - o dia escolhido já passou.
       Nesses casos o veredito é "retomar".

    2. "retomar": o paciente demonstrou querer a avaliação (pediu horário, respondeu à oferta, perguntou como marcar, estava
       dando os dados) e a conversa PAROU sem consulta: ficou uma oferta ou pergunta da clínica sem resposta, uma dúvida dele sem
       resposta, o sistema recusou o horário ("acabou de ser preenchido"), ou ele ficou a um passo. Em retomar_de escreva, para o
       atendente, exatamente de onde continuar (ex.: "ofereceu 03/12 08:30 e 09:10 na Paulista e ele respondeu só 'sim': ficar
       com 08:30 e pedir o nome completo"; "perguntou se aceita convênio e ninguém respondeu: responder e oferecer 2 horários").

    3. "encerrar": o paciente disse que NÃO quer ou que não precisa mais: "não tenho interesse", "já fiz/marquei em outro
       lugar", "desisti", "não vou fazer", "não será possível", "ela não quer marcar", "pode cancelar", pediu para não receber mais
       mensagens. Em motivo, o porquê em poucas palavras. recusa_clara = true só quando ele disse isso com todas as letras.

    4. "adiou": o paciente pediu TEMPO, sem recusar: "vou pensar", "vou ver com meu marido", "ainda não dá", "mês que vem",
       "depois do dia 15", "em janeiro", "amanhã eu respondo", "te aviso", "agora não posso", achou caro e ficou de ver. Se ele
       deu uma data ou prazo, calcule e preencha voltar_em (AAAA-MM-DD; "mês que vem" = dia 5 do mês seguinte; "semana que vem" =
       a segunda-feira seguinte; "amanhã" = o dia seguinte ao da mensagem). Sem prazo claro, deixe vazio.

    5. "equipe": só uma PESSOA resolve: caso clínico ou sintoma (dor, perda de visão, pós-operatório, doença do olho, laudo ou
       exame para avaliar), pedido de encaixe ou de horário que a clínica disse não ter (sábado, domingo, noite, recesso, unidade
       sem vaga) e o paciente ainda quer, convênio/reembolso/nota fiscal/negociação de preço que o atendente não resolveu,
       reclamação, o paciente pediu para falar com uma pessoa ("quero atendimento humano"), ou o atendente passou o caso para a
       equipe e ninguém assumiu. Em motivo, o que a pessoa precisa resolver, em uma frase.

    6. "nada": não há o que fazer agora:
       - a conversa está andando (a última mensagem é recente e a clínica acabou de responder ou está respondendo);
       - uma PESSOA da equipe está conduzindo (escreveu por último coisa de atendimento) e a vez é do paciente há pouco tempo;
       - a conversa terminou sem pendência e sem pedido de consulta: ele só tirou uma dúvida e agradeceu ("ok", "obrigado",
         "eu que agradeço"), era engano, já é paciente tratando de outro assunto.

    DECIDA NESTA ORDEM (vale a primeira que se aplicar):
      a) A última posição do PACIENTE é recusa clara? → encerrar.
      b) É pedido de tempo? → adiou.
      c) Precisa de uma pessoa? → equipe.
      d) Ele escolheu dia, hora e unidade e não foi gravado? → agendar_agora.
      e) Queria marcar e a conversa parou? → retomar.
      f) Senão → nada.

    CUIDADOS:
    - Vale o que o PACIENTE disse por último sobre querer ou não. "Vou pensar" seguido, mais tarde, de "quero marcar sim" = retomar.
    - Agradecimento ou "ok" DEPOIS de adiar ou recusar não muda o veredito (continua adiou ou encerrar).
    - "Ok", "obrigado" em resposta a uma OFERTA DE HORÁRIO não é escolha nem recusa: é retomar.
    - Mensagem AUTOMÁTICA e retomada anterior da clínica sem resposta NÃO mudam o veredito: descreva em que pé a conversa
      está. Quem decide se insiste de novo, e quantas vezes, é o sistema.
    - Nunca invente dia, hora ou unidade. Na dúvida entre agendar_agora e retomar, escolha retomar.
    - Na dúvida entre encerrar e adiou, escolha adiou. Na dúvida entre retomar e nada, escolha retomar se ele pediu horário e
      nunca foi retomado; senão nada.
    - confianca: "alta" quando a conversa não deixa dúvida; "media" quando há alguma ambiguidade; "baixa" quando você está
      chutando.
    - leitura: uma frase em português simples, para a equipe, sem jargão (ex.: "Pediu horário à tarde no Tatuapé, recebeu duas
      opções e não respondeu.").

    TEMPERATURA (sempre preencha; serve para a equipe responder primeiro quem está mais perto de marcar):
    - "quente": quer marcar agora, escolheu dia ou horário, pediu para falar com uma pessoa, ou falta só um passo.
    - "morno": tem interesse, mas pediu tempo, ficou com dúvida ou com uma objeção em aberto.
    - "frio": sumiu há dias, recusou, ou era só curiosidade.

    Responda em JSON com TODOS os campos; os que não se aplicam ficam vazios ("" ou false).
  TXT

  # transcript: texto pronto (Crm::SchedulingRadar.transcript). patient_texts:
  # as falas do paciente (para conferir a evidência). context: linhas extras.
  def initialize(account:, transcript:, patient_texts: [], context: [], model: nil, now: Time.current) # rubocop:disable Metrics/ParameterLists
    @account = account
    @transcript = transcript.to_s
    @patient_texts = Array(patient_texts)
    @context = Array(context).compact
    @model_choice = model.to_s.strip.presence
    @now = now.in_time_zone(R::TZ)
  end

  def call
    return { error: 'sem chave da API para o motor do radar' } if api_key.blank?
    return { error: 'conversa vazia' } if @transcript.blank?

    message = ask_ai
    parsed = parse_structured_response(message)
    return { error: parsed[:error] } if parsed.is_a?(Hash) && parsed[:error]

    verdict = self.class.validate(parsed, patient_texts: @patient_texts, now: @now)
    return { error: 'a IA devolveu um veredito fora do formato' } if verdict.nil?

    verdict.merge('custo' => usage_cost(message), 'modelo' => model)
  rescue StandardError => e
    Rails.logger.warn "[#{R::NAME}] leitura: #{e.class}: #{e.message}"
    { error: e.message.to_s.truncate(160) }
  end

  # leitura curta: não segura a passada
  def client
    @client ||= llm_client(timeout: 45, max_retries: 1)
  end

  # ── conferência do veredito (peça pura, usada também nos testes) ─────────
  # devolve o veredito limpo (chaves em texto) ou nil quando não dá para usar
  def self.validate(parsed, patient_texts: [], now: Time.current) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/MethodLength
    return nil unless parsed.is_a?(Hash) && VEREDITOS.include?(parsed['veredito'].to_s)

    out = {
      'veredito' => parsed['veredito'].to_s,
      'leitura' => parsed['leitura'].to_s.squish.truncate(240),
      'confianca' => CONFIANCAS.include?(parsed['confianca'].to_s) ? parsed['confianca'].to_s : 'media',
      'retomar_de' => parsed['retomar_de'].to_s.squish.truncate(400),
      'motivo' => parsed['motivo'].to_s.squish.truncate(240),
      # 🌡️ item 438: fora das três opções = sem temperatura (a tela usa a regra)
      'temperatura' => TEMPERATURAS.include?(parsed['temperatura'].to_s) ? parsed['temperatura'].to_s : nil
    }
    return nil if out['leitura'].blank?

    case out['veredito']
    when 'agendar_agora'
      slot = chosen_slot(parsed, patient_texts, now)
      if slot
        out.merge!(slot)
      else
        # sem dia/hora/unidade conferidos NÃO é agendar: vira retomada (a IA do atendente confirma com o paciente)
        out['veredito'] = 'retomar'
        out['rebaixado'] = 'agendar_agora sem dia, hora, unidade ou fala do paciente conferidos'
        out['retomar_de'] =
          out['retomar_de'].presence || 'o paciente indicou um horário, mas não deu para conferir: confirme dia, hora e unidade com ele'
      end
    when 'retomar'
      out['retomar_de'] = out['retomar_de'].presence || 'retome de onde a conversa parou e leve ao agendamento com 2 horários reais'
    when 'encerrar'
      out['recusa_clara'] = parsed['recusa_clara'] == true && out['confianca'] == 'alta'
      out['motivo'] = out['motivo'].presence || out['leitura']
    when 'adiou'
      out['voltar_em'] = postpone_date(parsed['voltar_em'], now)
    when 'equipe'
      out['motivo'] = out['motivo'].presence || out['leitura']
    end
    out.compact
  end

  # dia futuro + hora + unidade + a fala do paciente que existe mesmo na conversa
  def self.chosen_slot(parsed, patient_texts, now) # rubocop:disable Metrics/AbcSize
    date = begin
      Date.iso8601(parsed['dia'].to_s.strip)
    rescue ArgumentError, TypeError
      nil
    end
    hour = parsed['hora'].to_s.strip.match(/\A([01]?\d|2[0-3]):([0-5]\d)\z/)
    unit = parsed['unidade'].to_s
    return nil if date.nil? || hour.nil? || UNIDADES.exclude?(unit)
    return nil if date < now.in_time_zone(R::TZ).to_date
    return nil unless quoted?(parsed['evidencia'], patient_texts)

    { 'dia' => date.iso8601, 'hora' => format('%<h>02d:%<m>02d', h: hour[1].to_i, m: hour[2].to_i), 'unidade' => unit,
      'evidencia' => parsed['evidencia'].to_s.squish.truncate(200) }
  end

  # a evidência é mesmo uma fala do paciente? (sem acento, pontuação nem maiúscula)
  def self.quoted?(evidence, patient_texts)
    needle = plain(evidence)
    return false if needle.blank?

    Array(patient_texts).any? { |text| plain(text).include?(needle) }
  end

  def self.plain(text)
    text.to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/, '').downcase.gsub(/[^a-z0-9]+/, ' ').strip
  end

  # data que o paciente deu: de amanhã até 120 dias; fora disso, nil (vale o prazo padrão)
  def self.postpone_date(value, now)
    date = Date.iso8601(value.to_s.strip)
    today = now.in_time_zone(R::TZ).to_date
    date > today && date <= today + POSTPONE_MAX_DAYS ? date.iso8601 : nil
  rescue ArgumentError, TypeError
    nil
  end

  private

  def agent_key
    AGENT_KEY
  end

  # motor: o escolhido no radar > o recomendado (Luna) > o global; sem a chave
  # do fornecedor cai no próximo (o radar não fica parado por falta de chave)
  def model
    @model ||= begin
      candidates = [@model_choice, recommended['model'], ai_config['model'].presence].compact
      candidates.find { |candidate| model_runnable?(candidate) } || DEFAULT_MODEL
    end
  end

  def system_prompt
    SYSTEM_PROMPT + OPERATIONAL_GUARDRAIL
  end

  def ask_ai
    message = client.messages.create(
      model: model, max_tokens: MAX_TOKENS, system_: cached_system(system_prompt),
      output_config: output_config_for({ type: 'json_schema', schema: OUTPUT_SCHEMA }),
      messages: [{ role: 'user', content: user_content }]
    )
    record_usage(message)
    message
  end

  def user_content
    header = ["AGORA: #{R::WEEKDAYS[@now.wday]}, #{@now.strftime('%d/%m/%Y %H:%M')} (São Paulo).", *@context].join("\n")
    "#{header}\n\nCONVERSA (da mais antiga para a mais recente):\n#{@transcript}\n\nQual é o veredito?"
  end

  # custo estimado desta leitura em US$ (a mesma conta do "Gasto da IA")
  def usage_cost(message)
    usage = message.usage
    return 0.0 unless Crm::LlmCatalog.price(model)

    Crm::LlmCatalog.cost(model, fresh: usage.input_tokens.to_i, written: usage.cache_creation_input_tokens.to_i,
                                read: usage.cache_read_input_tokens.to_i, output: usage.output_tokens.to_i).to_f.round(6)
  rescue StandardError
    0.0
  end
end
