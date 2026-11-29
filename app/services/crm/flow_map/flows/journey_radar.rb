# 📡 Radar da Jornada (item 427) — o segundo Radar: mesmo motor do Radar de
# Oportunidades (app/services/crm/journey_radar_service.rb), rodando no mesmo
# relógio (Crm::OpportunityRadarJob), com vigias da consulta marcada ao pós-op.
class Crm::FlowMap::Flows::JourneyRadar
  FLOW = Crm::FlowMap::Flow.define(:journey_radar) do # rubocop:disable Metrics/BlockLength
    name 'Radar da Jornada'
    group 'Vendas e fechamento'
    icon 'i-lucide-route'
    color '#0F766E'
    what 'vigia da consulta marcada ao pós-op e avisa o painel quando o paciente precisa de atenção'
    config tab: 'agentes', anchor: 'journey_radar'
    trigger :cron, 'A cada 10 min (07:30–18:00), junto com o 1º Radar'
    jobs 'Crm::OpportunityRadarJob'

    node :horario, 'Dentro de 07:30–18:00 (ou 20h/00h/04h)?', kind: :decision
    node :ligado, 'Radar da Jornada ligado e com vigias?', kind: :decision
    node :vigia, 'Para cada vigia (coluna + pessoa + janela)', kind: :loop
    node :candidatos, 'Conversas abertas esperando resposta (≤ 80)'
    node :pula, 'Aviso vivo ou checada há < 6 h?', kind: :decision
    node :ia, 'IA lê a conversa (fase da jornada)', kind: :ai
    node :oportunidade, 'Precisa de atenção?', kind: :decision
    node :alerta, 'Aviso no Meu Painel (1ª pessoa; 2 vigias = as duas)', kind: :output
    node :reserva, 'Sem resposta no prazo → passa para a reserva', kind: :output
    node :grava, 'Grava avisos, memória e última rodada próprias'
    node :fim, 'Fim', kind: :end

    edge :trigger, :horario
    edge :horario, :fim, 'não'
    edge :horario, :ligado, 'sim'
    edge :ligado, :fim, 'não'
    edge :ligado, :vigia, 'sim'
    edge :vigia, :candidatos
    edge :candidatos, :pula
    edge :pula, :grava, 'sim'
    edge :pula, :ia, 'não'
    edge :ia, :oportunidade
    edge :oportunidade, :alerta, 'sim'
    edge :alerta, :reserva
    edge :reserva, :grava
    edge :oportunidade, :grava, 'não'
    edge :grava, :fim

    live do |account|
      st = ai(account)['opportunity_state'] || {}
      watchers = Array(ai(account).dig('agents', 'journey_radar', 'watchers'))
      {
        enabled: agent_enabled?(account, 'journey_radar'),
        last_run_at: st['journey_last_run_at'],
        counters: {
          'avisos vivos' => Array(st['alerts']).count { |a| a['radar'] == 'jornada' },
          'vigias' => watchers.size,
          'análises (7 dias)' => usage_count(account, 'journey_radar', 7.days.ago)
        }
      }
    end
  end

  def self.flow
    FLOW
  end
end
