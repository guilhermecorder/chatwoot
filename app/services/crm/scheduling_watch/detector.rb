# 🔎 VIGIA DO AGENDAMENTO (item 433): o DETECTOR. Peça pura: recebe a linha do
# tempo da conversa já resumida (quem falou, o quê, quando) e devolve nil ou o
# caso { motivo, tipo, resumo, desde, msg }. Não lê banco, não grava nada e não
# chama IA: só regras fixas em cima do que já está escrito na conversa.
#
# Quem é quem na linha do tempo (Crm::SchedulingWatch.timeline monta):
#   :paciente      mensagem do paciente
#   :ia            balão de um atendente de IA de texto (cevico_ia_agent)
#   :equipe        pessoa da equipe (mensagem ou nota interna escrita à mão)
#   :nota_agendou  nota "📅 … agendou: …" (a consulta foi gravada na Agenda)
#   :nota_humano   nota "pediu ATENDIMENTO HUMANO" (a IA chamou a equipe)
# Lembrete, follow-up, campanha e mensagem modelo NÃO entram (não são conversa).
#
# Regra de ouro: mensagem de uma PESSOA da equipe encerra o assunto ("foi
# visto"). O detector só olha o que aconteceu depois da última fala da equipe.
class Crm::SchedulingWatch::Detector # rubocop:disable Metrics/ClassLength
  Msg = Struct.new(:id, :from, :text, :at, keyword_init: true)

  # quanto tempo de silêncio até virar caso
  WAIT_PATIENT = 30.minutes # paciente com a última palavra (o resgate age em 3 min; aqui é o que sobrou)
  QUIET_AI = 45.minutes     # a IA falou por último e o paciente sumiu
  PROMISE_BACKED = 15.minutes # "deu certo" até 15 min depois da nota de agendamento = promessa cumprida

  DAY = '(segunda|terca|quarta|quinta|sexta|sabado|domingo|amanha|hoje|dia \d{1,2}|\d{1,2}/\d{1,2})'.freeze
  TIME = '(\b\d{1,2} ?(:|h) ?\d{2}\b|\b\d{1,2} ?h(oras?)?\b|\bas \d{1,2}\b)'.freeze
  DAY_RE = /\b#{DAY}\b/
  TIME_RE = /#{TIME}/
  PERIOD_RE = /\b(de manha|pela manha|a tarde|de tarde|pela tarde|cedo|manha|tarde)\b/

  # o paciente pediu para marcar, perguntou dia/horário/vaga/unidade
  INTENT_RE = Regexp.union(
    /\b(agendar|agendamento|agenda|marcar|marcacao|remarcar)\b/,
    /\b(quero|queria|gostaria de|preciso de|preciso) (fazer |passar |uma |a |de |em )*(consulta|avaliacao)\b/,
    /\b(tem|teria|tem algum|tem alguma|qual|quais|que|algum|alguma) (os |as |o |a )?(horario|horarios|vaga|vagas|dia|dias|data|datas)\b/,
    /\b(disponibilidade|horarios? disponive|dias e horarios|encaixe|encaixar)\b/,
    /\batende[m]? (no|nos|aos|ao|de|em) (sabado|sabados|domingo|domingos|feriado)\b/,
    /\b(qual|que|em qual) unidade\b|\b(no|pelo|na|pela|unidade) (tatuape|paulista)\b/
  )
  # disse com todas as letras que não quer (sai de vez)
  HARD_NO_RE = Regexp.union(
    /\bnao (quero|queremos|tenho interesse|temos interesse|vou querer|vou mais|preciso mais|vou poder ir)\b/,
    /\bsem interesse\b|\bperdi o interesse\b/,
    /\bja (marquei|agendei|consultei|fiz|resolvi|passei|operei) (em|com|n[oa]|numa|num) outr/,
    # 📌 item 434 (falsos "a um passo" de 30/11): "não será possível", "ela não quer marcar"
    /\bnao (sera|vai ser|vai dar|e|esta sendo) (mais )?possivel\b|\bnao (quer|querem) (mais )?(marcar|agendar|ir|fazer|operar)\b/,
    /\b(nao|para de|pare de|parem de) (me )?(mand[ae]r?|envi[ae]r?|cham[ae]r?) mais\b|\bme (tira|remove|exclui) d/
  )
  LATER_DAYS = 'segunda|terca|quarta|quinta|sexta|semana que vem'.freeze
  # adiou ou desistiu por ora (o follow-up de "quem adiou" cuida)
  SOFT_NO_RE = Regexp.union(
    /\b(vou|vamos|deixa eu|preciso) (pensar|ver|conversar|confirmar|verificar|olhar|analisar)\b/,
    /\b(depois|mais tarde|outra hora|outro dia|qualquer coisa) (eu |a gente )?(te |lhe )?(vejo|falo|aviso|chamo|retorno|marco|volto|entro)\b/,
    /\b(te|lhe) (aviso|retorno|falo|chamo|confirmo)\b/,
    /\beu (vejo|olho|verifico|penso|confirmo) (e|com|aqui|direitinho|certinho|depois|melhor|isso)\b/,
    /\b(mais pra frente|mais para frente|agora nao|no momento nao|por enquanto nao|fica pra depois|fica para depois|fica pra proxima)\b/,
    /\b(deixa|deixar) (pra la|para la|quieto|assim|pra depois|para depois)\b|\bentao (deixa|nao|esquece)\b|\bdesist/,
    /\b(muito|achei|ficou|esta|ta) caro\b|\bnao (tenho|consigo|vou conseguir) (condic|como pagar|dinheiro)/,
    # 📌 item 434: "ainda não dá", "amanhã eu respondo", "segunda eu confirmo"
    /\bainda nao (da|deu|posso|consigo|tenho|sei|decidi)\b/,
    /\b(amanha|hoje a noite|a noite|mais tarde|depois|#{LATER_DAYS}) (eu |a gente )?(te |lhe )?(respondo|confirmo|aviso|falo|vejo|retorno|digo)\b/
  )
  # 📌 item 434: pediu uma PESSOA ("quero atendimento humano") = caso da equipe
  HUMAN_RE = Regexp.union(
    /\b(atendimento|atendente|suporte) human[oa]\b|\bquero (um |uma )?(human[oa]|pessoa|atendente)\b/,
    /\bfalar com (um |uma |uma pessoa|alguem|algum|a |o )?(atendente|human[oa]|pessoa|recepcao|secretaria|responsavel|gerente)\b/
  )
  # a IA escreveu que está reservado / marcado
  PROMISE_RE = Regexp.union(
    /\b(deixo|deixei|deixarei|vou deixar|deixamos|fica|ficou|ficara|esta|ta|estara) (ja )?(tudo )?(reservad|agendad|marcad|garantid|confirmad)/,
    /\b(reservei|reservamos|agendei|agendamos|marquei|marcamos|garanti|garantimos)\b/,
    %r{\bfico com (a |o |dia )?(segunda|terca|quarta|quinta|sexta|sabado|amanha|hoje|\d{1,2}(/\d{1,2})?)\b},
    /\bconsulta (ja )?(esta |ficou |fica )?(agendada|marcada|confirmada|reservada)\b/,
    /\bhorario (ja )?(esta |fica |ficou )(reservado|garantido|seu|separado)\b|\bdeu certo\b/
  )
  # "assim já deixo reservado", "posso deixar reservado?", "se quiser, já deixo reservado": condição, não promessa
  CONDITION_WORDS = ['assim', 'para eu', 'pra eu', 'para que', 'pra que', 'posso', 'podemos', 'quer que', 'gostaria que', 'se voce',
                     'se vc', 'se quiser', 'se preferir', 'se desejar', 'se der', 'se for', 'caso', 'quando voce', 'antes de', 'para',
                     'pra'].freeze
  CONDITION_RE = /\b(#{CONDITION_WORDS.join('|')})\b/
  # a IA negou dia, horário ou unidade
  NO_WHAT = '(vaga|vagas|horario|horarios|atendimento|disponibilidade|encaixe|agenda)'.freeze
  NO_WHEN = '(aos?|nos?|nas?|de|em|neste|nesse|nesta|nessa|durante|apos|depois|ate)'.freeze
  DENIAL_RE = Regexp.union(
    /\b(sem|nao (ha|tem|temos|tenho|existe|existem|resta|restam|sobrou|sobraram)|nenhum|nenhuma) (mais )?#{NO_WHAT}\b/,
    /\bnao (atendemos|abrimos|funcionamos|estamos atendendo|estaremos atendendo|havera atendimento) #{NO_WHEN}\b/,
    /\bnao (consigo|conseguimos|e possivel|sera possivel|vai dar|tenho como|temos como) (te |lhe )?(encaixar|agendar|marcar|reservar)\b/,
    /\b(ainda )?nao (abriu|abrimos|foi aberta|esta aberta|liberou|foi liberada|esta liberada|esta disponivel)\b/,
    /\bagenda (de \w+ |do \w+ |da \w+ )?(ainda )?(esta |ficou |fica )?(fechada|lotada|cheia|completa|encerrada)\b/,
    /\b(lotado|lotada|esgotado|esgotada|esgotados|esgotadas|indisponivel|indisponiveis)\b/,
    /\b(estamos|estaremos|estara|esta) (em recesso|fechad[oa]s?)\b/
  )
  # pedido que a clínica não atende: sábado/domingo, depois das 17 h, recesso de fim de ano (18/12 a 11/01)
  OUTSIDE_RE = Regexp.union(
    /\b(sabado|sabados|domingo|domingos|feriado|feriados|recesso|fim de ano|final de ano|natal|ano novo|reveillon)\b/,
    /\b(a noite|de noite|noturno|depois do (trabalho|expediente|servico)|apos o (trabalho|expediente|servico))\b/,
    /\b(depois|apos|a partir) d?(as|a) (17|18|19|20)\b|\b(17|18|19|20|21) ?(h\b|horas?\b|: ?\d{2})/,
    %r{\b(1[89]|2\d|3[01])/12\b|\b(0?[1-9]|1[01])/0?1\b}
  )
  # resposta curta de aceite ("sim", "pode ser")
  AFFIRM_WORDS = ['sim', 'pode ser', 'pode', 'isso', 'esse', 'essa', 'quero', 'ok', 'okay', 'fechado', 'combinado', 'perfeito',
                  'confirmo', 'confirmado', 'claro', 'com certeza', 'bora', 'vamos', 'otimo', 'beleza', 'blz', 'a primeira',
                  'o primeiro', 'a segunda', 'o segundo', 'primeira opcao', 'segunda opcao'].freeze
  AFFIRM_RE = /\A\W*(#{AFFIRM_WORDS.join('|')})\b/
  # despedida/agradecimento: não é pedido sem resposta
  CLOSING_WORDS = %w[ok okay obrigado obrigada obg brigado brigada valeu vlw blz beleza ta bom boa tudo bem certo entendi perfeito
                     combinado ate mais tchau noite tarde dia de nada muito por enquanto e so isso deus abencoe amem igualmente
                     agradeco otimo show legal eu que voce voces vc tb tambem agradecido agradecida gratidao imagina joia
                     pela pelo atencao a o].to_set.freeze
  # 📌 item 434: agradecer não é aceitar. "Obrigada" depois de uma oferta de
  # horário é despedida; só "ok / pode ser / combinado" responde à oferta.
  THANKS_WORDS = %w[obrigado obrigada obg brigado brigada valeu vlw agradeco agradecido agradecida gratidao tchau amem igualmente].to_set.freeze
  # a pergunta da IA era sobre marcar? (só então um "ok" curto é resposta e não despedida)
  BOOKING_ASK_WORDS = ['agendar', 'agendo', 'agendamos', 'marcar', 'marco', 'marcamos', 'reservar', 'reservo', 'reservado', 'horario',
                       'horarios', 'avaliacao', 'consulta', 'prefere', 'qual dia', 'qual unidade', 'qual periodo', 'pode ser',
                       'fico com'].freeze
  BOOKING_ASK_RE = /\b(#{BOOKING_ASK_WORDS.join('|')})\b/

  MOTIVOS = Crm::SchedulingWatch::MOTIVOS

  # messages: lista de Msg (ou hashes com id/from/text/at). pause: motivo da
  # pausa ATIVA do atendente nesta conversa (nil = sem pausa).
  def initialize(messages:, now: Time.current, pause: nil, fixed_texts: Crm::SchedulingWatch.fixed_texts)
    @messages = messages.map { |m| m.is_a?(Msg) ? m : Msg.new(**m.to_h.symbolize_keys.slice(:id, :from, :text, :at)) }.sort_by(&:id)
    @now = now
    @pause = pause.presence
    @fixed = fixed_texts.map { |t| norm(t) }
  end

  def call
    return nil unless split_turns

    @ai_after.any? ? ai_last_case : patient_last_case
  end

  # texto sem acento, minúsculo, um espaço só (as regras são escritas assim)
  def self.norm(text)
    text.to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/, '').downcase.gsub(/\s+/, ' ').strip
  end

  private

  def norm(text) = self.class.norm(text)

  # separa a conversa em: o último turno do paciente, o que a IA disse depois
  # dele e o que ela disse logo antes. false = não há o que analisar.
  def split_turns # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    @turns = @messages.select { |m| %i[paciente ia equipe].include?(m.from) }
    return false if @turns.empty? || @turns.last.from == :equipe

    last_team = @turns.rindex { |m| m.from == :equipe }
    @team_at = last_team ? @turns[last_team].at : nil
    @tail = last_team ? @turns[(last_team + 1)..] : @turns
    last_pat = @tail.rindex { |m| m.from == :paciente }
    return false if last_pat.nil?

    first_pat = last_pat
    first_pat -= 1 while first_pat.positive? && @tail[first_pat - 1].from == :paciente
    @pat_block = @tail[first_pat..last_pat]
    # a consulta foi gravada depois da última fala dele: não há o que vigiar
    return false if @messages.any? { |m| m.from == :nota_agendou && m.id > @pat_block.last.id }

    @ai_after = @tail[(last_pat + 1)..]
    before = @tail[0...first_pat]
    @ai_before = before.reverse.take_while { |m| m.from == :ia }.reverse
    @pat_text = norm(@pat_block.map(&:text).join(' '))
    true
  end

  # ── a IA falou por último e o paciente sumiu ────────────────────────────
  def ai_last_case # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return nil if @now - @tail.last.at < QUIET_AI
    return nil if @pat_text.match?(HARD_NO_RE)
    return human_case if @pat_text.match?(HUMAN_RE)

    if (m = @ai_after.find { |a| fixed?(a) })
      return build('horario_recusado', m.at, "O sistema recusou o horário e pediu outra escolha. #{quote('IA', m)} O paciente não respondeu.")
    end
    if (m = @ai_after.find { |a| denial?(a) })
      return denial_case(m, 'O paciente não respondeu depois.')
    end
    return nil if @pat_text.match?(SOFT_NO_RE)

    if (m = @ai_after.find { |a| promise?(a) })
      return build('reservou_sem_gravar', m.at, "A IA escreveu que ficou reservado e nada foi gravado na Agenda. #{quote('IA', m)}")
    end
    return one_step_case if choice?
    if (m = sticky_promise)
      return build('reservou_sem_gravar', m.at, "A IA escreveu que ficou reservado e nada foi gravado na Agenda. #{quote('IA', m)}")
    end

    handoff_case
  end

  # ── o paciente ficou com a última palavra ───────────────────────────────
  def patient_last_case # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/MethodLength
    return nil if @now - @tail.last.at < WAIT_PATIENT
    return nil if @pat_text.match?(HARD_NO_RE)
    return human_case if @pat_text.match?(HUMAN_RE)

    soft_no = @pat_text.match?(SOFT_NO_RE)
    if soft_no
      # desistiu logo depois de uma negativa: é gente que precisa ver
      if (m = @ai_before.find { |a| fixed?(a) })
        return build('horario_recusado', m.at, "O sistema recusou o horário e o paciente desistiu. #{quote('Paciente', @pat_block.last)}",
                     tipo: 'equipe')
      end
      if (m = @ai_before.find { |a| denial?(a) })
        return denial_case(m, "O paciente desistiu. #{quote('Paciente', @pat_block.last)}")
      end

      return nil
    end
    if (m = sticky_promise)
      return build('reservou_sem_gravar', m.at, "A IA escreveu que ficou reservado e nada foi gravado na Agenda. #{quote('IA', m)}")
    end
    return nil if closing? || !intent?

    waited = "#{quote('Paciente', @pat_block.last)} Ninguém respondeu."
    waited = "#{waited} O atendente de IA está pausado nesta conversa." if @pause
    build('sem_resposta', @pat_block.first.at, waited, tipo: @pause ? 'equipe' : 'sistema')
  end

  # ── peças ───────────────────────────────────────────────────────────────
  def build(motivo, desde, resumo, tipo: nil)
    { motivo: motivo, tipo: tipo || MOTIVOS.dig(motivo, :tipo), rotulo: MOTIVOS.dig(motivo, :rotulo),
      resumo: resumo.squish.truncate(320), desde: desde, msg: @pat_block.last.id }
  end

  def quote(who, message)
    "#{who}: \"#{message.text.to_s.squish.truncate(110)}\"."
  end

  # negou × pedido que a clínica não atende (sábado, depois das 17 h, recesso)
  def denial_case(message, tail_text)
    outside = @pat_text.match?(OUTSIDE_RE) || denial_sentences(message).any? { |s| s.match?(OUTSIDE_RE) }
    motivo = outside ? 'nao_atende' : 'negado'
    lead = outside ? 'O paciente pediu algo que a clínica não atende e a IA negou.' : 'A IA negou dia, horário ou unidade.'
    build(motivo, message.at, "#{lead} #{quote('IA', message)} #{tail_text}")
  end

  # escolheu horário (ou disse sim) e a conversa parou no passo seguinte
  def one_step_case
    asked = @ai_after.last
    build('a_um_passo', @pat_block.last.at,
          "O paciente escolheu e a conversa parou a um passo. #{quote('Paciente', @pat_block.last)} #{quote('IA', asked)}")
  end

  # 📌 item 434: o paciente pediu uma pessoa e ninguém da equipe falou depois
  def human_case
    build('pediu_humano', @pat_block.last.at, "O paciente pediu para falar com uma pessoa. #{quote('Paciente', @pat_block.last)}")
  end

  # a IA chamou a equipe, ninguém assumiu e o paciente queria marcar
  def handoff_case
    note = @messages.reverse.find { |m| m.from == :nota_humano && (@team_at.nil? || m.at > @team_at) }
    return nil if note.nil? || !intent? || @now - note.at < QUIET_AI

    build('sem_resposta', note.at, 'A IA pediu atendimento humano, se calou e ninguém da equipe assumiu.', tipo: 'equipe')
  end

  def fixed?(message)
    text = norm(message.text)
    @fixed.any? { |f| text.include?(f) }
  end

  def sentences(message)
    message.text.to_s.split(/(?<=[.!?\n])/).map { |s| [norm(s), s.strip.end_with?('?')] }
  end

  def denial_sentences(message)
    sentences(message).map(&:first).grep(DENIAL_RE)
  end

  def denial?(message)
    !fixed?(message) && denial_sentences(message).any?
  end

  # promessa de verdade: frase afirmativa, sem condição antes, e SEM a nota de
  # agendamento logo antes (com a nota, a promessa foi cumprida)
  def promise?(message)
    return false if fixed?(message) || backed?(message)
    # 📌 item 434: "Então fico com amanhã às 08:30. Pode ser?" ainda é pergunta:
    # mensagem que termina perguntando não é reserva feita
    return false if message.text.to_s.strip.end_with?('?')

    sentences(message).any? do |text, question|
      match = text.match(PROMISE_RE)
      match && !question && !match.pre_match.match?(CONDITION_RE)
    end
  end

  def backed?(message)
    @messages.any? { |m| m.from == :nota_agendou && m.at <= message.at + 2.minutes && m.at >= message.at - PROMISE_BACKED }
  end

  # promessa antiga que continua de pé: ninguém da equipe falou depois (o tail
  # já começa depois da equipe) e o paciente não adiou nem recusou depois dela
  def sticky_promise
    promise = @tail.reverse.find { |m| m.from == :ia && promise?(m) }
    return nil if promise.nil?

    backed_off?(promise) ? nil : promise
  end

  # depois da promessa o paciente adiou ou recusou?
  def backed_off?(promise)
    later = norm(@tail.select { |m| m.from == :paciente && m.id > promise.id }.map(&:text).join(' '))
    later.match?(SOFT_NO_RE) || later.match?(HARD_NO_RE)
  end

  def offer?(message)
    return false if fixed?(message)

    text = norm(message.text)
    text.match?(TIME_RE) && text.match?(DAY_RE)
  end

  # escolheu: disse dia E hora; ou dia/hora/período depois de uma oferta; ou
  # um "sim / pode ser" logo depois de a IA oferecer horário
  def choice?
    time = @pat_text.match?(TIME_RE)
    day = @pat_text.match?(DAY_RE)
    return true if time && day
    return true if [time, day, @pat_text.match?(PERIOD_RE)].any? && offered_before?

    @pat_text.match?(AFFIRM_RE) && @ai_before.any? { |m| offer?(m) }
  end

  def offered_before?
    @turns.any? { |m| m.from != :paciente && m.id < @pat_block.first.id && offer?(m) }
  end

  # a IA perguntou algo sobre marcar ("posso agendar?", "qual horário prefere?")
  def booking_question?(message)
    message.text.to_s.strip.end_with?('?') && norm(message.text).match?(BOOKING_ASK_RE)
  end

  # deu sinal de querer marcar em algum momento da janela?
  def intent?
    return true if choice?
    return true if @turns.any? { |m| m.from != :paciente && offer?(m) }

    @turns.any? { |m| m.from == :paciente && norm(m.text).match?(INTENT_RE) }
  end

  # só agradecimento/despedida — a não ser que seja a resposta a uma pergunta
  # ou oferta da IA ("pode ser segunda às 8h?" → "ok")
  def closing? # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    words = @pat_text.scan(/[a-z]+/)
    return false if words.empty? && @pat_text.match?(/\d/)
    return false unless words.all? { |w| CLOSING_WORDS.include?(w) }
    return true if words.any? { |w| THANKS_WORDS.include?(w) } # agradeceu: é despedida, mesmo depois de uma oferta

    last_ai = @ai_before.last
    !(last_ai && (offer?(last_ai) || booking_question?(last_ai)))
  end
end
