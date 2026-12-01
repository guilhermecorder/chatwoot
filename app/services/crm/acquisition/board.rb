# 🧭 item 446 (01/12) — "Visão geral" do Meu Painel · Aquisição: uma grade com o
# total e as 5 fontes nas colunas e as etapas nas linhas (novos contatos →
# cirurgia realizada), com a base de comparação, o INVESTIMENTO, o custo por
# etapa, a receita e o ROAS de cada fonte, e a linha do tempo (dia; mês acima de
# ~3 meses). As etapas são as da Jornada (Crm::Acquisition::People); a receita é
# a mesma régua do Financeiro & CAC (Crm::AcquisitionPatients: valor das cirurgias
# do período, parceiros fora). Tem R$: só administrador ou quem tem inicio.aquisicao.
class Crm::Acquisition::Board
  FONTES = Crm::Acquisition::Fontes
  ETAPAS = [
    ['chegaram', 'Novos contatos'], ['orcamento', 'Orçamento enviado'], %w[agendaram Agendamento],
    %w[confirmaram Confirmação], %w[compareceram Comparecimento], ['indicacoes', 'Indicação de cirurgia'],
    %w[fecharam Fechamento], ['operaram', 'Cirurgia realizada']
  ].freeze
  ETAPA_KEYS = ETAPAS.map(&:first).freeze
  SERIE_KEYS = %w[chegaram agendaram].freeze

  def initialize(account:, since:, until_at:, compare:)
    @account = account
    @since = since
    @until_at = until_at
    @compare = compare
    @people = Crm::Acquisition::People.new(account: account, since: since, until_at: until_at, compare: compare)
    @monthly = FONTES.by_month?(since, until_at)
  end

  def call
    @people.classify!(ETAPA_KEYS, extra_ids: revenue_contact_ids)
    {
      periodo: FONTES.periodo(@since, @until_at),
      comparacao: @compare.to_h,
      balde: @monthly ? 'mes' : 'dia',
      fontes: FONTES.list,
      etapas: ETAPAS.map { |key, label| { key: key, label: label } },
      colunas: { 'total' => coluna(nil) }.merge(FONTES::KEYS.index_with { |fonte| coluna(fonte) })
    }
  end

  private

  def coluna(fonte)
    invest = spend_total(fonte, :agora)
    etapas = ETAPA_KEYS.index_with { |key| { valor: count(key, :agora, fonte), anterior: count(key, :antes, fonte) } }
    receita = revenue(fonte)
    money = fonte.nil? || FONTES.paid?(fonte)
    { etapas: etapas, investimento: invest, investimento_anterior: spend_total(fonte, :antes), receita: receita,
      roas: money ? FONTES.ratio(receita, invest) : nil,
      custo_por: money ? ETAPA_KEYS.index_with { |key| FONTES.per(invest, etapas[key][:valor]) } : nil,
      serie: serie(fonte) }
  end

  # quantos na etapa (nil = todas as fontes)
  def count(key, which, fonte)
    return @people.events(key, which).size if fonte.nil?

    tallies[[key, which]][fonte].to_i
  end

  def tallies
    @tallies ||= Hash.new do |h, (key, which)|
      h[[key, which]] = @people.events(key, which).map { |id, _| @people.fonte_of(id) }.tally
    end
  end

  # ── investimento ───────────────────────────────────────────────────────
  def daily_spend(fonte, which)
    @daily_spend ||= {}
    @daily_spend[[fonte, which]] ||= if fonte.nil?
                                       FONTES::PAID.map { |paid| daily_spend(paid, which) }
                                                   .reduce { |a, b| a.merge(b) { |_, x, y| x + y } }
                                     else
                                       Crm::Acquisition::Spend.daily(@account, fonte, *FONTES.dates(*@people.range(which)))
                                     end
  end

  def spend_total(fonte, which)
    daily_spend(fonte, which).values.sum.to_f.round(2)
  end

  # ── receita (a régua do Financeiro & CAC) ──────────────────────────────
  def patients
    @patients ||= Crm::AcquisitionPatients.new(@account, from: @since.in_time_zone(FONTES::TZ).to_date,
                                                         to: @until_at.in_time_zone(FONTES::TZ).to_date)
  end

  def revenue_keys
    @revenue_keys ||= begin
      partner_ids = Crm::PartnerGuard.excluded_contact_ids(@account).to_set
      patients.revenue_keys.reject { |key| patients.partner?(key) || (key.is_a?(Integer) && partner_ids.include?(key)) }
    rescue StandardError => e
      Rails.logger.warn "[CEVICO aquisição] receita do período: #{e.class}: #{e.message}"
      []
    end
  end

  def revenue_contact_ids
    revenue_keys.grep(Integer)
  end

  def revenue_by_fonte
    @revenue_by_fonte ||= revenue_keys.each_with_object(Hash.new(0.0)) do |key, acc|
      fonte = key.is_a?(Integer) ? @people.fonte_of(key) : 'outros'
      acc[fonte] += patients.revenue_of(key).to_f
    end
  end

  def revenue(fonte)
    (fonte.nil? ? revenue_by_fonte.values.sum : revenue_by_fonte[fonte]).round(2)
  end

  # ── linha do tempo ─────────────────────────────────────────────────────
  def serie(fonte)
    spend = daily_spend(fonte, :agora).each_with_object(Hash.new(0.0)) { |(date, value), acc| acc[FONTES.bucket_of(date, @monthly)] += value }
    counts = SERIE_KEYS.index_with { |key| bucket_counts(key, fonte) }
    FONTES.bucket_keys(@since, @until_at, @monthly).map do |bucket|
      { dia: FONTES.bucket_day(bucket), investimento: spend[bucket].round(2) }.merge(SERIE_KEYS.to_h { |key| [key.to_sym, counts[key][bucket].to_i] })
    end
  end

  def bucket_counts(key, fonte)
    @people.events(key).each_with_object(Hash.new(0)) do |(id, at), acc|
      acc[FONTES.bucket_of(at, @monthly)] += 1 if fonte.nil? || @people.fonte_of(id) == fonte
    end
  end
end
