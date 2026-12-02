# 🧭 item 454 (02/12) — a regra nova de origem (Crm::Acquisition::Rastro, item 451) no
# formato de 3 canais (google · meta · organico) que o Financeiro & CAC, a linha do
# tempo de custo, o Agente de Campanhas e a Central de Criativos usam.
# Pedido do Guilherme ("Sim, aplicar"): o Painel Aquisição dizia Google = 133
# agendamentos em nov/26 e o Financeiro & CAC, que só contava o clique gravado, 30.
# As telas precisam contar a mesma história.
#
#   clique            canal, detalhe, campanha e anúncio do Crm::AcquisitionChannel, sem mudar nada
#   sem clique, pago  mensagem pronta / número dos anúncios → campanha "(sem clique gravado)"
#                     equipe ("Google · anúncio", "Instagram / Facebook · anúncio") → "(informado pela equipe)"
#   sem clique, resto canal 'organico', sem campanha, com o detalhe de como foi reconhecido
#                     (ou "Sem origem: <motivo>")
# Só leitura, em lote: quem chama fatia de 2.000 em 2.000. UMA instância do
# Crm::AcquisitionChannel e do Rastro por objeto (o Rastro guarda o mapa das caixas).
class Crm::Acquisition::Canal
  FONTES = Crm::Acquisition::Fontes
  RASTRO = Crm::Acquisition::Rastro
  CHANNEL_OF = { 'google_ads' => 'google', 'meta_ads' => 'meta' }.freeze # o resto = 'organico'
  NO_CLICK_CAMPAIGN = '(sem clique gravado)'.freeze
  EVIDENCIAS = RASTRO::EVIDENCIAS
  FONTE_LABELS = FONTES::LIST.to_h.freeze
  PAID_DETAILS = {
    'mensagem' => 'mensagem pronta do anúncio (sem clique gravado)',
    'caixa' => 'escreveu primeiro no número dos anúncios (sem clique gravado)'
  }.freeze
  # como o orgânico foi reconhecido, no meio do rótulo: "Instagram orgânico (…)"
  ORGANIC_HOW = { 'mensagem' => 'mensagem pronta', 'equipe' => 'informado pela equipe' }.freeze
  ORGANIC_CAIXA = {
    'instagram_organico' => 'escreveu primeiro no número do perfil',
    'google_organico' => 'escreveu primeiro no número do site'
  }.freeze

  Result = Struct.new(:channel, :detail, :campaign, :ad_id, :source, :team_key, :fonte, :evidencia, :motivo, keyword_init: true)

  def initialize(account)
    @account = account
    @channels = Crm::AcquisitionChannel.new(account)
    @rastro = RASTRO.new(account)
  end

  # { contact_id => Result } — contato que não existe não entra
  def for_contacts(ids)
    old = @channels.for_contacts(ids)
    traces = @rastro.for_contacts(old.keys, old)
    old.to_h { |id, result| [id, build(result, traces[id])] }
  end

  private

  def build(old, trace)
    return Result.new(**old.to_h, fonte: trace.fonte, evidencia: 'clique') if trace.evidencia == 'clique'

    base = { fonte: trace.fonte, evidencia: trace.evidencia, motivo: trace.motivo, team_key: team_key(old, trace) }
    channel = CHANNEL_OF[trace.fonte]
    return Result.new(**base, channel: channel, **paid(base[:team_key], trace)) if channel

    Result.new(**base, channel: 'organico', detail: organic_detail(trace))
  end

  # a chave da equipe ("como chegou"): a da fonte quando a equipe foi a evidência
  def team_key(old, trace)
    return RASTRO::TEAM_FONTES.key(trace.fonte) || old&.team_key if trace.evidencia == 'equipe'

    old&.team_key
  end

  def paid(team_key, trace)
    return { detail: PAID_DETAILS[trace.evidencia], campaign: NO_CLICK_CAMPAIGN } unless trace.evidencia == 'equipe'

    { detail: "informado pela equipe: #{Crm::LeadChannel.label_for(team_key)}", campaign: Crm::AcquisitionChannel::TEAM_CAMPAIGN }
  end

  def organic_detail(trace)
    return FONTE_LABELS['parceiros'] if trace.fonte == 'parceiros'

    label = FONTE_LABELS[trace.fonte]
    return no_origin(trace.motivo) if trace.fonte == 'outros' || label.nil?

    how = trace.evidencia == 'caixa' ? ORGANIC_CAIXA[trace.fonte] : ORGANIC_HOW[trace.evidencia]
    how ? "#{label} (#{how})" : label
  end

  # "Sem origem: conversa aberta pela clínica"
  def no_origin(motivo)
    label = RASTRO.motivo_label(motivo)
    label ? "#{FONTE_LABELS['outros']}: #{label.sub(/\A./, &:downcase)}" : FONTE_LABELS['outros']
  end
end
