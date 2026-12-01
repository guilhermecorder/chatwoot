# 🧭 item 446 (01/12) — QUEM está em cada etapa da jornada e DE ONDE veio.
# Os acontecimentos são os MESMOS da Jornada do Meu Painel (Crm::JourneyService,
# mesma régua e lente 'cevico'), só que guardando o contato de cada um. Cada
# contato ganha a fonte (Crm::Acquisition::Fontes, pelo 1º toque do
# Crm::AcquisitionChannel) e a caixa de entrada da 1ª conversa dele.
class Crm::Acquisition::People
  FONTES = Crm::Acquisition::Fontes
  # chave da tela → chave da Jornada ("faltaram" é o desvio "faltas" de lá; *_av = Crm::JourneyService::EVALUATION_STEPS)
  JOURNEY_KEYS = {
    'chegaram' => 'chegaram', 'conversaram' => 'conversaram', 'orcamento' => 'orcamento', 'agendaram' => 'agendaram',
    'confirmaram' => 'confirmaram', 'compareceram' => 'compareceram', 'faltaram' => 'faltas', 'indicacoes' => 'indicacoes',
    'fecharam' => 'fecharam', 'operaram' => 'operaram',
    # só a AVALIAÇÃO (1ª consulta), pela data da consulta — o bloco "Agendamento" do Meu Painel 3
    'avaliacoes_av' => 'avaliacoes_av', 'confirmaram_av' => 'confirmaram_av', 'compareceram_av' => 'compareceram_av', 'faltaram_av' => 'faltaram_av'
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

  def fonte_of(contact_id)
    FONTES.key_for(@results[contact_id])
  end

  # prepara a fonte de todos os contatos das etapas pedidas (e de ids avulsos)
  def classify!(keys = KEYS, whiches: %i[agora antes], extra_ids: [])
    ids = keys.product(whiches).flat_map { |key, which| events(key, which).map(&:first) }
    ids = (ids + extra_ids).compact.uniq - @results.keys
    classifier = Crm::AcquisitionChannel.new(account)
    ids.each_slice(SLICE) { |slice| @results.merge!(classifier.for_contacts(slice)) }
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
