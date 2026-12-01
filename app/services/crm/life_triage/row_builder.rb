# 📋 TRIAGEM DA LIFE: a LINHA da tela para cada conversa devolvida. Só aqui o sistema lê nome, caixa, o trecho da
# última mensagem e (para quem a IA chamou gente) o motivo que ela deixou na tarefa. No máximo 200 linhas por pedido.
class Crm::LifeTriage::RowBuilder
  SNIPPET_CHARS = 140
  ATTACHMENT_WORDS = {
    'image' => 'Imagem', 'audio' => 'Áudio', 'video' => 'Vídeo', 'file' => 'Arquivo', 'location' => 'Localização',
    'contact' => 'Contato', 'share' => 'Link', 'story_mention' => 'Story', 'ig_reel' => 'Reels', 'ig_post' => 'Publicação',
    'ig_story' => 'Story'
  }.freeze
  FILE_TYPES = Attachment.file_types.invert.transform_keys(&:to_i).freeze

  def initialize(account, items, now: Time.current)
    @account = account
    @items = items.compact
    @now = now
  end

  def call
    return [] if @items.empty?

    load_lookups
    @items.map { |item| row(item) }
  end

  private

  def load_lookups # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    contact_ids = @items.filter_map { |i| i.fact.contact_id }.uniq
    inbox_ids = @items.map { |i| i.fact.inbox_id }.uniq
    message_ids = @items.filter_map { |i| i.fact.last_public_id }.uniq
    @names = Contact.where(id: contact_ids).pluck(:id, :name).to_h
    @inboxes = Inbox.where(id: inbox_ids).pluck(:id, :name, :channel_type).to_h { |id, name, type| [id, [name, type]] }
    @contents = message_ids.any? ? Message.unscope(:order).where(id: message_ids).pluck(:id, :content).to_h : {}
    @attachments = Hash.new { |h, k| h[k] = [] }
    Attachment.where(message_id: message_ids).pluck(:message_id, :file_type).each do |message_id, type|
      @attachments[message_id] << (type.is_a?(Integer) ? FILE_TYPES[type] : type).to_s
    end
    load_reasons
  end

  # o porquê do pedido de gente (o motivo da IA, a fala do cliente e o assunto), só de quem a IA chamou
  def load_reasons # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    called = @items.select { |i| i.motivo == 'ia_chamou' && i.fact.request_at }
    @reasons = {}
    return if called.empty?

    why = Crm::TeamResponse::RequestReasons.new(@account, called.map { |i| i.fact.id }, called.map { |i| i.fact.request_at }.min, @now)
    called.each { |i| @reasons[i.fact.id] = why.at(i.fact.id, i.fact.request_at) }
  rescue StandardError => e
    Rails.logger.warn("[LIFE triagem] motivo do pedido: #{e.message}")
    @reasons ||= {}
  end

  def row(item) # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    fact = item.fact
    inbox_name, channel_type = @inboxes[fact.inbox_id]
    reason = @reasons[fact.id] || {}
    {
      conversation_id: fact.display_id, contact_id: fact.contact_id,
      name: @names[fact.contact_id].to_s.presence || 'Cliente',
      inbox: inbox_name, inbox_id: fact.inbox_id, channel_type: channel_type,
      fila: item.fila, sub: item.sub, etapa: item.etapa, etapa_nome: item.etapa_nome, etapa_key: item.etapa_key,
      etapa_cor: item.etapa_cor, funil: item.funil,
      fundo: item.fundo == true, status: item.status,
      motivo: item.motivo, rotulo: item.rotulo, precisa_gente: item.precisa_gente == true,
      resumo: item.resumo, desde: iso(item.desde), minutos: item.minutos,
      temperatura: item.temperatura, temperatura_motivo: item.temperatura_motivo,
      quem_falou: item.quem_falou, cliente_esperando: item.quem_falou == 'cliente',
      ultima_msg: snippet(fact.last_public_id), ultima_at: iso([fact.last_in_at, fact.last_out_at].compact.max),
      teve_pessoa: fact.teve_pessoa == true, ia_ativa: item.ia_ativa == true,
      sugestao: item.working? ? fact.sugestao : nil,
      ia_disse: reason[:motivo], cliente_disse: reason[:cliente_disse], assunto: reason[:topic_label],
      pedidos: fact.requests.to_i,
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
