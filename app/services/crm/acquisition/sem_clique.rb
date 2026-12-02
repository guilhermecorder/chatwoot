# 🧭 item 454 (02/12) — quem veio de um canal PAGO (Meta ou Google) SEM clique gravado.
# Medido em nov/26: 79 chegaram com a mensagem pronta do anúncio do Google e 24
# escreveram primeiro no número do Google, sem o carimbo do clique. Eles não cabem
# em campanha nenhuma (sem clique não dá para saber qual), mas são do canal: viram a
# linha "(sem clique gravado)" do Agente de Campanhas e o cartão "Sem anúncio
# identificado" da Central de Criativos.
#
# Universo: contatos NOVOS do período (Crm::LeadsUniverse) sem clique pago gravado
# (meta_ads.source_id vazio e page_ads.source fora dos pagos), classificados pelo
# Crm::Acquisition::Canal uma vez só, em lotes de 2.000, para os dois canais.
class Crm::Acquisition::SemClique
  TZ = Crm::Acquisition::Fontes::TZ
  SLICE = 2000
  CHANNELS = %w[meta google].freeze
  PAID_SOURCES = %w[google_ads meta_ads].freeze
  KINDS = %w[mensagem caixa equipe].freeze

  def initialize(account, since_date:, until_date:)
    @account = account
    @since_date = since_date
    @until_date = until_date
  end

  # 'meta' | 'google' → [contact_id, …]
  def contact_ids(channel)
    by_channel.fetch(channel.to_s, {}).keys
  end

  # { 'mensagem' => n, 'caixa' => n, 'equipe' => n }
  def evidencias(channel)
    counts = by_channel.fetch(channel.to_s, {}).values.tally
    KINDS.index_with { |kind| counts[kind].to_i }
  end

  private

  # { 'meta' => { contact_id => evidencia }, 'google' => { … } }
  def by_channel
    @by_channel ||= begin
      out = CHANNELS.index_with { {} }
      canal = Crm::Acquisition::Canal.new(@account)
      candidates.each_slice(SLICE) { |slice| collect(canal.for_contacts(slice), out) }
      out
    end
  end

  def collect(results, out)
    results.each { |id, result| out[result.channel][id] = result.evidencia if no_click?(result) }
  end

  def no_click?(result)
    CHANNELS.include?(result.channel) && KINDS.include?(result.evidencia)
  end

  def candidates
    Crm::LeadsUniverse.scope(@account, @since_date.in_time_zone(TZ), @until_date.in_time_zone(TZ).end_of_day)
                      .where("contacts.additional_attributes -> 'meta_ads' ->> 'source_id' IS NULL")
                      .where("COALESCE(contacts.additional_attributes -> 'page_ads' ->> 'source', '') NOT IN (?)", PAID_SOURCES)
                      .pluck(:id)
  end
end
