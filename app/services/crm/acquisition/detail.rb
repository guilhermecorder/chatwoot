# 🧭 item 446 (01/12) — "Visão detalhada" do Meu Painel · Aquisição, uma fonte por vez
# (?fonte=). Pedido do Guilherme: "ambientes completos de análise, explorar tudo que
# a API da Meta dá" — campanha (objetivo, investimento, leads, CPL, CTR, agendamentos,
# custo por agendamento, comparecimento, cirurgia, ROAS) e anúncio (CTR, gancho,
# retenção do vídeo). Orgânicos: as origens detalhadas, sem R$.
class Crm::Acquisition::Detail
  FONTES = Crm::Acquisition::Fontes

  def initialize(account:, since:, until_at:, compare:, fonte:)
    @args = { account: account, since: since, until_at: until_at, compare: compare, fonte: fonte }
  end

  def call
    { fonte: @args[:fonte], periodo: FONTES.periodo(@args[:since], @args[:until_at]), comparacao: @args[:compare].to_h }
      .merge(service.new(**@args).call)
  end

  private

  def service
    case @args[:fonte]
    when 'meta_ads' then Crm::Acquisition::MetaDetail
    when 'google_ads' then Crm::Acquisition::GoogleDetail
    else Crm::Acquisition::OrganicDetail
    end
  end
end
