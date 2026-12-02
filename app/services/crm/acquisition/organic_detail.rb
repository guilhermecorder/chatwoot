# 🧭 item 446 (01/12) — "Visão detalhada" de uma fonte SEM investimento (Instagram
# orgânico, Google orgânico, Outros): no lugar das campanhas, as ORIGENS detalhadas
# de quem chegou no período (o detalhe do 1º toque: "Redes sociais", "informado pela
# equipe: Indicação de paciente"…), cada uma com a turma até a cirurgia
# (Crm::AdFunnel / Crm::AdFunnelSteps, os mesmos degraus dos Criativos). Sem R$.
# 🧭 item 451 (02/12): com o rastro, a origem detalhada diz COMO a fonte foi reconhecida
# (mensagem pronta, caixa onde escreveu primeiro) e, na "Sem origem", o MOTIVO.
class Crm::Acquisition::OrganicDetail
  FONTES = Crm::Acquisition::Fontes
  MONEY_KEYS = %i[investimento impressoes alcance cliques ctr cpc cpm cpl custo_agendamento custo_comparecimento roas].freeze

  def initialize(account:, since:, until_at:, compare:, fonte:)
    @account = account
    @since = since
    @until_at = until_at
    @fonte = fonte
    @monthly = FONTES.by_month?(since, until_at)
    @people = Crm::Acquisition::People.new(account: account, since: since, until_at: until_at, compare: compare)
    @people.classify!(%w[chegaram agendaram])
  end

  def call
    { tem_anuncios: false, campanhas: campanhas, anuncios: [], palavras: [], aviso: nil }
  end

  private

  def campanhas
    groups = cohort(:agora)
    before = cohort(:antes)
    groups.map { |detail, ids| origem_json(detail, ids, before[detail] || []) }
          .sort_by { |row| [-row[:leads], row[:nome]] }
  end

  # { detalhe => [contact_id] } de quem chegou por esta fonte
  def cohort(which)
    @cohort ||= {}
    @cohort[which] ||= @people.events('chegaram', which).map(&:first).select { |id| @people.fonte_of(id) == @fonte }
                              .group_by { |id| detail_of(id) }
  end

  def detail_of(contact_id)
    motivo = @people.motivo_of(contact_id)
    return Crm::Acquisition::Rastro.motivo_label(motivo) if motivo

    case @people.evidencia_of(contact_id)
    when 'mensagem' then 'Mensagem pronta do anúncio'
    when 'caixa' then "Escreveu primeiro na caixa #{@people.inbox_of(contact_id).last}"
    else @people.result_of(contact_id)&.detail.presence || Crm::AcquisitionChannel::NO_TRACE
    end
  end

  def steps
    @steps ||= Crm::AdFunnelSteps.new(@account, (cohort(:agora).values.flatten + cohort(:antes).values.flatten).uniq)
  end

  def origem_json(detail, ids, prev_ids)
    funnel = Crm::AdFunnel.funnel_row(ids, steps)
    prev = Crm::AdFunnel.funnel_row(prev_ids, steps)
    MONEY_KEYS.index_with { nil }.merge(
      id: detail.parameterize.presence || 'origem', nome: detail, objetivo: nil, status: nil, conversas: nil,
      leads: funnel[:leads], agendaram: funnel[:booked], compareceram: funnel[:attended], fecharam: funnel[:closed],
      operaram: funnel[:surgeries], receita: funnel[:revenue],
      anterior: { investimento: nil, leads: prev[:leads], agendaram: prev[:booked] },
      serie: serie(detail)
    )
  end

  # contatos novos e agendamentos do dia de quem veio por esta origem
  def serie(detail)
    leads = buckets('chegaram', detail)
    booked = buckets('agendaram', detail)
    FONTES.bucket_keys(@since, @until_at, @monthly).map do |bucket|
      { dia: FONTES.bucket_day(bucket), investimento: nil, leads: leads[bucket].to_i, agendaram: booked[bucket].to_i }
    end
  end

  def buckets(key, detail)
    @people.events(key).each_with_object(Hash.new(0)) do |(id, at), acc|
      next unless @people.fonte_of(id) == @fonte && detail_of(id) == detail

      acc[FONTES.bucket_of(at, @monthly)] += 1
    end
  end
end
