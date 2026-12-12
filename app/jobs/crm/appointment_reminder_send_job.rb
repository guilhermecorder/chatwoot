# 📅 LEMBRETES PELO DIA DA CONSULTA (item 156, pacote COMPARECIMENTO):
#   D-2 = dois dias antes, a CONFIRMAÇÃO COMPLETA da consulta (item 250, 26/09:
#         substitui os fluxos "CONFIRMACAO CONSULTA PAULISTA/TATUAPÉ" do N8N,
#         que liam o Google Agenda — agora a fonte é a NOSSA Agenda)
#   D-1 = véspera, pedindo confirmação por resposta ("responde SIM")
#   D-0 = no dia (ex.: 07h), lembrando que a consulta é hoje
#
# Cron a cada 15 min; cada régua só age na HORA configurada da conta
# (Automações → Robôs → "Lembretes do dia da consulta") e cada consulta
# recebe NO MÁXIMO 1 envio por régua — a marca fica no contato
# (additional_attributes.cevico_appt_reminders[task_id]), então repetir a
# rodada dentro da mesma hora não duplica nada.
#
# O envio é MENSAGEM MODELO (Crm::SendTemplateService, o mesmo das
# Campanhas) — chega mesmo com a janela de 24h fechada. Nos valores das
# variáveis, {{hora}} vira o horário da consulta, {{unidade}} vira a casa
# (Av. Paulista/Tatuapé), {{data}} a data dd/mm/aaaa, {{nome}} o PRIMEIRO nome
# do paciente (item 323), {{nome_completo}} o nome inteiro da Agenda e
# {{valor}} o valor da avaliação; {{contact.name}} segue com o Liquid do serviço.
#
# A régua D-2 tem MODELO POR UNIDADE (a mensagem da Paulista tem endereço e
# estacionamento; a do Tatuapé, outro endereço), pode rodar em SOMBRA (só
# lista quem receberia, para comparar com o N8N antes de desligar o N8N) e,
# na sexta, adianta a de segunda (D-3) — como o N8N fazia.
#
# A CONFIRMAÇÃO da D-2/D-1 é lida pelo CrmListener (resposta "sim/confirmo"
# de quem tem lembrete enviado) — vira marca confirmed + nota na conversa.
# Quem já confirmou não recebe a D-2 nem a D-1 de novo.
#
# PACIENTES DO OFTALMOFÁCIL (26/09, pedido do Guilherme): a cerca dos parceiros
# (item 231) continua valendo — mas cada lembrete pode LIBERAR o envio para
# eles por UMA caixa escolhida (rcfg['partner'] = { enabled, inbox_id,
# template_params, message_preview }), com modelo próprio. Só mensagem modelo
# + leitura do "sim/não" por palavra; nenhuma IA fala com eles (a conversa
# segue travada pela cerca no CrmListener). Sem o bloco ligado, nada muda:
# paciente de parceiro é pulado como antes.
class Crm::AppointmentReminderSendJob < ApplicationJob # rubocop:disable Metrics/ClassLength
  include Crm::AppointmentReminderFollowup

  queue_as :scheduled_jobs

  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']
  # item 253 (26/09): QUANTOS lembretes quiser, de 0 a 7 dias antes — cada um
  # é uma chave dN em agenda_config.appointment_reminders (d2 = 2 dias antes,
  # d1 = véspera, d0 = no dia…). As chaves antigas d2/d1/d0 continuam valendo.
  REGUAS = (0..7).map { |n| "d#{n}" }.freeze
  MAX_MARK_ENTRIES = 60 # marcas antigas são podadas (consultas já passaram)
  DEFAULT_VALUE = '150,00'.freeze
  STATE_KEY = 'appointment_reminders_state'.freeze
  # interruptor geral do agente "Confirmação de consulta" (Agentes de IA)
  MASTER_KEY = 'appointment_confirmation'.freeze
  LIST_CAP = 80

  # fonte leve compartilhada (item 168 — antes cada job tinha a sua cópia)
  TemplateSource = Crm::TemplateSource

  # now: só os testes passam (congelar o relógio sem gem de viagem no tempo)
  def perform(now = nil) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    now_sp = now ? now.in_time_zone(TZ) : TZ.now
    CrmSetting.find_each do |settings|
      next if settings.agenda_config&.dig(MASTER_KEY, 'enabled') == false

      cfg = settings.agenda_config&.dig('appointment_reminders') || {}
      # 🚫 #45/RESIL-7: antes de qualquer envio, confere se a Meta recusou algum lembrete já enviado
      reconcile_refused(settings.account, REGUAS & cfg.keys, now_sp)
      # da régua mais distante (d7) para o dia (d0): na sexta com ponte, a
      # confirmação completa sai antes da véspera (varredura 03/10)
      (REGUAS & cfg.keys).sort_by { |r| -self.class.days_of(r) }.each do |regua|
        run_regua(settings.account, regua, cfg[regua] || {}, now_sp)
      rescue StandardError => e
        Rails.logger.error "[CEVICO lembretes] conta #{settings.account_id} #{regua}: #{e.message}"
        Crm::CronHealth.failed!('lembretes', e, account: settings.account) # 🚨 #217: avisa se repetir
      end
      # 🔁 item 288: reforço para quem não respondeu ao lembrete (desligado por padrão)
      run_followups(settings.account, cfg, now_sp)
    end
    Crm::CronHealth.ran!('lembretes') # 🚨 #217: sinal de vida da rodada (o vigia confere)
  end

  def self.days_of(regua)
    regua.to_s.delete_prefix('d').to_i
  end

  # marca "a Meta recusou" desta régua na consulta (#45/RESIL-7)
  def self.refused_key(regua)
    "#{regua}_refused"
  end

  # id da mensagem do lembrete desta régua, guardado NA MARCA da consulta: a
  # conferência da recusa lê daqui (a lista da tela é cortada em 80 e trocada
  # quando o dia vira — revisão da Rodada 3)
  def self.message_key(regua)
    "#{regua}_message_id"
  end

  # a partir de tantas recusas na mesma rodada, UMA tarefa resumo (modelo
  # pausado na Meta derruba dezenas de uma vez) em vez de uma por paciente
  SUMMARY_AT = 5

  def self.default_hour(regua)
    days_of(regua).zero? ? 7 : 10
  end

  # dias-alvo da régua: dN = hoje + N. Com weekend_bridge (lembretes de 1 ou 2
  # dias antes), na SEXTA também vai o da segunda — o envio normal cairia no
  # fim de semana (como o N8N fazia); sábado/domingo o robô segue rodando e a
  # marca por consulta impede a repetição
  def self.target_dates(regua, rcfg, now_sp)
    today = now_sp.to_date
    days = days_of(regua)
    dates = [today + days]
    dates << (today + 3) if rcfg['weekend_bridge'] == true && today.friday? && days.between?(1, 2)
    dates
  end

  # 🖐️ ENVIO MANUAL pelo card (item 320, 03/10; "a possibilidade de um envio
  # manual, como esses casos, seria ótimo eu fazer um reenvio"):
  #   sem task_id = o lembrete INTEIRO agora, fora da hora — mesmas regras, só
  #                 para quem ainda não recebeu (a marca por consulta impede repetir);
  #   com task_id = ESTE paciente: sai mesmo com a coluna/tipo fora do filtro e
  #                 mesmo que já tenha recebido (reenvio). Telefone e a cerca dos
  #                 parceiros continuam valendo. Só com o lembrete AO VIVO.
  # Devolve { ok:, sent:, skipped:, why: } ou { ok: false, error: }.
  def run_manual(account, regua, task_id: nil, now: nil) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    now_sp = (now || Time.current).in_time_zone(TZ)
    agenda = CrmSetting.find_by(account: account)&.agenda_config || {}
    rcfg = agenda.dig('appointment_reminders', regua)
    return { ok: false, error: 'Lembrete não encontrado — salve o card antes.' } unless REGUAS.include?(regua) && rcfg.is_a?(Hash)
    return { ok: false, error: 'A Confirmação de consulta está desligada.' } if agenda.dig(MASTER_KEY, 'enabled') == false
    return { ok: false, error: 'Ligue este lembrete antes de enviar.' } unless rcfg['enabled'] == true
    return { ok: false, error: 'Em sombra o lembrete não envia — mude para Ao vivo.' } if task_id && rcfg['mode'] == 'shadow'

    run = run_regua(account, regua, rcfg, now_sp, manual: true, task_id: task_id)
    return { ok: false, error: 'Falta a caixa do WhatsApp ou o modelo deste lembrete.' } if run.nil?
    return { ok: false, error: 'Consulta não encontrada (cancelada ou já passou).' } if task_id && run.values.all?(&:empty?)

    { ok: true, sent: run['sent'].size, skipped: run['skipped'].size, why: run['skipped'].first&.dig('why') }
  end

  private

  # manual: true = pedido pelo card (não olha a hora); task_id = só este paciente (força)
  def run_regua(account, regua, rcfg, now_sp, manual: false, task_id: nil) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/ParameterLists
    return unless rcfg['enabled'] == true

    hour = (rcfg['hour'] || self.class.default_hour(regua)).to_i
    # a hora configurada e a seguinte: rodada perdida (deploy, fila parada) não
    # vira dia perdido — a marca por consulta impede repetição (varredura 03/10)
    return unless manual || now_sp.hour.between?(hour, hour + 1)

    # sombra = só lista quem receberia; regra antiga sem 'mode' segue ao vivo
    shadow = rcfg['mode'] == 'shadow'
    inbox = account.inboxes.find_by(id: rcfg['inbox_id'])
    return if inbox.nil? && !shadow
    return unless shadow || Crm::ReminderModels.any?(rcfg)
    return run_one(account, inbox, rcfg, regua, task_id, now_sp) if task_id

    run = { 'sent' => [], 'skipped' => [] }
    self.class.target_dates(regua, rcfg, now_sp).each do |date|
      day_start = TZ.local(date.year, date.month, date.day)
      scope = account.tasks.where(task_type: 'consulta', canceled_at: nil, archived_at: nil)
                     .where(due_at: day_start..day_start.end_of_day)
                     .where(attendance: [nil, ''])
      # item 308 (01/10): consulta SEM paciente vinculado não some mais em silêncio —
      # entra na lista de "puladas" com o motivo, para a equipe completar o cadastro
      # quem já confirmou — ou disse que NÃO vai (a equipe foi avisada) — não recebe as réguas seguintes
      scope = scope.where(confirmed_at: nil, declined_at: nil) if self.class.days_of(regua).positive?
      scope.includes(:contact).find_each { |task| send_for(account, inbox, rcfg, regua, task, run, shadow: shadow) }
    end
    record_run(account, regua, run, now_sp, shadow: shadow)
    run
  end

  # item 320: envio manual para UM paciente (consulta de hoje em diante, não cancelada)
  def run_one(account, inbox, rcfg, regua, task_id, now_sp) # rubocop:disable Metrics/ParameterLists
    run = { 'sent' => [], 'skipped' => [] }
    task = account.tasks.where(task_type: 'consulta', canceled_at: nil, archived_at: nil)
                  .where(due_at: now_sp.beginning_of_day..).find_by(id: task_id)
    return run if task.nil?

    send_for(account, inbox, rcfg, regua, task, run, force: true)
    record_manual(account, regua, run, task.id, now_sp)
    run
  end

  # force (envio manual de um paciente): passa pelo filtro de coluna/tipo e pela marca de "já recebeu"
  def send_for(account, inbox, rcfg, regua, task, run, shadow: false, force: false) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/ParameterLists, Metrics/PerceivedComplexity
    # item 319: agendamento com telefone e sem cadastro → acha ou cria o paciente
    # (em sombra só procura; nada é criado)
    contact = task.contact || Crm::AppointmentOrigin.ensure_contact(account: account, task: task, create: !shadow)
    # 👪 item 431: paciente sem telefone próprio (criança, idoso) → o aviso vai para quem
    # agendou (antes a consulta era pulada com "sem telefone" e ninguém era avisado)
    contact = booker_contact(account, task) || contact if contact && contact.phone_number.blank?
    blocked = skip_reason(rcfg, regua, task, contact, force: force)
    return skip(run, task, blocked) if blocked

    marks = (contact.additional_attributes || {}).dig('cevico_appt_reminders', task.id.to_s) || {}
    return if reminder_spent?(marks, regua, task) && !force

    # 🚫 #45/RESIL-7: a Meta recusou o lembrete desta consulta → fica nas "puladas"
    # com o erro; não reenvia sozinho (a equipe corrige a causa e reenvia pelo card)
    refused = refused_reason(marks, regua, task)
    return skip(run, task, refused) if refused && !force

    # paciente de parceiro (já liberado no skip_reason) sai pela caixa e modelo do bloco Oftalmofácil
    partner = partner_patient?(task, contact)
    if partner
      inbox = account.inboxes.find_by(id: rcfg.dig('partner', 'inbox_id'))
      return skip(run, task, 'Oftalmofácil: caixa não encontrada') if inbox.nil? && !shadow
    end
    template = partner ? Crm::ReminderModels.partner_pick(rcfg['partner'], task) : Crm::ReminderModels.pick(rcfg, task)

    # item 310/314: o lembrete sai pela caixa em que o paciente JÁ conversa,
    # com o modelo escolhido PARA AQUELA CAIXA no card — por isso a falta de
    # modelo só é decidida DEPOIS do roteamento (varredura 03/10)
    inbox, template = inbox_and_template_for(account, rcfg, contact, task, inbox => template) unless partner
    return skip(run, task, partner ? 'Oftalmofácil: sem modelo' : "sem modelo para #{unit_label(task)}") if template.nil? && !shadow

    # 📍 item 392 (11/11): modelo com o nome de OUTRA unidade nunca sai (o paciente do Tatuapé recebia
    # o endereço da Paulista pelo bloco Oftalmofácil). Fica nas puladas, dizendo o que fazer.
    foreign = foreign_unit_reason(template, task, partner: partner)
    return skip(run, task, foreign) if foreign

    # 💳 19/10: "R$sem custo à vista" nunca mais — valor em texto só sai por um modelo feito para o tipo
    free = free_value_reason(template, task, rcfg, partner: partner)
    return skip(run, task, free) if free

    # 💳 item 463 (11/12): o modelo da caixa traz um R$ diferente do valor da consulta
    # (caixa INSTAGRAM com "R$ 150" FIXO no texto) → não sai; a equipe confirma à mão
    fixed = fixed_value_reason(inbox, template, task, rcfg)
    if fixed
      warn_fixed_value!(account, contact, task, regua, fixed) unless shadow
      return skip(run, task, fixed)
    end

    if shadow
      run['sent'] << entry_for(task, contact, template: template&.dig('template_params', 'name'), partner: partner, inbox: inbox,
                                              general: template&.dig('general'), model: template&.dig('model'),
                                              price: appointment_price(task, rcfg))
      return
    end

    # marca ANTES de enviar, dentro da trava (como o reforço): duas rodadas em
    # paralelo, ou a marca falhando depois do envio, não mandam duas vezes
    return unless claim_reminder!(contact, task, regua, inbox: inbox, force: force)

    source = TemplateSource.new(account, inbox, nil,
                                personalized_params(template['template_params'], task, rcfg, template['message_preview']),
                                template['message_preview'].presence,
                                "Lembrete de consulta (#{regua.upcase})")
    sender = Crm::SendTemplateService.new(source: source, contact: contact)
    conversation = sender.perform
    if conversation.nil?
      release_reminder!(contact, task, regua)
      return skip(run, task, 'envio não saiu (contato/caixa)')
    end

    # item 300: paciente do Oftalmofácil ganha o card no funil DELE (nunca no da CEVICO)
    Crm::PartnerFunnel.place!(account, contact, :booked) if partner
    # message_id: a rodada seguinte confere se a Meta recusou (#45/RESIL-7) — na marca e na lista
    remember_reminder_message!(contact, task, self.class.message_key(regua), sender.message&.id)
    run['sent'] << entry_for(task, contact, template: template.dig('template_params', 'name'), partner: partner, inbox: inbox,
                                            general: template['general'], model: template['model'], message_id: sender.message&.id,
                                            price: appointment_price(task, rcfg))
  rescue StandardError => e
    Rails.logger.error "[CEVICO lembretes] task #{task.id}: #{e.message}"
    skip(run, task, "erro: #{e.message.truncate(60)}")
  end

  # 👪 item 431: o cadastro de quem agendou esta consulta (com telefone), se houver
  def booker_contact(account, task)
    id = task.booked_by&.dig('contact_id')
    booker = id && account.contacts.find_by(id: id)
    booker if booker&.phone_number.present?
  end

  # por que esta consulta NÃO recebe a régua (nil = pode receber)
  def skip_reason(rcfg, regua, task, contact, force: false) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    # com telefone e ainda sem paciente: em sombra o cadastro não é criado; ao vivo o número não deu para entender
    return (task.phone.present? ? 'telefone sem cadastro de paciente' : 'sem telefone') if contact.nil?
    return 'sem telefone' if contact.phone_number.blank?
    # 🛑 item 428: IA desligada DE VEZ (botão vermelho) — nem o envio manual sai pelo robô
    return 'IA desligada de vez' if Crm::AiBlock.blocked?(contact)

    # 🚧 item 231 (cerca dos parceiros): consulta/exame de parceiro do hub só recebe
    # o lembrete quando o bloco "Pacientes do Oftalmofácil" deste lembrete está ligado
    if partner_patient?(task, contact) && !partner_enabled?(rcfg)
      Crm::PartnerGuard.block!("lembrete #{regua} (agendamento #{task.id})", contact: contact)
      return 'paciente de parceiro (cerca)'
    end
    return nil if force # envio manual: a equipe escolheu este paciente (coluna e tipo não barram)

    # item 312: só quem está nas colunas escolhidas do CRM (paciente de parceiro tem o bloco dele)
    by_stage = partner_patient?(task, contact) ? nil : stage_skip_reason(rcfg, contact)
    return by_stage if by_stage

    allowed = Array(rcfg['modalities']).compact_blank
    return nil if allowed.empty? || task.modality.blank? # sem filtro = todas as modalidades

    allowed.include?(task.modality) ? nil : "modalidade #{task.modality}"
  end

  # 🗂️ item 312 (02/10, "preciso poder escolher a coluna em que isso será
  # enviado"): com colunas marcadas no lembrete, só recebe quem tem o card numa
  # delas. Nenhuma marcada = todas (como era). O motivo aparece nas "puladas".
  def stage_skip_reason(rcfg, contact) # rubocop:disable Metrics/CyclomaticComplexity
    wanted = Array(rcfg['stage_ids']).map(&:to_i)
    return nil if wanted.empty?

    cards = Crm::Contact.where(contact_id: contact.id).includes(:stage).to_a
    return 'sem card no CRM' if cards.empty?
    return nil if cards.any? { |card| wanted.include?(card.stage_id) }

    "card na coluna #{cards.first.stage&.name || '?'}"
  end

  def partner_patient?(task, contact)
    Crm::PartnerGuard.partner_task?(task) || Crm::PartnerGuard.partner_contact?(contact)
  end

  def partner_enabled?(rcfg)
    rcfg.dig('partner', 'enabled') == true && rcfg.dig('partner', 'inbox_id').to_i.positive?
  end

  def foreign_unit_reason(template, task, partner:)
    return unless Crm::ReminderModels.foreign_unit?(template, task)

    where = partner ? 'no bloco Pacientes do Oftalmofácil' : 'neste lembrete'
    "o modelo #{template.dig('template_params', 'name')} é de outra unidade e a consulta é em #{unit_label(task)} — " \
      "escolha o modelo dessa unidade #{where}"
  end

  # ── caixa certa para o paciente (item 310, 02/10) ─────────────────────
  # Pedido dele: "a mensagem modelo será enviada através da caixa de entrada
  # em que a conversa já existe" (Google ou Instagram). Entre a caixa padrão
  # do lembrete e as caixas marcadas em "também envia por", vale a da conversa
  # MAIS RECENTE do paciente. Sem conversa em nenhuma delas, sai pela padrão.
  def routed_inbox(account, rcfg, contact, default_inbox)
    ids = ([default_inbox&.id] + Array(rcfg['inbox_ids']).map(&:to_i)).compact.uniq
    return default_inbox if ids.size < 2

    inbox_id = patient_inbox_id(account.conversations.where(contact_id: contact.id, inbox_id: ids))
    (inbox_id && account.inboxes.find_by(id: inbox_id)) || default_inbox
  end

  # a caixa em que o PACIENTE escreveu por último — mensagem automática
  # (campanha, lembrete antigo) não "puxa" a caixa (varredura 03/10); sem
  # mensagem dele, vale a última atividade
  def patient_inbox_id(convs)
    last_incoming = Message.where(conversation_id: convs.select(:id), message_type: :incoming)
                           .joins(:conversation).unscope(:order).group('conversations.inbox_id').maximum('messages.created_at')
    last_incoming.max_by { |_inbox_id, at| at }&.first ||
      convs.order(Arel.sql('last_activity_at DESC NULLS LAST, id DESC')).pick(:inbox_id)
  end

  # Item 314 (02/10; "quero ambientes mais separados para cada caixa de
  # entrada… selecionar exatamente a mensagem modelo correta daquela caixa"):
  # cada caixa marcada tem os SEUS modelos (by_inbox.<id>), escolhidos da lista
  # daquele número — nada de procurar "nome igual" na outra caixa.
  # 🎯 item 327: entre a caixa da conversa e a padrão ganha o modelo MAIS
  # ESPECÍFICO (médico/tipo de atendimento, depois unidade × geral — item 323);
  # empate = a caixa em que o paciente já conversa.
  # chosen = { caixa padrão => modelo padrão }
  def inbox_and_template_for(account, rcfg, contact, task, chosen)
    default_inbox, template = chosen.first
    routed = routed_inbox(account, rcfg, contact, default_inbox)
    return [default_inbox, template] if routed.nil? || routed.id == default_inbox&.id

    own = Crm::ReminderModels.pick(inbox_config(rcfg, routed), task)
    return [default_inbox, template] if own.nil? || Crm::ReminderModels.better?(template, own)

    [routed, own]
  end

  # A marca vale para a consulta COMO ESTAVA quando o lembrete saiu: consulta
  # remarcada (outro dia/hora) recebe o lembrete de novo (varredura 03/10). Marca
  # antiga sem a hora guardada (anterior ao item 288) continua valendo como gasta.
  def reminder_spent?(marks, regua, task)
    return false if marks[regua].blank?

    stored = marks[Crm::AppointmentReminderFollowup.due_key(regua)]
    return true if stored.blank?

    Time.zone.parse(stored.to_s).to_i == task.due_at.to_i
  rescue ArgumentError
    true
  end

  def inbox_config(rcfg, inbox)
    cfg = (rcfg['by_inbox'] || {})[inbox.id.to_s]
    cfg.is_a?(Hash) ? cfg : {}
  end

  # ── modelo certo para a consulta ──────────────────────────────────────
  # 🎯 item 327: quem escolhe é Crm::ReminderModels — modelos personalizados
  # por médico e por tipo de atendimento primeiro, depois o padrão; dentro de
  # cada um, o modelo da UNIDADE da consulta antes do geral.
  def unit_key(task)
    Crm::ReminderModels.unit_key(task)
  end

  # item 319 ("devo deixar sem nenhum preenchimento, para que pegue os contatos
  # da agenda, correto?"): variável deixada EM BRANCO no card ia vazia para a
  # Meta, que recusa o modelo. Agora o branco vale o dado da Agenda, na ordem
  # dos modelos de confirmação: {{1}} nome, {{2}} data, {{3}} hora, {{4}} valor.
  BLANK_VARS = { '1' => '{{nome}}', '2' => '{{data}}', '3' => '{{hora}}', '4' => '{{valor}}' }.freeze

  def fill_blank_vars!(params, preview) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    tokens = preview.to_s.scan(/\{\{\s*(\d+)\s*\}\}/).flatten.uniq
    return if tokens.empty? && params.dig('processed_params', 'body').blank?

    body = ((params['processed_params'] ||= {})['body'] ||= {})
    (tokens | body.keys.map(&:to_s)).each do |token|
      body[token] = BLANK_VARS[token] if body[token].to_s.strip.empty? && BLANK_VARS.key?(token)
    end
  end

  # {{hora}}/{{unidade}}/{{data}}/{{nome}}/{{valor}} nos VALORES das variáveis viram o dado da consulta
  def personalized_params(template_params, task, rcfg = {}, preview = nil)
    params = template_params.deep_dup
    fill_blank_vars!(params, preview)
    at = task.due_at&.in_time_zone(TZ)
    subs = {
      '{{hora}}' => at&.strftime('%H:%M').to_s,
      '{{data}}' => at&.strftime('%d/%m/%Y').to_s,
      '{{unidade}}' => unit_name(task),
      '{{nome_completo}}' => patient_name(task),
      '{{nome}}' => first_name(task),
      '{{primeiro_nome}}' => first_name(task),
      '{{parceiro}}' => partner_name(task),
      '{{valor}}' => appointment_value(task, rcfg)
    }
    body = params.dig('processed_params', 'body')
    body&.transform_values! { |v| subs.reduce(v.to_s) { |text, (key, val)| text.gsub(key, val) } }
    params
  end

  # 💳 19/10 (Vaneide, paciente nova marcada como retorno): a confirmação saiu
  # "💳 Valor da avaliação: R$sem custo à vista (Não realizamos parcelamento)".
  # Esse texto é FIXO no modelo da Meta — o sistema só preenche o {{valor}}. Um
  # valor em texto ("sem custo", retorno/pós-op) só cabe num modelo escrito para
  # aquele tipo de atendimento (item 327: Confirmação de consulta → modelos
  # personalizados → Retorno). No modelo padrão (o da avaliação) ou num modelo
  # só por médico, a consulta fica nas "puladas" com o motivo, e a equipe
  # confirma à mão — melhor do que a paciente ler "R$sem custo".
  # 🤝 item 386: paciente de parceiro só sai pelo modelo do bloco Oftalmofácil
  # (nunca pelos personalizados) — o motivo da pulada aponta para o lugar certo
  def free_value_reason(template, task, rcfg, partner: false) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return nil if template.nil? || template['modality'].present?

    value = appointment_value(task, rcfg)
    return nil if Crm::AppointmentPrice.to_number(value)

    body = personalized_params(template['template_params'], task, rcfg, template['message_preview']).dig('processed_params', 'body') || {}
    return nil unless body.values.any? { |text| text.to_s.include?(value) }

    if partner
      return "valor \"#{value}\" em texto não cabe no modelo do Oftalmofácil (que fala em R$) — " \
             'lance um número no card ou, para parceiro com valor combinado, use 0,00 em Agenda → Valores → Parceiros'
    end

    type = Crm::ReminderModels::MODALITY_LABELS[task.modality] || task.modality.presence || 'este tipo'
    "valor \"#{value}\" não cabe no modelo padrão (que fala em R$) — cadastre um modelo de #{type} em modelos personalizados"
  end

  # 💳 item 463 (11/12, Natália e Elisângela: "tá subindo o valor padrão"): a
  # Terezinha (glaucoma, R$ 350 no card) recebeu "R$ 150". O valor do card
  # estava certo; o modelo confirmacao_consulta_paulista da caixa INSTAGRAM (e o
  # do Tatuapé, em português) foi aprovado na Meta com "R$ 150" ESCRITO no texto,
  # sem a lacuna {{4}} — o sistema não tem onde pôr o valor. Varredura 24/11–
  # 11/12: as 98 confirmações dessa caixa saíram com R$ 150, inclusive pós-op
  # "sem custo" e retorno R$ 0. Agora o texto FINAL (corpo do modelo na Meta,
  # com as lacunas preenchidas) é conferido: se ele fala em R$ e nenhum R$ dele
  # é o valor da consulta, não sai — fica nas puladas com o motivo e a equipe
  # recebe uma tarefa para confirmar à mão. Modelo sem R$ nenhum não é conferido.
  MONEY_IN_TEXT = /R\$\s*([\d.]+(?:,\d{1,2})?)/

  def fixed_value_reason(inbox, template, task, rcfg) # rubocop:disable Metrics/CyclomaticComplexity
    return nil if template.nil?

    amounts = rendered_text(inbox, template, task, rcfg).scan(MONEY_IN_TEXT).flatten
                                                        .filter_map { |raw| Crm::AppointmentPrice.to_number(raw) }.uniq
    return nil if amounts.empty?

    value = appointment_value(task, rcfg)
    number = Crm::AppointmentPrice.to_number(value)
    return nil if number && amounts.include?(number)

    said = amounts.map { |n| "R$ #{Crm::AppointmentPrice.money(n)}" }.join(' / ')
    wanted = number ? "R$ #{Crm::AppointmentPrice.money(number)}" : "\"#{value}\""
    "o modelo #{template.dig('template_params', 'name')} desta caixa diria #{said} e a consulta é #{wanted} " \
      '(valor fixo no texto do modelo) — confirme à mão'
  end

  # o texto que o paciente leria: corpo do modelo aprovado na Meta (o da
  # caixa, mesmo nome e idioma) com as lacunas preenchidas; sem o modelo
  # sincronizado, a prévia guardada no card do lembrete
  def rendered_text(inbox, template, task, rcfg)
    params = template['template_params'] || {}
    body = personalized_params(params, task, rcfg, template['message_preview']).dig('processed_params', 'body') || {}
    source = meta_body(inbox, params).presence || template['message_preview'].to_s
    source.gsub(/\{\{\s*(\d+)\s*\}\}/) { body[Regexp.last_match(1)].to_s }
  end

  def meta_body(inbox, params) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    channel = inbox&.channel
    list = channel.respond_to?(:message_templates) ? channel.message_templates : nil
    found = Array(list).find do |tpl|
      tpl['name'] == params['name'] && (params['language'].blank? || tpl['language'] == params['language'])
    end
    Array(found&.dig('components')).find { |part| part['type'] == 'BODY' }&.dig('text').to_s
  end

  # tarefa para a equipe UMA vez por consulta e régua (a régua roda a cada 15 min)
  FIXED_WARN_KEY = 'cevico:lembrete:valor_fixo:%<task>s:%<regua>s'.freeze

  def warn_fixed_value!(account, contact, task, regua, reason)
    return unless Redis::Alfred.set(format(FIXED_WARN_KEY, task: task.id, regua: regua), 1, nx: true, ex: 3.days.to_i)

    conversation = account.conversations.where(contact_id: contact.id).order(last_activity_at: :desc).first
    Crm::HandoffTask.open!(account: account, contact: contact, conversation: conversation, agent_key: Crm::HandoffTask::CONFIRMATION_KEY,
                           motivo: 'Confirmação NÃO enviada: valor do modelo diferente da consulta',
                           detalhes: "Consulta #{task.due_at&.in_time_zone(TZ)&.strftime('%d/%m %H:%M')} · #{reason}.")
  rescue StandardError => e
    Rails.logger.warn "[CEVICO lembretes] aviso do valor fixo (consulta #{task.id}): #{e.message}"
  end

  # 💰 item 324: o valor sai de Crm::AppointmentPrice — lançado à mão no card
  # → escrito na observação → pré-configurado do tipo (particular por médico,
  # exames, avaliação, retorno, pós-op) → valor padrão deste lembrete
  def appointment_value(task, rcfg)
    appointment_price(task, rcfg)&.dig(:text) || rcfg['default_value'].presence || DEFAULT_VALUE
  end

  # 💰 item 340: o valor E de onde saiu ({ text:, label: }) — vai também para a
  # lista de "Enviados" ("R$ 350 · escrito no tipo de consulta")
  def appointment_price(task, rcfg)
    @price_cfg ||= {}
    cfg = (@price_cfg[task.account_id] ||= Crm::AppointmentPrice.config(task.account))
    Crm::AppointmentPrice.resolve(cfg, task, fallback: rcfg['default_value'].presence || DEFAULT_VALUE)
  rescue StandardError => e
    Rails.logger.warn "[CEVICO lembretes] valor da task #{task.id}: #{e.message}"
    nil
  end

  def patient_name(task)
    task.title.to_s.sub(/\A(Consulta|Exame|Retorno|Pós-operatório|Teleconsulta):\s*/i, '').delete('✅').strip.presence ||
      task.contact&.name.to_s.presence || 'Paciente'
  end

  # 🙋 item 323 (04/10; "é possível usar apenas o primeiro nome na hora de
  # chamar a pessoa?… primeiro nome só vai pra mensagem mesmo; o nome completo
  # é o que vai para ficha, agenda etc."): NA MENSAGEM, {{nome}} (e o campo em
  # branco) é só o primeiro nome — a primeira palavra do nome da Agenda, sem
  # tratamento na frente (Sr., Dra., Dona) e com a letra arrumada quando veio
  # tudo em maiúsculas ou minúsculas ("MARIA DA SILVA" → "Maria"). Quem
  # precisar do nome inteiro no texto escreve {{nome_completo}}. Ficha,
  # Agenda e as listas da rodada continuam com o nome completo.
  HONORIFICS = /\A(sr|sra|srta|dr|dra|dona|seu)\.?\z/i

  def first_name(task)
    first = patient_name(task).split(/\s+/).grep_v(HONORIFICS).first.to_s
    return patient_name(task) if first.blank?

    [first.upcase, first.downcase].include?(first) ? first.mb_chars.capitalize.to_s : first
  end

  # nome do parceiro do hub (o sync grava em source_detail) — vazio para a CEVICO
  def partner_name(task)
    task.source_detail.to_s.presence || (task.contact&.additional_attributes || {})['parceiro'].to_s
  end

  # o nome da unidade como vai NA MENSAGEM ({{unidade}}) — 🏢 rodada 334: o
  # nome que a EMPRESA deu à unidade (Identidade da empresa); clínica sem
  # lista própria = os nomes da Agenda, como sempre
  def unit_name(task)
    key = unit_key(task)
    company_for(task.account_id).units.find { |u| u['key'] == key.to_s }&.dig('label') || key
  end

  def company_for(account_id)
    @companies ||= {}
    @companies[account_id] ||= Cevico::Company.for(Account.find_by(id: account_id))
  end

  # o mesmo para as listas da rodada, avisando quando a unidade foi presumida
  def unit_label(task)
    task.unit.to_s.strip.present? ? unit_name(task) : "#{unit_name(task)} (sem unidade na Agenda)"
  end

  # ── registro da rodada: quem recebeu / receberia e quem foi pulado ──
  # general: saiu o modelo "geral" (não o da unidade) — a lista avisa
  # model: saiu um modelo PERSONALIZADO (item 327) — "Retorno · Dra. Roberta Negri"
  # price (item 340): o valor que foi no {{valor}} e de onde saiu
  def entry_for(task, contact, template: nil, partner: false, inbox: nil, general: nil, model: nil, message_id: nil, price: nil) # rubocop:disable Metrics/ParameterLists, Metrics/CyclomaticComplexity
    at = task.due_at&.in_time_zone(TZ)
    { 'task_id' => task.id, 'name' => patient_name(task), 'phone_tail' => contact.phone_number.to_s.last(4),
      'when' => at&.strftime('%d/%m %H:%M'), 'unit' => unit_label(task), 'template' => template, 'contact_id' => contact.id,
      'general' => (general ? true : nil), 'model' => model.presence,
      'inbox' => inbox&.name, # item 310: por qual caixa saiu / sairia
      'message_id' => message_id, # #45: a mensagem gravada, para conferir depois se a Meta recusou
      'value' => price&.dig(:text).presence, 'value_source' => price&.dig(:label).presence,
      'partner' => (partner ? partner_name(task).presence || 'Oftalmofácil' : nil) }.compact
  end

  # ── a Meta recusou (#45/RESIL-7, auditoria 10/2026) ────────────────────
  # O lembrete é dado como "enviado" quando a mensagem é gravada, mas a Meta
  # responde DEPOIS (modelo pausado, variável vazia, número inválido…) e a
  # mensagem fica `status: failed`. A cada rodada do cron, as consultas de
  # hoje em diante são conferidas pela MARCA do paciente (dN_message_id — não
  # pela lista da tela, que é cortada em 80 e trocada quando o dia vira): a
  # recusada sai das enviadas, entra nas puladas com o erro, a marca da
  # consulta é devolvida (o reforço não conta horas de uma mensagem que nunca
  # chegou), fica a nota "recusada" na consulta para NÃO reenviar sozinho (a
  # causa costuma ser a mesma) e a responsável ganha uma tarefa — ela corrige
  # e reenvia pelo card. Muitas recusas de uma vez = uma tarefa resumo.
  def reconcile_refused(account, reguas, now_sp)
    hits = refused_hits(account, reguas, now_sp)
    return if hits.empty?

    hits.each { |hit| mark_refused!(hit[:contact], hit[:task], hit[:regua], hit[:error]) }
    record_refused_hits(CrmSetting.find_by(account: account), hits)
    notify_refused_all(account, hits)
  rescue StandardError => e
    Rails.logger.warn "[CEVICO lembretes] conferência das recusas: #{e.message}"
  end

  # régua por régua: sai das "enviadas" e entra nas "puladas" com o erro
  def record_refused_hits(settings, hits)
    return if settings.blank?

    hits.group_by { |hit| hit[:regua] }.each do |regua, list|
      record_refused(settings, regua, list.map { |h| entry_for(h[:task], h[:contact], message_id: h[:message_id]).merge('error' => h[:error]) })
    end
  end

  # { task:, contact:, regua:, error:, message_id: } de cada lembrete que a Meta recusou
  def refused_hits(account, reguas, now_sp)
    return [] if reguas.empty?

    found = upcoming_marks(account, now_sp).flat_map do |task, contact, entry|
      reguas.filter_map do |regua|
        id = entry[self.class.message_key(regua)]
        { task: task, contact: contact, regua: regua, message_id: id } if id.present?
      end
    end
    with_meta_errors(found)
  end

  # só os que a Meta recusou, com o erro dela em :error
  def with_meta_errors(found)
    refused = Crm::SendTemplateService.refused(found.pluck(:message_id))
    found.filter_map { |f| f.merge(error: refused[f[:message_id]]) if refused.key?(f[:message_id]) }
  end

  # [consulta, paciente, marcas da consulta] das consultas de hoje em diante
  # (até o alcance do reforço) — lembrete e reforço conferem a partir daqui.
  # Uma leitura por conta por rodada (memória da instância).
  def upcoming_marks(account, now_sp)
    @upcoming_marks ||= {}
    @upcoming_marks[account.id] ||= begin
      tasks = upcoming_tasks(account, now_sp)
      contacts = account.contacts.where(id: tasks.map(&:contact_id).uniq)
                        .where("additional_attributes -> 'cevico_appt_reminders' IS NOT NULL").index_by(&:id)
      tasks.filter_map { |task| marks_of(task, contacts[task.contact_id]) }
    end
  end

  def marks_of(task, contact)
    entry = contact && (contact.additional_attributes['cevico_appt_reminders'] || {})[task.id.to_s]
    [task, contact, entry] if entry.present?
  end

  def upcoming_tasks(account, now_sp)
    account.tasks.where(task_type: 'consulta', canceled_at: nil, archived_at: nil)
           .where(due_at: now_sp.beginning_of_day..(now_sp + Crm::AppointmentReminderFollowup::LOOKAHEAD))
           .where.not(contact_id: nil).to_a
  end

  # poucas recusas = uma tarefa por paciente (com a conversa); muitas = resumo
  def notify_refused_all(account, hits)
    return notify_refused_summary(account, hits) if hits.size >= SUMMARY_AT

    hits.each { |hit| notify_refused(account, hit) }
  end

  def refused_label(hit)
    hit[:number] ? "Reforço #{hit[:number]} do lembrete #{hit[:regua].upcase}" : "Lembrete #{hit[:regua].upcase}"
  end

  # modelo pausado na Meta derruba dezenas de lembretes numa manhã: UMA tarefa
  # (aberta hoje, complementada enquanto chegam mais) com o erro mais comum e
  # os pacientes — em vez de 30–60 tarefas e notas para a responsável
  SUMMARY_TITLE = '🚫 Lembretes recusados pela Meta — confira o modelo e os telefones'.freeze

  def notify_refused_summary(account, hits) # rubocop:disable Metrics/AbcSize
    entry = summary_entry(hits)
    existing = account.tasks.where(task_type: Crm::HandoffTask::TASK_TYPE, status: %i[todo doing], title: SUMMARY_TITLE)
                      .where(created_at: TZ.now.beginning_of_day..).order(:created_at).first
    return existing.update!(description: [existing.description.presence, entry].compact.join("\n\n")) if existing

    account.tasks.create!(title: SUMMARY_TITLE, description: entry, task_type: Crm::HandoffTask::TASK_TYPE, priority: :high, status: :todo,
                          due_at: TZ.now.end_of_day, creator: account.administrators.first || account.users.first,
                          assignee: Crm::TaskOwner.resolve(account, task_type: 'cirurgia') || account.administrators.order(:id).first)
  rescue StandardError => e
    Rails.logger.warn "[CEVICO lembretes] tarefa resumo das recusas: #{e.message}"
  end

  # o texto da tarefa resumo: quantos, de que tipo, o erro mais comum e os pacientes
  def summary_entry(hits) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    common = hits.map { |h| h[:error].to_s }.tally.max_by(&:last)&.first.to_s
    kinds = hits.group_by { |h| refused_label(h) }.map { |label, list| "#{list.size} × #{label}" }.join(', ')
    names = hits.first(20).map { |h| "#{patient_name(h[:task])} (#{h[:task].due_at&.in_time_zone(TZ)&.strftime('%d/%m %H:%M')})" }
    "#{TZ.now.strftime('%d/%m %H:%M')} · #{hits.size} não chegaram (#{kinds}). Erro mais comum: #{common.truncate(120)}. " \
      "Pacientes: #{names.join('; ')}#{hits.size > names.size ? ' e outros' : ''}. " \
      'Confira o modelo do lembrete na Meta e os telefones das fichas; depois reenvie pelo card.'
  end

  def refused_text(error)
    "a Meta recusou: #{error.to_s.truncate(80)} — corrija e reenvie pelo card"
  end

  def refused_reason(marks, regua, task)
    note = marks[self.class.refused_key(regua)]
    return nil unless note.is_a?(Hash)
    return nil if note['due'].present? && Time.zone.parse(note['due'].to_s).to_i != task.due_at.to_i # remarcou: ciclo novo

    refused_text(note['error'])
  rescue ArgumentError
    nil
  end

  # devolve a marca da régua (e a mensagem guardada) e deixa a nota da recusa na consulta
  def mark_refused!(contact, task, regua, error)
    Cevico::AttributeMerge.merge!(contact) do |attrs|
      marks = attrs['cevico_appt_reminders'] || {}
      entry = (marks[task.id.to_s] || {}).except(regua, Crm::AppointmentReminderFollowup.due_key(regua),
                                                 Crm::AppointmentReminderFollowup.inbox_key(regua), self.class.message_key(regua))
      entry = entry.merge(self.class.refused_key(regua) => { 'at' => Time.current.iso8601, 'error' => error.to_s.truncate(160),
                                                             'due' => task.due_at&.iso8601 })
      attrs.merge('cevico_appt_reminders' => marks.merge(task.id.to_s => entry))
    end
  end

  # hit = { task:, contact:, regua:, error:, message_id:, number: (só reforço) }
  def notify_refused(account, hit)
    task = hit[:task]
    conversation = Message.find_by(id: hit[:message_id])&.conversation
    # agent_key vira o nome na nota/tarefa (não há atendente de IA por trás)
    Crm::HandoffTask.open!(account: account, contact: hit[:contact], conversation: conversation, agent_key: 'Confirmação de consulta',
                           motivo: "#{refused_label(hit)} não chegou: a Meta recusou",
                           detalhes: "Consulta #{task.due_at&.in_time_zone(TZ)&.strftime('%d/%m %H:%M')} · erro: #{hit[:error]}. " \
                                     'Confira o telefone na ficha e o modelo do lembrete; depois reenvie pelo card.')
  rescue StandardError => e
    Rails.logger.warn "[CEVICO lembretes] aviso da recusa (consulta #{task.id}): #{e.message}"
  end

  # sai das "enviadas" e entra nas "puladas" com o erro da Meta
  def record_refused(settings, regua, entries)
    task_ids = entries.pluck('task_id')
    skipped = entries.map { |e| e.slice('task_id', 'name', 'when', 'unit').merge('why' => refused_text(e['error'])) }
    settings.with_lock do
      agenda = settings.agenda_config || {}
      state = agenda[STATE_KEY] || {}
      current = state[regua] || {}
      kept = Array(current['sent']).reject { |e| task_ids.include?(e['task_id']) }
      state[regua] = current.merge('sent' => kept, 'skipped' => (skipped + Array(current['skipped'])).first(LIST_CAP))
      settings.update!(agenda_config: agenda.merge(STATE_KEY => state))
    end
  end

  def skip(run, task, why)
    run['skipped'] << { 'task_id' => task.id, 'name' => patient_name(task), 'why' => why,
                        'when' => task.due_at&.in_time_zone(TZ)&.strftime('%d/%m %H:%M'), 'unit' => unit_label(task) }
    nil
  end

  def record_run(account, regua, run, now_sp, shadow:) # rubocop:disable Metrics/CyclomaticComplexity
    settings = CrmSetting.find_by(account: account)
    return if settings.blank?

    settings.with_lock do
      agenda = settings.agenda_config || {}
      rcfg = agenda.dig('appointment_reminders', regua) || {}
      state = agenda[STATE_KEY] || {}
      dates = self.class.target_dates(regua, rcfg, now_sp).map(&:iso8601)
      state[regua] = {
        'last_run_at' => now_sp.iso8601, 'mode' => shadow ? 'shadow' : 'live', 'dates' => dates,
        'sent' => kept_sent(run, state[regua], dates, now_sp, shadow: shadow).first(LIST_CAP),
        'skipped' => run['skipped'].first(LIST_CAP)
      }
      settings.update!(agenda_config: agenda.merge(STATE_KEY => state))
    end
  rescue StandardError => e
    Rails.logger.warn "[CEVICO lembretes] registro da rodada: #{e.message}"
  end

  # item 320: o envio manual de UM paciente só mexe na linha dele — sai das
  # puladas e entra nas enviadas (ou troca o motivo); o resto da lista fica
  def record_manual(account, regua, run, task_id, now_sp) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    settings = CrmSetting.find_by(account: account)
    return if settings.blank?

    settings.with_lock do
      agenda = settings.agenda_config || {}
      state = agenda[STATE_KEY] || {}
      prev = state[regua] || { 'mode' => 'live', 'dates' => [] }
      others = ->(list) { Array(list).reject { |entry| entry['task_id'] == task_id } }
      state[regua] = prev.merge(
        'last_manual_at' => now_sp.iso8601,
        'sent' => (others.call(prev['sent']) + run['sent'].map { |e| e.merge('manual' => true) }).first(LIST_CAP),
        'skipped' => (others.call(prev['skipped']) + run['skipped']).first(LIST_CAP)
      )
      settings.update!(agenda_config: agenda.merge(STATE_KEY => state))
    end
  rescue StandardError => e
    Rails.logger.warn "[CEVICO lembretes] registro do envio manual: #{e.message}"
  end

  # o cron roda 4x por hora, na hora do lembrete e na seguinte: nas rodadas
  # depois da primeira todo mundo já tem marca e "enviadas" viria vazio (em
  # 03/10 ele viu "0 enviada(s)" às 11:45 com os envios feitos às 10h). A lista
  # do DIA vai somando: quem recebeu numa rodada continua nela (item 319).
  def kept_sent(run, previous, dates, now_sp, shadow:) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    previous ||= {}
    same_round = previous['dates'] == dates && previous['mode'] == (shadow ? 'shadow' : 'live') &&
                 same_day?(previous['last_run_at'], now_sp)
    return run['sent'] unless same_round
    return run['sent'] if shadow && run['sent'].any? # sombra lista todos de novo a cada rodada

    (Array(previous['sent']) + run['sent']).uniq { |entry| entry['task_id'] }
  end

  def same_day?(iso, now_sp)
    at = Time.zone.parse(iso.to_s)&.in_time_zone(TZ)
    at.present? && at.to_date == now_sp.to_date
  rescue ArgumentError
    false
  end

  # grava a marca dentro da trava ANTES do envio; false = outra rodada já pegou
  # esta consulta. Consulta remarcada = ciclo novo: as marcas antigas (réguas,
  # reforços, confirmou/recusou) saem para a nova data receber tudo de novo.
  def claim_reminder!(contact, task, regua, inbox: nil, force: false)
    claimed = false
    Cevico::AttributeMerge.merge!(contact) do |attrs|
      marks = attrs['cevico_appt_reminders'] || {}
      entry = marks[task.id.to_s] || {}
      next attrs if reminder_spent?(entry, regua, task) && !force

      claimed = true
      entry = {} if entry[regua].present? # marca antiga de outra data/hora
      attrs.merge('cevico_appt_reminders' => prune_marks(marks.merge(task.id.to_s => stamped(entry, regua, task, inbox))))
    end
    claimed
  end

  def stamped(entry, regua, task, inbox)
    # reenvio (pelo card ou consulta remarcada): a nota "a Meta recusou" e a mensagem antiga saem junto
    entry.except(self.class.refused_key(regua), self.class.message_key(regua))
         .merge(regua => Time.current.iso8601,
                Crm::AppointmentReminderFollowup.inbox_key(regua) => inbox&.id, # item 310: o reforço sai pela MESMA caixa
                Crm::AppointmentReminderFollowup.due_key(regua) => task.due_at&.iso8601).compact # item 288: remarcou = não é a mesma
  end

  # poda: marcas de consultas antigas não servem pra mais nada (só as datas
  # entram na conta — a marca também guarda o id da caixa, item 310)
  def prune_marks(marks)
    return marks unless marks.size > MAX_MARK_ENTRIES

    marks.sort_by { |_id, e| e.values.grep(String).max.to_s }.last(MAX_MARK_ENTRIES).to_h
  end

  def release_reminder!(contact, task, regua)
    Cevico::AttributeMerge.merge!(contact) do |attrs|
      marks = attrs['cevico_appt_reminders'] || {}
      entry = (marks[task.id.to_s] || {}).except(regua, Crm::AppointmentReminderFollowup.due_key(regua),
                                                 Crm::AppointmentReminderFollowup.inbox_key(regua), self.class.message_key(regua))
      attrs.merge('cevico_appt_reminders' => marks.merge(task.id.to_s => entry))
    end
  end

  # guarda o id da mensagem gravada na marca da consulta (lembrete ou reforço)
  def remember_reminder_message!(contact, task, key, message_id)
    return if message_id.blank?

    Cevico::AttributeMerge.merge!(contact) do |attrs|
      marks = attrs['cevico_appt_reminders'] || {}
      attrs.merge('cevico_appt_reminders' => marks.merge(task.id.to_s => (marks[task.id.to_s] || {}).merge(key => message_id)))
    end
  end
end
