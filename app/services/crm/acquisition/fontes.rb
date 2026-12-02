# 🧭 item 446 (01/12) — as FONTES do Meu Painel · Aquisição, na ordem fixa da tela.
# Pedido do Guilherme: "a informação sobre a ORIGEM precisa estar em TODOS os
# indicadores". Cada pessoa vai para UMA fonte pelo primeiro toque
# (Crm::AcquisitionChannel):
#   google_ads          canal google (anúncio)
#   meta_ads            canal meta (anúncio)
#   instagram_organico  orgânico vindo das redes (página 'social') ou "Instagram · perfil" da equipe
#   google_organico     orgânico vindo da busca (página 'google_organico'/'busca') ou "Google · busca" da equipe
#   outros              todo o resto (indicação, WhatsApp direto, ligação, balcão, sem rastro…)
# TikTok entra depois como chave nova; a tela desenha a lista que vier daqui.
# 🧭 item 451 (02/12, ele: "'Outros' carrega 70–80% dos fechamentos… você não está
# mensurando nada"): no Painel Aquisição a fonte de cada pessoa passa a vir do
# Crm::Acquisition::Rastro (clique → mensagem pronta → caixa → equipe); entra a fonte
# `parceiros` (OftalmoFácil, médico parceiro, indicação) e "Outros" vira "Sem origem",
# sempre com o MOTIVO à vista. `key_for` continua sendo a régua do 1º toque (clique).
module Crm::Acquisition::Fontes
  module_function

  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']
  LIST = [
    ['google_ads', 'Google anúncio'], ['meta_ads', 'Meta anúncio'], ['instagram_organico', 'Instagram orgânico'],
    ['google_organico', 'Google orgânico'], ['parceiros', 'Parceiros e indicação'], ['outros', 'Sem origem']
  ].freeze
  KEYS = LIST.map(&:first).freeze
  PAID = %w[google_ads meta_ads].freeze
  INSTAGRAM_SOURCES = %w[social].freeze
  GOOGLE_SOURCES = %w[google_organico busca].freeze
  MESES = %w[jan fev mar abr mai jun jul ago set out nov dez].freeze
  # balde por dia até ~3 meses; depois, por mês
  MONTH_AFTER_DAYS = 92

  def list
    LIST.map { |key, label| { key: key, label: label } }
  end

  def paid?(key)
    PAID.include?(key.to_s)
  end

  # a fonte de UM resultado do Crm::AcquisitionChannel (nil = sem cadastro → outros)
  def key_for(result)
    return 'outros' if result.nil?

    case result.channel
    when 'google' then 'google_ads'
    when 'meta' then 'meta_ads'
    else organic_key(result)
    end
  end

  def organic_key(result)
    return 'instagram_organico' if INSTAGRAM_SOURCES.include?(result.source.to_s) || result.team_key == 'instagram_perfil'
    return 'google_organico' if GOOGLE_SOURCES.include?(result.source.to_s) || result.team_key == 'google_busca'

    'outros'
  end

  # { since:, until:, rotulo: "1–30 nov" }
  def periodo(since, until_at)
    { since: since.iso8601, until: until_at.iso8601, rotulo: rotulo(since, until_at) }
  end

  def rotulo(since, until_at)
    from = since.in_time_zone(TZ).to_date
    to = until_at.in_time_zone(TZ).to_date
    return dia(to) if from == to
    return "#{from.day}–#{dia(to)}" if from.month == to.month && from.year == to.year

    "#{dia(from)}–#{dia(to)}"
  end

  def dia(date)
    "#{date.day} #{MESES[date.month - 1]}"
  end

  # ── baldes da linha do tempo ──────────────────────────────────────────
  def by_month?(since, until_at)
    ((until_at - since) / 86_400).ceil > MONTH_AFTER_DAYS
  end

  def bucket_of(time, monthly)
    date = time.respond_to?(:in_time_zone) ? time.in_time_zone(TZ).to_date : time.to_date
    monthly ? date.strftime('%Y-%m') : date.iso8601
  end

  def bucket_keys(since, until_at, monthly)
    first = since.in_time_zone(TZ).to_date
    last = until_at.in_time_zone(TZ).to_date
    (first..last).map { |date| bucket_of(date, monthly) }.uniq
  end

  # o dia (ou o 1º dia do mês) que a tela mostra no eixo
  def bucket_day(key)
    key.size == 7 ? "#{key}-01" : key
  end

  def dates(since, until_at)
    [since.in_time_zone(TZ).to_date, until_at.in_time_zone(TZ).to_date]
  end

  def per(cost, count)
    count.to_f.positive? && cost.to_f.positive? ? (cost.to_f / count).round(2) : nil
  end

  def ratio(revenue, cost)
    cost.to_f.positive? ? (revenue.to_f / cost).round(2) : nil
  end

  # fração (0–1) → % com 2 casas
  def pct(share)
    share.nil? ? nil : (share.to_f * 100).round(2)
  end
end
