# 🧭 item 446 (01/12) — "Visão detalhada" de uma fonte PAGA (Meta ou Google):
# resultado por campanha, lido pelo Agente de Campanhas (Cevico::CampaignAgent::Reader
# — os mesmos números da tela de Campanhas), com a base de comparação e a linha do
# tempo de cada campanha: investimento do dia (foto diária) + contatos novos e
# agendamentos do dia de quem veio daquela campanha (1º toque, Crm::AcquisitionChannel).
# MetaDetail e GoogleDetail completam (anúncios, palavras, objetivo).
# 🧭 item 454 (02/12): a linha "(sem clique gravado)" do Reader (quem veio do canal sem
# clique) ganha a própria linha do tempo, pelo rastro de cada pessoa.
class Crm::Acquisition::PaidDetail
  FONTES = Crm::Acquisition::Fontes

  def initialize(account:, since:, until_at:, compare:, fonte:)
    @account = account
    @since = since
    @until_at = until_at
    @compare = compare
    @fonte = fonte
    @monthly = FONTES.by_month?(since, until_at)
  end

  def call
    { tem_anuncios: false, campanhas: campanhas, anuncios: [], palavras: [], aviso: nil }
  end

  private

  def channel
    raise NotImplementedError
  end

  def campanhas
    rows.map do |row|
      Crm::Acquisition::RowJson.campaign(row, prev: prev_rows[row['id']], objective: objective_of(row['id']), serie: serie(row['id']))
    end
  end

  def objective_of(_campaign_id)
    nil
  end

  def rows
    @rows ||= reader(*FONTES.dates(@since, @until_at)).call[:campaigns]
  end

  def prev_rows
    @prev_rows ||= reader(*FONTES.dates(@compare.since, @compare.until_at)).call[:campaigns].index_by { |row| row['id'] }
  end

  def reader(from, to)
    Cevico::CampaignAgent::Reader.new(account: @account, since_date: from, until_date: to, channels: [channel])
  end

  # ── linha do tempo por campanha ────────────────────────────────────────
  def serie(campaign_id)
    spend = bucketed_spend[campaign_id.to_s] || {}
    leads = people_buckets('chegaram')[campaign_id.to_s] || {}
    booked = people_buckets('agendaram')[campaign_id.to_s] || {}
    FONTES.bucket_keys(@since, @until_at, @monthly).map do |bucket|
      { dia: FONTES.bucket_day(bucket), investimento: spend[bucket].to_f.round(2), leads: leads[bucket].to_i, agendaram: booked[bucket].to_i }
    end
  end

  # { campaign_id => { balde => R$ } }
  def bucketed_spend
    @bucketed_spend ||= spend_by_campaign.transform_values do |days|
      days.each_with_object(Hash.new(0.0)) { |(date, value), acc| acc[FONTES.bucket_of(date, @monthly)] += value }
    end
  end

  # { campaign_id => { balde => pessoas } } de quem veio por esta fonte
  def people_buckets(key)
    @people_buckets ||= {}
    @people_buckets[key] ||= people.events(key).each_with_object(Hash.new { |h, k| h[k] = Hash.new(0) }) do |(id, at), acc|
      next unless people.fonte_of(id) == @fonte

      campaign_id = campaign_of(id)
      acc[campaign_id][FONTES.bucket_of(at, @monthly)] += 1 if campaign_id
    end
  end

  # 🧭 item 454 (02/12): quem veio sem clique gravado vai para a linha "(sem clique
  # gravado)" do Reader (id "<canal>-team"); antes casava pelo nome "(informado pela equipe)"
  def campaign_of(contact_id)
    evidencia = people.evidencia_of(contact_id)
    return "#{channel}-team" if evidencia.present? && evidencia != 'clique'

    campaign_id_for(people.result_of(contact_id))
  end

  def people
    @people ||= Crm::Acquisition::People.new(account: @account, since: @since, until_at: @until_at, compare: @compare)
                                        .classify!(%w[chegaram agendaram], whiches: %i[agora])
  end

  # a campanha pelo nome que veio no utm (ou pelo próprio id)
  def campaign_by_name(name)
    return nil if name.blank?

    @campaign_ids ||= rows.to_set { |row| row['id'].to_s }
    return name.to_s if @campaign_ids.include?(name.to_s)

    @ids_by_name ||= rows.to_h { |row| [simple(row['name']), row['id'].to_s] }
    @ids_by_name[simple(name)]
  end

  def simple(text)
    I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9]/, '')
  end
end
