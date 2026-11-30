# 🗣️ Atendente de Agendamento (WhatsApp) — passos reais de
# app/jobs/crm/responder_agent_job.rb e responder_agent_service.rb (rodada 188).
class Crm::FlowMap::Flows::AtendenteAgendamento
  FLOW = Crm::FlowMap::Flow.define(:atendente_agendamento) do # rubocop:disable Metrics/BlockLength
    name 'Atendente de Agendamento'
    group 'Atendimento ao paciente'
    icon 'i-lucide-message-square-heart'
    color '#059669'
    what 'conversa com o paciente no WhatsApp da recepção até a consulta agendada (Roteiro CEVICO + agenda viva)'
    config tab: 'agentes', anchor: 'atendente_agendamento'
    trigger :event, 'Mensagem do paciente na caixa e coluna dele (espera 12 s)'
    # 🛟 item 291: resgate a cada 5 min · 🔎 item 433: vigia do agendamento a cada 15 min
    jobs 'Crm::ResponderAgentJob', 'Crm::ResponderRescueJob', 'Crm::SchedulingWatchJob'

    node :ligado, 'Agente ligado, caixa e coluna dele?', kind: :decision
    node :ultima, 'Ainda é a última mensagem?', kind: :decision
    node :modo, 'Modo: sombra ou ao vivo?', kind: :decision
    node :teto_sombra, 'Passou do teto de conversas/dia da sombra?', kind: :decision
    node :contexto, 'Contexto: agora, contato, coluna, vagas, consulta futura'
    node :ia, 'IA lê Roteiro + etapa e decide (até 3 msgs)', kind: :ai
    node :nota, 'Nota interna 🕶️ teria respondido (nada ao paciente)', kind: :output
    node :pausado, 'Humano assumiu (pausado)?', kind: :decision
    node :agendar, 'IA pediu para agendar?', kind: :decision
    node :vaga, 'Trava a vaga + confere + grava na Agenda', kind: :decision
    node :outra, 'Diz que a vaga foi preenchida e pede outra', kind: :output
    node :envia, 'Envia até 3 balões espaçados (confirma só depois de gravar)', kind: :output
    node :move, 'Move o card para a coluna de agendado'
    node :humano, 'IA chamou humano?', kind: :decision
    node :pausa, 'Pausa o agente nesta conversa'
    node :fim, 'Fim', kind: :end

    edge :trigger, :ligado
    edge :ligado, :fim, 'não'
    edge :ligado, :ultima, 'sim'
    edge :ultima, :fim, 'não'
    edge :ultima, :modo, 'sim'
    edge :modo, :teto_sombra, 'sombra'
    edge :teto_sombra, :fim, 'sim'
    edge :teto_sombra, :contexto, 'não'
    edge :modo, :pausado, 'ao vivo'
    edge :pausado, :fim, 'sim'
    edge :pausado, :contexto, 'não'
    edge :contexto, :ia
    edge :ia, :nota, 'sombra'
    edge :nota, :fim
    edge :ia, :agendar, 'ao vivo'
    edge :agendar, :vaga, 'sim'
    edge :vaga, :outra, 'não validou'
    edge :outra, :fim
    edge :vaga, :envia, 'gravou'
    edge :agendar, :envia, 'não'
    edge :envia, :move
    edge :move, :humano
    edge :humano, :pausa, 'sim'
    edge :humano, :fim, 'não'
    edge :pausa, :fim

    live do |account|
      cfg = ai(account).dig('agents', 'atendente_agendamento') || {}
      events = Array(ai(account).dig('atendente_agendamento_state', 'events'))
      {
        enabled: agent_enabled?(account, 'atendente_agendamento') && Array(cfg['inbox_ids']).any?,
        last_run_at: last_at(events) || usage_last(account, 'atendente_agendamento'),
        counters: {
          'modo' => (Crm::ResponderAgentJob.live_mode?(cfg) ? 'ao vivo' : 'sombra'),
          'caixas em que atende' => Array(cfg['inbox_ids']).size,
          'colunas dele' => Array(cfg['stage_ids']).size + (cfg['no_card'] == true ? 1 : 0),
          'notas de sombra hoje' => count_today(events),
          'leituras (7 dias)' => usage_count(account, 'atendente_agendamento', 7.days.ago)
        }
      }
    end
  end

  def self.flow
    FLOW
  end
end
