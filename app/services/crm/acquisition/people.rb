# 🧭 item 446 (01/12) — QUEM está em cada etapa da jornada e DE ONDE veio.
# Os acontecimentos são os MESMOS da Jornada do Meu Painel (Crm::JourneyService,
# mesma régua e lente 'cevico'), só que guardando o contato de cada um. Cada
# contato ganha a fonte (Crm::Acquisition::Fontes, pelo 1º toque do
# Crm::AcquisitionChannel) e a caixa de entrada da 1ª conversa dele.
# 🧭 item 451 (02/12): a fonte agora vem do RASTRO (Crm::Acquisition::Rastro: clique →
# equipe parceiro/indicação → 1ª conversa → equipe → Sem origem com motivo), com a
# evidência e o motivo de cada um; e entram as etapas da TURMA da cirurgia (das
# consultas realizadas do período: indicação → fechou → operou, mesmo que depois)
# e a atividade "cirurgias marcadas" (Crm::JourneyService).
class Crm::Acquisition::People
  FONTES = Crm::Acquisition::Fontes
  # chave da tela → chave da Jornada ("faltaram" é o desvio "faltas" de lá; *_av = Crm::JourneyService::EVALUATION_STEPS)
  JOURNEY_KEYS = {
    'chegaram' => 'chegaram', 'conversaram' => 'conversaram', 'orcamento' => 'orcamento', 'agendaram' => 'agendaram',
    'confirmaram' => 'confirmaram', 'compareceram' => 'compareceram', 'faltaram' => 'faltas', 'indicacoes' => 'indicacoes',
    'fecharam' => 'fecharam', 'operaram' => 'operaram',
    # só a AVALIAÇÃO (1ª consulta), pela data da consulta — o bloco "Agendamento" do Meu Painel 3
    'avaliacoes_av' => 'avaliacoes_av', 'confirmaram_av' => 'confirmaram_av', 'compareceram_av' => 'compareceram_av', 'faltaram_av' => 'faltaram_av',
    # 🧭 item 451: a turma das consultas realizadas (consultas_tm = compareceram_av) e a atividade nova
    'indicacao_tm' => 'indicacao_tm', 'fecharam_tm' => 'fecharam_tm', 'operaram_tm' => 'operaram_tm',
    'cirurgias_marcadas' => 'cirurgias_marcadas'
  }.freeze
  KEYS = JOURNEY_KEYS.keys.freeze
  NO_INBOX = ['sem_caixa', 'Sem conversa'].freeze
  SLICE = 2000

  attr_reader :account, :since, :until_at, :compare

  def initialize(account:, since:, until_at:, compare:)
    @account = account
    @since = since
    @until_at = until_at
    @compare = compare
    @lens = Crm::SourceLens.for(account, Crm::Source::OWN_KEY)
    @journey = Crm::JourneyService.new(account: account, since: since, until_at: until_at, lens: @lens, compare: compare)
    @events = {}
    @results = {}
    @traces = {}
    @rastro = Crm::Acquisition::Rastro.new(account)
  end

  # [[contact_id, data], …] de uma etapa no período (:agora) ou na base de comparação (:antes)
  def events(key, which = :agora)
    @events[[key, which]] ||= begin
      from, upto = range(which)
      @journey.events(JOURNEY_KEYS.fetch(key), from, upto).select { |_, at| at.present? }
    end
  end

  def range(which)
    which == :antes ? [compare.since, compare.until_at] : [since, until_at]
  end

  # o resultado do Crm::AcquisitionChannel (classifica em lote quem ainda não foi visto)
  def result_of(contact_id)
    @results[contact_id]
  end

  # a fonte pelo rastro (item 451); quem não passou pelo classify! fica com a régua do clique
  def fonte_of(contact_id)
    @traces[contact_id]&.fonte || FONTES.key_for(@results[contact_id])
  end

  # como a fonte foi reconhecida: 'clique' | 'mensagem' | 'caixa' | 'equipe' | nil (Sem origem)
  def evidencia_of(contact_id)
    @traces[contact_id]&.evidencia
  end

  # por que ficou Sem origem (Crm::Acquisition::Rastro::MOTIVOS) ou nil
  def motivo_of(contact_id)
    @traces[contact_id]&.motivo
  end

  # prepara a fonte de todos os contatos das etapas pedidas (e de ids avulsos)
  def classify!(keys = KEYS, whiches: %i[agora antes], extra_ids: [])
    ids = keys.product(whiches).flat_map { |key, which| events(key, which).map(&:first) }
    ids = (ids + extra_ids).compact.uniq - @traces.keys
    classifier = Crm::AcquisitionChannel.new(account)
    ids.each_slice(SLICE) do |slice|
      results = classifier.for_contacts(slice)
      @results.merge!(results)
      @traces.merge!(@rastro.for_contacts(slice, results))
    end
    self
  end

  # [chave, nome] da caixa da 1ª conversa (sem conversa → "Sem conversa")
  def inbox_of(contact_id)
    inbox = inboxes[contact_id]
    inbox ? [inbox[:id].to_s, inbox[:name].presence || "Caixa #{inbox[:id]}"] : NO_INBOX
  end

  private

  def inboxes
    @inboxes ||= begin
      ids = @events.values.flat_map { |list| list.map(&:first) }.compact.uniq
      ids.each_slice(SLICE).with_object({}) do |slice, map|
        map.merge!(Crm::PatientKind.origin_inbox_by_contact(account, slice))
      end
    end
  end
end
