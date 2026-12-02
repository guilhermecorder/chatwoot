# 🧭 item 446 (01/12) — "Visão geral" do Meu Painel · Aquisição: uma grade com o
# total e as fontes nas colunas e as etapas nas linhas (novos contatos →
# cirurgia realizada), com a base de comparação, o INVESTIMENTO, o custo por
# etapa, a receita e o ROAS de cada fonte, e a linha do tempo (dia; mês acima de
# ~3 meses). As etapas são as da Jornada (Crm::Acquisition::People); a receita é
# a mesma régua do Financeiro & CAC (Crm::AcquisitionPatients: valor das cirurgias
# do período, parceiros fora). Tem R$: só administrador ou quem tem inicio.aquisicao.
# 🧭 item 451 (02/12, ele: "os números do funil não fecham… no lugar de subiu/caiu,
# a CONVERSÃO de uma etapa para a outra"): as etapas vêm em 3 grupos que fecham
# (contato · agenda das avaliações do período · turma da cirurgia), a atividade do
# período fica à parte, cada coluna traz as taxas de conversão, COMO a fonte foi
# reconhecida (evidências do Crm::Acquisition::Rastro) e, na "Sem origem", os MOTIVOS.
class Crm::Acquisition::Board
  FONTES = Crm::Acquisition::Fontes
  ETAPAS = [
    ['chegaram', 'Novos contatos', 'contato'], ['orcamento', 'Orçamento enviado', 'contato'], %w[agendaram Agendamento contato],
    ['avaliacoes_av', 'Avaliações na agenda', 'agenda'], %w[confirmaram_av Confirmaram agenda],
    ['compareceram_av', 'Consultas realizadas', 'agenda'],
    ['indicacao_tm', 'Indicação de cirurgia', 'cirurgia'], %w[fecharam_tm Fechamento cirurgia], ['operaram_tm', 'Cirurgia da turma', 'cirurgia']
  ].freeze
  ETAPA_KEYS = ETAPAS.map(&:first).freeze
  ATIVIDADE = [['operaram', 'Cirurgias no período'], ['cirurgias_marcadas', 'Cirurgias marcadas']].freeze
  ATIVIDADE_KEYS = ATIVIDADE.map(&:first).freeze
  ALL_KEYS = (ETAPA_KEYS + ATIVIDADE_KEYS).freeze
  COST_KEYS = (ETAPA_KEYS + ['operaram']).freeze
  SERIE_KEYS = %w[chegaram orcamento agendaram avaliacoes_av compareceram_av operaram].freeze
  # taxa → [parte, todo] (razão simples do período; % com 1 casa, nil se o todo é 0)
  TAXAS = {
    orcamento_por_contato: %w[orcamento chegaram], agendamento_por_orcamento: %w[agendaram orcamento],
    agendamento_por_contato: %w[agendaram chegaram], confirmacao: %w[confirmaram_av avaliacoes_av],
    comparecimento_agendados: %w[compareceram_av avaliacoes_av], indicacao_por_consulta: %w[indicacao_tm compareceram_av],
    fechamento_por_indicacao: %w[fecharam_tm indicacao_tm], fechamento_por_consulta: %w[fecharam_tm compareceram_av],
    cirurgia_por_fechamento: %w[operaram_tm fecharam_tm]
  }.freeze

  def initialize(account:, since:, until_at:, compare:)
    @account = account
    @since = since
    @until_at = until_at
    @compare = compare
    @people = Crm::Acquisition::People.new(account: account, since: since, until_at: until_at, compare: compare)
    @monthly = FONTES.by_month?(since, until_at)
  end

  def call
    @people.classify!(ALL_KEYS, extra_ids: revenue_contact_ids)
    {
      periodo: FONTES.periodo(@since, @until_at),
      comparacao: @compare.to_h,
      balde: @monthly ? 'mes' : 'dia',
      fontes: FONTES.list,
      etapas: ETAPAS.map { |key, label, grupo| { key: key, label: label, grupo: grupo } },
      atividade: ATIVIDADE.map { |key, label| { key: key, label: label } },
      colunas: { 'total' => coluna(nil) }.merge(FONTES::KEYS.index_with { |fonte| coluna(fonte) })
    }
  end

  private

  def coluna(fonte)
    invest = spend_total(fonte, :agora)
    etapas = numbers(ETAPA_KEYS, fonte)
    receita = revenue(fonte)
    money = fonte.nil? || FONTES.paid?(fonte)
    { etapas: etapas, atividade: numbers(ATIVIDADE_KEYS, fonte), taxas: taxas(etapas),
      evidencias: ALL_KEYS.index_with { |key| evidencias(key, fonte) },
      motivos: fonte == 'outros' ? ALL_KEYS.index_with { |key| motivos(key) } : nil,
      investimento: invest, investimento_anterior: spend_total(fonte, :antes), receita: receita,
      roas: money ? FONTES.ratio(receita, invest) : nil,
      custo_por: money ? COST_KEYS.index_with { |key| FONTES.per(invest, count(key, :agora, fonte)) } : nil,
      serie: serie(fonte) }
  end

  def numbers(keys, fonte)
    keys.index_with { |key| { valor: count(key, :agora, fonte), anterior: count(key, :antes, fonte) } }
  end

  def taxas(etapas)
    TAXAS.transform_values do |(part, whole)|
      total = etapas[whole][:valor]
      total.zero? ? nil : (etapas[part][:valor].to_f * 100 / total).round(1)
    end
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

  # ── 🧭 item 451: como a fonte foi reconhecida e por que ficou sem origem ──
  def evidencias(key, fonte)
    found = @people.events(key).filter_map { |id, _| @people.evidencia_of(id) if fonte.nil? || @people.fonte_of(id) == fonte }.tally
    Crm::Acquisition::Rastro::EVIDENCIAS.index_with { |ev| found[ev].to_i }
  end

  # [{ key:, label:, valor: }] da fatia "Sem origem", maior primeiro, sem os zerados
  def motivos(key)
    found = @people.events(key).filter_map { |id, _| @people.motivo_of(id) if @people.fonte_of(id) == 'outros' }.tally
    Crm::Acquisition::Rastro::MOTIVOS.filter_map { |mk, label| { key: mk, label: label, valor: found[mk] } if found[mk].to_i.positive? }
                                     .sort_by { |row| -row[:valor] }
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
