# 📋 TRIAGEM (item 439): a LINHA da tela para cada conversa devolvida.
# Só aqui o sistema lê nome, caixa e o trecho da última mensagem, e só das
# linhas que vão para a tela (no máximo 200 por pedido), em 4 consultas.
class Crm::Triage::RowBuilder
  SNIPPET_CHARS = 140
  ATTACHMENT_WORDS = {
    'image' => 'Imagem', 'audio' => 'Áudio', 'video' => 'Vídeo', 'file' => 'Arquivo', 'location' => 'Localização',
    'contact' => 'Contato', 'share' => 'Link', 'story_mention' => 'Story', 'ig_reel' => 'Reels', 'ig_post' => 'Publicação',
    'ig_story' => 'Story'
  }.freeze
  FILE_TYPES = Attachment.file_types.invert.transform_keys(&:to_i).freeze

  def initialize(items)
    @items = items
  end

  def call
    return [] if @items.empty?

    load_lookups
    @items.map { |item| row(item) }
  end

  private

  def load_lookups # rubocop:disable Metrics/AbcSize
    contact_ids = @items.filter_map { |i| i.fact.contact_id }.uniq
    inbox_ids = @items.map { |i| i.fact.inbox_id }.uniq
    message_ids = @items.filter_map { |i| i.fact.last_public_id }.uniq
    @names = Contact.where(id: contact_ids).pluck(:id, :name).to_h
    @inboxes = Inbox.where(id: inbox_ids).pluck(:id, :name, :channel_type).to_h { |id, name, type| [id, [name, type]] }
    @contents = message_ids.any? ? Message.unscope(:order).where(id: message_ids).pluck(:id, :content).to_h : {}
    @attachments = Hash.new { |h, k| h[k] = [] }
    return if message_ids.empty?

    Attachment.where(message_id: message_ids).pluck(:message_id, :file_type).each do |message_id, type|
      @attachments[message_id] << (type.is_a?(Integer) ? FILE_TYPES[type] : type).to_s
    end
  end

  def row(item) # rubocop:disable Metrics/AbcSize
    fact = item.fact
    inbox_name, channel_type = @inboxes[fact.inbox_id]
    {
      conversation_id: fact.display_id, contact_id: fact.contact_id,
      name: @names[fact.contact_id].to_s.presence || 'Paciente',
      inbox: inbox_name, inbox_id: fact.inbox_id, channel_type: channel_type,
      fila: item.fila, sub: item.sub, etapa: item.etapa, status: item.status,
      motivo: item.motivo, rotulo: item.rotulo, tipo: item.tipo, precisa_gente: item.precisa_gente == true,
      resumo: item.resumo, desde: iso(item.desde),
      temperatura: item.temperatura, temperatura_motivo: item.temperatura_motivo, temperatura_fonte: item.temperatura_fonte,
      quem_falou: item.quem_falou, ultima_msg: snippet(fact.last_public_id),
      ultima_at: iso([fact.last_in_at, fact.last_out_at].compact.max),
      teve_pessoa: fact.teve_pessoa == true, ia_ativa: item.ia_ativa == true, caso_vigia: item.caso_vigia == true,
      proximo_toque: iso(item.proximo_toque), visto_por: item.visto_por, visto_at: item.visto_at
    }
  end

  # os primeiros 140 caracteres; só anexo vira uma palavra ("Áudio", "Imagem")
  def snippet(message_id)
    return nil if message_id.nil?

    text = @contents[message_id].to_s.squish
    return text.first(SNIPPET_CHARS) if text.present?

    words = @attachments[message_id].map { |type| ATTACHMENT_WORDS[type] || 'Anexo' }.uniq
    words.presence&.join(', ')
  end

  def iso(time)
    return nil if time.blank?
    return time if time.is_a?(String)

    time.utc.iso8601
  end
end
