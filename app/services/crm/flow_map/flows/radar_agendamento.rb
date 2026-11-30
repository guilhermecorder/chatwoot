# 📡 Radar do agendamento (item 434) — Crm::SchedulingRadar::Pass, disparado
# pela rodada de 15 min do vigia (Crm::SchedulingWatchJob) nos horários marcados.
class Crm::FlowMap::Flows::RadarAgendamento
  FLOW = Crm::FlowMap::Flow.define(:radar_agendamento) do # rubocop:disable Metrics/BlockLength
    name 'Radar do agendamento'
    group 'Atendimento ao paciente'
    icon 'i-lucide-radar'
    color '#D97706'
    what 'passa nas colunas do agendamento em horário fixo, lê cada conversa e conduz: agenda, retoma, encerra ou chama a equipe'
    config tab: 'agentes'
    trigger :cron, 'Horário de passada (08h, 11h, 14h, 18h)'
    jobs 'Crm::SchedulingRadarJob'

    node :cercas, 'Parceiro, teste, IA desligada, consulta ou etiqueta?', kind: :decision
    node :andando, 'Conversa andando ou equipe conduzindo?', kind: :decision
    node :mudou, 'Mudou desde a última leitura?', kind: :decision
    node :le, 'IA lê a conversa inteira e dá o veredito', kind: :ai
    node :modo, 'Modo: sombra ou ativo?', kind: :decision
    node :registra, 'Só registra o que faria', kind: :output
    node :veredito, 'Qual veredito?', kind: :decision
    node :janela, 'Dentro das 24 h do WhatsApp?', kind: :decision
    node :atendente, 'Devolve ao Atendente (agenda ou retoma)', kind: :output
    node :modelo, 'Mensagem modelo (1 a cada N dias)', kind: :output
    node :encerra, 'Encerrar: leitura e etiqueta de perda', kind: :output
    node :adia, 'Adiou: anota a chamada de volta', kind: :output
    node :tarefa, 'Equipe: uma tarefa no Meu Painel', kind: :output
    node :aviso, 'Aviso às responsáveis com o que sobrou', kind: :output
    node :fim, 'Fim', kind: :end

    edge :trigger, :cercas
    edge :cercas, :fim, 'sim (não entra)'
    edge :cercas, :andando, 'não'
    edge :andando, :fim, 'sim (nada)'
    edge :andando, :mudou, 'não'
    edge :mudou, :le, 'sim'
    edge :mudou, :modo, 'não (veredito guardado)'
    edge :le, :modo
    edge :modo, :registra, 'sombra'
    edge :registra, :aviso
    edge :modo, :veredito, 'ativo'
    edge :veredito, :janela, 'agendar ou retomar'
    edge :janela, :atendente, 'sim'
    edge :janela, :modelo, 'não'
    edge :veredito, :encerra, 'encerrar'
    edge :veredito, :adia, 'adiou'
    edge :veredito, :tarefa, 'equipe'
    edge :veredito, :aviso, 'nada'
    edge :atendente, :aviso
    edge :modelo, :aviso
    edge :encerra, :aviso
    edge :adia, :aviso
    edge :tarefa, :aviso
    edge :aviso, :fim

    live do |account|
      cfg = Crm::SchedulingRadar.config(ai(account))
      last = Crm::SchedulingRadar.passes(ai(account), limit: 1).first || {}
      {
        enabled: cfg['enabled'],
        last_run_at: last['finished_at'] || last['started_at'],
        counters: {
          'modo' => (cfg['mode'] == 'ativo' ? 'ativo' : 'sombra'),
          'passadas por dia' => cfg['times'].size,
          'lidas na última passada' => last['lidas'].to_i,
          'leituras (7 dias)' => usage_count(account, Crm::SchedulingRadar::AGENT_KEY, 7.days.ago)
        }
      }
    end
  end

  def self.flow
    FLOW
  end
end
