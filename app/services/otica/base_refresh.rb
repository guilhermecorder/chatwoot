# 👓 A BASE ENVELHECE SOZINHA (30/11/2026). O funil "Pós-venda e
# relacionamento" é a vida do cliente depois da compra; as colunas da base
# são faixas de TEMPO desde a última compra (Otica::BaseSegments). Sem esta
# rotina, quem entrou em "6 meses" ficaria lá para sempre. Todo dia:
#   - olha só os cards que estão numa coluna da base (quem está em conversa,
#     comprou de novo, em produção, sem resposta… não é mexido);
#   - calcula a faixa de hoje pela "ultima_compra" do contato;
#   - leva o card para a coluna certa, troca a etiqueta base_sN e mantém
#     stage_moved_at = data da última compra (é por ela que o lote ordena).
# Não manda mensagem nem dispara automação: só organiza.
class Otica::BaseRefresh
  def self.run_all!(today: Date.current)
    Account.find_each.sum { |account| Crm::AgendaSlots.otica?(account) ? new(account, today: today).run! : 0 }
  end

  def initialize(account, today: Date.current)
    @account = account
    @today = today
  end

  def run! # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    pipeline = Crm::Pipeline.where(account_id: @account.id).order(:position).to_a.find { |p| p.name.to_s.match?(/p[óo]s-venda/i) }
    return 0 if pipeline.nil?

    stages = pipeline.stages.to_a
    base_ids = stages.select { |s| s.name.to_s.match?(Otica::BaseSegments::BASE_STAGE) }.map(&:id)
    moved = 0
    Crm::Contact.where(pipeline_id: pipeline.id, stage_id: base_ids).includes(:contact).find_each do |card|
      attrs = card.contact&.custom_attributes || {}
      last = Otica::BaseImport.parse_date(attrs['ultima_compra'])
      next if last.nil?

      segment = Otica::BaseSegments.segment_key(last, @today, lens: attrs['tipo_lente'])
      target = stages.find { |s| s.name.to_s.match?(/#{Regexp.escape(Otica::BaseSegments::STAGES[segment])}/i) }
      next if target.nil? || target.id == card.stage_id

      card.update!(stage_id: target.id)
      card.update_column(:stage_moved_at, last.in_time_zone) # rubocop:disable Rails/SkipsModelValidations
      relabel!(card.contact, segment)
      moved += 1
    end
    moved
  end

  private

  def relabel!(contact, segment)
    seasonal = %w[base_s4]
    current = contact.label_list.to_a
    final = (current - (Otica::BaseImport::BASE_LABELS.keys - seasonal)) + ["base_#{segment}"]
    contact.update_labels(final.uniq) if final.sort != current.sort
    return if contact.custom_attributes['segmento_base'] == segment

    contact.update!(custom_attributes: contact.custom_attributes.merge('segmento_base' => segment))
  end
end
