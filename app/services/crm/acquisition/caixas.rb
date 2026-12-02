# 🧭 item 451 (02/12) — para qual FONTE conta a caixa de entrada onde o paciente
# escreveu primeiro. Medido na produção (nov/26): dos 169 "Outros" que agendaram,
# 24 escreveram no número do Google sem clique gravado e 6 no da Meta — a caixa
# diz de onde a pessoa veio quando o carimbo do clique se perdeu.
#
# Primeiro vale o mapa da conta, `account.custom_attributes['cevico_aquisicao_caixas']`
# ({ "inbox_id" => fonte | "nenhuma" }, só leitura por enquanto); sem ele, o NOME
# da caixa, na ordem de RULES (a primeira que casar vence):
#   confirmação → nenhuma (a clínica é quem chama) · simulador/teste de agente →
#   ignorar (nem entra na conta) · oftalmo → parceiros · orgânico/bio → Instagram
#   orgânico · site → Google orgânico · google → Google anúncio · insta/meta/face →
#   Meta anúncio · resto → nenhuma.
module Crm::Acquisition::Caixas
  module_function

  ATTR = 'cevico_aquisicao_caixas'.freeze
  NONE = 'nenhuma'.freeze
  IGNORE = 'ignorar'.freeze
  VALID = %w[google_ads meta_ads instagram_organico google_organico parceiros nenhuma].freeze
  RULES = [
    [/confirma/i, NONE],
    [/simulador|teste de agente/i, IGNORE],
    [/oftalmo/i, 'parceiros'],
    [/org[aâÂ]nico|bio/i, 'instagram_organico'],
    [/site/i, 'google_organico'],
    [/google/i, 'google_ads'],
    [/insta|meta|face/i, 'meta_ads']
  ].freeze

  # { inbox_id => fonte | 'nenhuma' | 'ignorar' } de todas as caixas da conta
  def map(account)
    custom = custom_map(account)
    map = account.inboxes.pluck(:id, :name).to_h { |id, name| [id, custom[id.to_s] || by_name(name)] }
    Crm::AgentSimulator.inbox_ids(account).each { |id| map[id] = IGNORE }
    map
  end

  def by_name(name)
    RULES.find { |pattern, _| name.to_s.match?(pattern) }&.last || NONE
  end

  def custom_map(account)
    raw = account.custom_attributes.to_h[ATTR]
    return {} unless raw.is_a?(Hash)

    raw.to_h { |id, fonte| [id.to_s, fonte.to_s] }.select { |_, fonte| VALID.include?(fonte) }
  end
end
