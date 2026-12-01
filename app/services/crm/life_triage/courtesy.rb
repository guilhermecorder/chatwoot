# 🙏 TRIAGEM DA LIFE: a última fala do cliente é só CORTESIA? (01/12/2026, achado no ar no primeiro dia do
# Conversas 2.0: os 2 "quentes" eram "Um ótimo e abençoado final de ano" e um 👍 que ninguém respondeu; o Guilherme:
# "Sim, ajusta".) Agradecimento, "ok", despedida, votos e emoji, DEPOIS de a LIFE já ter falado, não são alguém
# esperando resposta: a conversa sai da fila de trabalho e vai para "Em follow-up · Só agradeceu".
#
# Regra, de propósito conservadora (na dúvida, a pessoa continua na fila):
#   · não é cortesia se tem "?", número, link, mais de MAX_WORDS palavras, ou uma resposta curta que pede ação
#     ("sim", "não", "pode", "quero"…);
#   · não é cortesia se for só um cumprimento de abertura ("oi", "bom dia"): quem volta dizendo "bom dia" quer conversar;
#   · é cortesia quando TODAS as palavras são de cortesia e há pelo menos uma de fecho;
#   · fecho FORTE (obrigado, valeu, amém, abençoado, feliz, tchau, abraço…) vale sempre;
#   · fecho FRACO ("ok", "combinado", "perfeito", 👍 sozinho…) só vale quando a última fala da LIFE NÃO era uma
#     pergunta: depois de "posso te mandar o orçamento?", um "ok" é resposta e alguém precisa continuar.
# Foto, áudio, PDF ou vídeo nunca são cortesia: quem decide isso é Crm::LifeTriage::Facts, que só chama aqui quando a
# mensagem não tem anexo e a LIFE já tinha falado antes.
module Crm::LifeTriage::Courtesy
  MAX_WORDS = 14

  # resposta curta que pede ação nossa: nunca é cortesia
  ANSWERS = %w[s n ss sim nao pode podem claro quero queria manda mande envia envie fechado fechar bora vamos].to_set.freeze

  # fecho forte: agradecer, desejar algo, despedir-se
  STRONG = %w[
    obrigado obrigada obrigadao obg obgd brigado brigada valeu vlw grato grata agradeco agradecido agradecida gratidao
    amem igualmente abencoado abencoada abencoe abencoados feliz felicidades sucesso
    tchau abraco abracos
  ].to_set.freeze

  # fecho fraco: confirmar que entendeu (depois de uma pergunta nossa, é resposta)
  WEAK = %w[
    ok okay okk blz beleza certo certinho show top joia legal massa entendi entendido combinado perfeito maravilha
    excelente tranquilo tranquila otimo otima
  ].to_set.freeze

  # palavras que acompanham a cortesia sem mudar o sentido
  FILLERS = %w[
    oi oii oie ola opa bom boa dia tarde noite tudo bem muito muitissimo demais mesmo
    que uma uns para pra por com sua seu seus suas nos voce voces vcs tambem tbm tmb ate mais logo breve
    semana fim final ano novo natal festas feriado descanso trabalho familia deus fique fica ficar paz saude
    aguardo aguardando aqui qualquer coisa
    kkk kkkk rsrs haha
  ].to_set.freeze

  module_function

  # after_question: a última fala da LIFE antes desta terminou em pergunta?
  def courtesy?(text, after_question: false) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    raw = text.to_s
    return false if raw.include?('?') || raw.match?(Crm::LeadSignal::URL)

    words = Crm::LeadSignal.plain(raw).split
    return !after_question if words.empty? # só emoji, figurinha sem texto ou pontuação
    return false if words.size > MAX_WORDS || words.any? { |w| w.match?(/\d/) || ANSWERS.include?(w) }
    return false unless words.all? { |w| w.length < 3 || STRONG.include?(w) || WEAK.include?(w) || FILLERS.include?(w) || laugh?(w) }
    return true if words.any? { |w| STRONG.include?(w) }

    !after_question && words.any? { |w| WEAK.include?(w) }
  end

  # "kkkkkk", "rsrsrs", "hahaha"
  def laugh?(word)
    word.match?(/\A(?:k{2,}|(?:rs)+|(?:ha)+h?|(?:he)+)\z/)
  end
end
