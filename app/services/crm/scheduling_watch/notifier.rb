# 🔔 VIGIA DO AGENDAMENTO (item 433): AVISO POR WHATSAPP PARA A RESPONSÁVEL.
# Pedido do Guilherme (30/11): "o agente mandar uma mensagem modelo para a
# pessoa responsável… 'tem uma tarefa no Meu Painel com pessoas que está
# faltando agendar'… às 11 da manhã deu tempo de pegar de manhã, às 2 da tarde
# dá tempo de varrer e concluir as coisas do dia".
#
# Roda junto da rodada de 15 min. Em dia útil, a partir de cada horário
# configurado (padrão 11:00 e 14:00, São Paulo) e por até 1 hora depois dele,
# manda UMA mensagem modelo para a responsável de cada fase que tenha pelo
# menos 1 caso em aberto. Variáveis do modelo, preenchidas pelo sistema:
#   {{1}} nome dela · {{2}} quantidade em aberto · {{3}} resumo curto
#   (ex.: "3 com horário recusado, 2 sem resposta").
#
# Fases = as mesmas dos painéis (agenda_config.panel_owners): agendamento,
# conducao, cirurgia. Nesta versão o vigia só gera casos da fase 'agendamento'.
#
# Travas: vigia ligado E aviso ligado E fase ligada; nunca mais de um aviso
# por horário por pessoa (marca gravada ANTES de enviar, sob a trava do
# crm_settings); sem caixa, sem modelo ou sem telefone = não envia e registra
# o motivo. O número da responsável NUNCA pode ser o de um paciente: se o
# telefone bate com um cadastro que tem consulta, card ou cirurgia, não envia.
# O contato dela fica marcado como celular da equipe (a mesma marca do "Testar
# no meu número" da jornada): não ganha card no funil e nenhuma IA responde.
#
# 📡 COM O RADAR DO AGENDAMENTO LIGADO (item 434): o aviso sai logo DEPOIS da
# passada daquele horário (quem chama é o Crm::SchedulingRadarJob, com
# after_pass: true) e conta só o que sobrou para GENTE: caso do tipo equipe,
# tarefa aberta ou paciente fora das 24 h sem mensagem modelo. Se a passada não
# terminar em 40 min, o aviso sai mesmo assim pela rodada de 15 min.
class Crm::SchedulingWatch::Notifier
  W = Crm::SchedulingWatch
  GRACE = 60.minutes # a rodada atrasou? o aviso das 11h ainda sai até 12h
  RADAR_WAIT = 40.minutes # quanto o aviso espera a passada do radar do mesmo horário
  LOG_CAP = 40
  LOG_KEY = 'notify_log'.freeze
  SOURCE_NAME = 'Aviso do vigia do agendamento'.freeze
  TEAM_KEY = Crm::Journey::TestContact::KEY

  def initialize(settings, now: Time.current)
    @settings = settings
    @account = settings.account
    @now = now.in_time_zone(W::TZ)
    @cfg = W.config(settings.ai_config)
    @notify = @cfg['notify']
    @radar = Crm::SchedulingRadar.config(settings.ai_config)
  end

  # devolve a lista do que aconteceu nesta rodada: [{ fase, status, reason }]
  def call(after_pass: false) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return [] unless (@cfg['enabled'] || @radar['enabled']) && @notify['enabled']

    slot = current_slot
    return [] if slot.nil?
    return [] if !after_pass && waiting_radar?(slot)

    @notify['phases'].filter_map { |fase, person| deliver(fase, person, slot) if person['enabled'] }
  end

  # "2026-11-30 11:00" quando AGORA está dentro de um horário de aviso (dia útil)
  def current_slot
    return nil if @now.on_weekend?

    hit = @notify['times'].reverse.find do |time|
      hh, mm = time.split(':').map(&:to_i)
      at = @now.change(hour: hh, min: mm)
      @now >= at && @now < at + GRACE
    end
    hit && "#{@now.to_date} #{hit}"
  end

  private

  # o radar tem passada marcada para ESTE horário, ela ainda não terminou e
  # ainda está no prazo? então o aviso espera por ela
  def waiting_radar?(slot)
    return false unless @radar['enabled'] && @radar['times'].include?(slot.last(5)) && Crm::SchedulingRadar.radar_day?(@radar, @now)
    return false if @now >= Crm::SchedulingRadar.slot_time(@now, slot.last(5)) + RADAR_WAIT

    entry = Crm::SchedulingRadar.pass_entry(Crm::SchedulingRadar.state(@settings.ai_config), slot)
    entry.blank? || entry['status'] == 'rodando'
  end

  def deliver(fase, person, slot) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/MethodLength
    cases = W.open_cases(@account, fase: fase, team_only: @radar['enabled'])
    return nil if cases.empty? || sent?(slot, fase)

    reason = missing_setup(person)
    return skip!(slot, fase, reason) if reason

    contact, why = recipient(fase, person)
    return skip!(slot, fase, why) if contact.nil?
    return nil unless claim!(slot, fase, cases.size)

    message = send_template(contact, fase, person, cases)
    if message.nil?
      release!(slot, fase)
      return skip!(slot, fase, 'o envio não saiu (contato ou caixa)')
    end
    record!(slot, fase) { |entry| entry.merge('message_id' => message.id) }
    W.log_event!(@settings, message.conversation, 'vigia_aviso', "aviso das #{slot.last(5)} para #{person_name(fase, person)}: " \
                                                                 "#{cases.size} em aberto (#{W.summary(cases)})")
    { fase: fase, status: 'enviado', count: cases.size }
  rescue StandardError => e
    Rails.logger.error "[#{W::NAME}] aviso #{fase}: #{e.message}"
    Crm::CronHealth.failed!('vigia_agendamento', e, account: @account, item: "aviso #{fase}")
    nil
  end

  def missing_setup(person)
    return 'sem caixa de WhatsApp escolhida para o aviso' if inbox.nil?
    return 'a caixa escolhida para o aviso não é de WhatsApp' unless inbox.whatsapp?
    return 'sem mensagem modelo escolhida para o aviso' if @notify['template_params'].blank?
    return 'sem telefone da responsável' if person['phone'].blank?

    nil
  end

  def inbox
    return @inbox if defined?(@inbox)

    @inbox = @notify['inbox_id'] ? @account.inboxes.find_by(id: @notify['inbox_id']) : nil
  end

  def send_template(contact, fase, person, cases)
    values = { '1' => person_name(fase, person), '2' => cases.size.to_s, '3' => W.summary(cases) }
    preview = @notify['message_preview'].presence
    used = preview ? preview.scan(/\{\{\s*(\d+)\s*\}\}/).flatten.uniq : values.keys
    params = @notify['template_params'].merge('processed_params' => { 'body' => values.slice(*used) })
    source = Crm::TemplateSource.new(@account, inbox, nil, params, preview, SOURCE_NAME)
    sender = Crm::SendTemplateService.new(source: source, contact: contact)
    sender.perform ? sender.message : nil
  end

  # nome para o {{1}}: o da linha da fase; senão o da dona do painel da fase
  def person_name(fase, person)
    person['name'].presence || panel_owner(fase)&.name.to_s.split.first.presence || 'equipe'
  end

  def panel_owner(fase)
    id = (@settings.agenda_config || {}).dig('panel_owners', fase).to_i
    id.positive? ? @account.users.find_by(id: id) : nil
  end

  # [contato, nil] ou [nil, motivo]. Número com rastro de paciente NUNCA recebe.
  def recipient(fase, person)
    digits = person['phone'].delete('^0-9')
    existing = Task.match_contact(@account, digits)
    return [existing, nil] if existing && Crm::Journey::TestContact.test_contact?(existing)
    return [nil, 'o telefone da responsável bate com o cadastro de um paciente (confira o número)'] if existing && patient?(existing)

    [team_contact!(existing, fase, person, digits), nil]
  end

  # marca (ou cria) o contato como celular da equipe e põe o "não perturbe":
  # campanhas, régua e robôs nunca mandam nada para ele
  def team_contact!(existing, fase, person, digits)
    mark = panel_owner(fase)&.id || 'equipe'
    if existing
      Cevico::AttributeMerge.merge!(existing) { |attrs| attrs.merge(TEAM_KEY => mark) }
    else
      existing = @account.contacts.create!(name: "Equipe · #{person_name(fase, person)}", phone_number: "+#{digits}",
                                           additional_attributes: { TEAM_KEY => mark })
    end
    Crm::OptOut.apply!(existing)
    existing
  end

  def patient?(contact)
    @account.tasks.exists?(contact_id: contact.id) || Crm::Contact.exists?(contact_id: contact.id) ||
      Crm::OftalmofacilSurgery.exists?(account: @account, contact_id: contact.id)
  end

  # ── a marca "já avisei" (ai_config.scheduling_watch_state.notify_log) ────
  def log_key(slot, fase) = "#{slot}|#{fase}"

  def sent?(slot, fase)
    W.state(@settings.ai_config).dig(LOG_KEY, log_key(slot, fase), 'status') == 'enviado'
  end

  # marca ANTES de enviar, sob trava: duas rodadas juntas, só uma envia
  def claim!(slot, fase, count)
    won = false
    record!(slot, fase) do |entry|
      won = entry['status'] != 'enviado'
      won ? { 'status' => 'enviado', 'at' => @now.utc.iso8601, 'count' => count } : entry
    end
    won
  end

  def release!(slot, fase)
    record!(slot, fase) { |_entry| nil }
  end

  # não enviou: registra o motivo (uma linha por horário e por motivo)
  def skip!(slot, fase, reason)
    first = false
    record!(slot, fase) do |entry|
      first = entry['reason'] != reason
      { 'status' => 'pulou', 'at' => @now.utc.iso8601, 'reason' => reason }
    end
    W.log_event!(@settings, nil, 'vigia_aviso_pulou', "aviso das #{slot.last(5)} (#{fase}) não saiu: #{reason}") if first
    { fase: fase, status: 'pulou', reason: reason }
  end

  def record!(slot, fase)
    key = log_key(slot, fase)
    Cevico::SettingMerge.merge_key!(@settings, :ai_config, W::STATE_KEY) do |state|
      log = state[LOG_KEY].is_a?(Hash) ? state[LOG_KEY] : {}
      entry = yield(log[key] || {})
      entry.nil? ? log.delete(key) : log[key] = entry
      state[LOG_KEY] = log.sort.last(LOG_CAP).to_h
      state
    end
  end
end
