# 📡 Item 427 (27/11): RADAR DA JORNADA — o segundo Radar de Oportunidades.
#
# O Radar de Oportunidades (Crm::OpportunityRadarService) cuida da ENTRADA
# (Novos Contatos, Envio de Orçamento): paciente querendo agendar. Este aqui
# cuida do resto da jornada — de Agendamento de Consulta até Consulta Pós Op
# — onde a oportunidade é outra: o paciente que já marcou e quer remarcar,
# o que saiu da consulta com dúvida sobre a cirurgia, o que espera o exame,
# o que está ansioso no pós-operatório.
#
# Mesmo motor, mesma lista de avisos do Meu Painel (nada muda lá), mas com:
# - chave de agente própria ('journey_radar'): interruptor, prompt, modelo e
#   vigias próprios na tela de Agentes de IA;
# - memória própria de "já analisei" (journey_checked) e de última rodada
#   (journey_last_run), para não atrapalhar a contagem do Radar da entrada;
# - teto próprio de análises por rodada.
#
# Cada vigia = coluna + painel de quem recebe o aviso + janela de horas.
# Duas vigias na MESMA coluna (ex.: Natália e Vaneide) = o aviso aparece no
# Meu Painel das duas.
class Crm::JourneyRadarService < Crm::OpportunityRadarService
  AGENT_KEY = 'journey_radar'.freeze
  RADAR_TAG = 'jornada'.freeze
  CHECKED_KEY = 'journey_checked'.freeze
  LAST_RUN_KEY = 'journey_last_run'.freeze
  DEFAULT_WAIT_MINUTES = 15
  MAX_ANALYSES_PER_RUN = 15
  MAX_ANALYSES_MANUAL = 40

  OUTPUT_SCHEMA = {
    type: 'object',
    properties: {
      oportunidade: {
        type: 'boolean',
        description: 'true se o paciente precisa de atenção da equipe AGORA para não se perder na jornada ' \
                     '(remarcar, dúvida sobre cirurgia/exame/valor, ansiedade, queixa no pós-operatório)'
      },
      motivo: { type: 'string', description: 'Por que este card precisa de atenção, em 1 frase concreta (cite o que o paciente disse)' },
      acao: {
        type: 'string',
        description: 'Orientação para a atendente em tom PROFESSORAL e calmo (1-2 frases): o que fazer e por quê, ' \
                     'sem tom de alarme — exceto queixa clínica do pós-operatório, que vai direto para a equipe médica'
      }
    },
    required: %w[oportunidade motivo acao],
    additionalProperties: false
  }.freeze

  SYSTEM_PROMPT = <<~PROMPT.freeze
    Você é o Radar da Jornada da CEVICO (clínica oftalmológica). Vai receber
    a conversa de um paciente que JÁ ESTÁ na jornada (consulta marcada ou já
    feita, exame, indicação de cirurgia, cirurgia ou pós-operatório) e que
    está esperando resposta da clínica há um tempo.

    Decida se ele precisa de atenção da equipe para não se perder no caminho.

    oportunidade=true quando houver sinal claro de um destes:
    - CONSULTA MARCADA: quer remarcar, desmarcar, confirmar, pergunta
      endereço/horário/preparo, ou avisa que pode não ir.
    - DEPOIS DA CONSULTA: dúvida sobre a cirurgia, o exame, o valor, a forma
      de pagamento, a data; pediu orçamento; disse que vai pensar; mostrou
      medo ou insegurança; quer marcar o exame ou a cirurgia.
    - CIRURGIA MARCADA OU FEITA: dúvida sobre preparo, colírios, retorno,
      recuperação; queixa de dor, vermelhidão, piora da visão.
    oportunidade=false para agradecimento, "ok", conversa já resolvida ou
    mensagem que não pede nada.

    - motivo: DIRETO ao ponto — cite concretamente o que o paciente disse.
    - acao: tom PROFESSORAL e tranquilo, como um bom professor orientando a
      atendente: o que fazer e por quê, sem pressão comercial e sem palavras
      de urgência. O paciente desta fase costuma estar ANSIOSO: oriente
      acolher, responder a dúvida com calma, reforçar a segurança e dizer o
      próximo passo (data, exame, retorno). Ex.: "Vale explicar com calma
      como é a recuperação do PRK e oferecer duas datas para a cirurgia —
      quem sai da consulta com a dúvida respondida costuma fechar."
    - EXCEÇÃO: queixa clínica no pós-operatório (dor forte, perda de visão,
      olho muito vermelho) → acao orienta passar para a equipe médica hoje.
    Escreva em português do Brasil.
  PROMPT
end
