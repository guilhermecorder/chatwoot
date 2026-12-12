# 🩺 PACIENTE ANTIGO (item 463, 11/12/2026). Vaneide: "a IA acabou de agendar um
# paciente de retorno como primeira consulta e agendou por R$ 150… precisamos que
# a IA reconheça o paciente pelo histórico, mesmo quando ele estiver sem TAG".
#
# O caso (08/12, caixa GOOGLE): Felipe Ferraz pediu "exame de avaliação"; a IA
# ofereceu avaliação de R$ 150; ele contou que fez cirurgia há 1 ano e a IA
# marcou como avaliação nova mesmo assim. Duas causas, conferidas na produção:
#   1. o atendente de IA só recebia nome, telefone, coluna e a consulta FUTURA —
#      nenhuma consulta ou cirurgia do passado;
#   2. a catarata dele (FACO, Dra. Roberta, 02/12/2025) estava num cadastro
#      DUPLICADO criado pela sincronização do Oftalmofácil, com o telefone
#      faltando um dígito (+55 11 9626-2624 × +55 11 96262-6234).
#
# Aqui o sistema responde "este contato já é paciente?" olhando:
#   - consultas com presença marcada; retorno, pós-op e exames passados (menos
#     falta) — avaliação sem presença marcada NÃO conta (quem faltou e quer
#     remarcar segue com a IA);
#   - cirurgias na Agenda (passadas ou marcadas, não canceladas);
#   - cirurgias no Oftalmofácil (não canceladas);
# no cadastro de quem conversa e em cadastros PARECIDOS: mesmo nome completo
# (2+ palavras) com telefone igual ou a um dígito de diferença.
#
# Quem usa: Crm::ResponderAgentService (linha "Histórico do paciente" no
# contexto) e Crm::ResponderAgentJob (trava: paciente antigo não recebe valor
# nem agendamento da IA; a equipe assume).
module Crm::KnownPatient # rubocop:disable Metrics/ModuleLength
  module_function

  PAST_TYPES = %w[retorno pos_op exames].freeze
  MAX_SIMILAR = 5

  # { known:, via:, lines:, doctor:, other_contacts: } — known false = nada achado
  def check(account, contact) # rubocop:disable Metrics/CyclomaticComplexity
    return empty if account.blank? || contact.blank?

    own = history_for(account, contact)
    return result(own, :cadastro, []) if own.any?

    similar = similar_contacts(account, contact)
    found = similar.flat_map { |other| history_for(account, other) }
    return result(found, :parecido, similar) if found.any?

    empty
  rescue StandardError => e
    Rails.logger.warn "[Crm::KnownPatient] contato #{contact&.id}: #{e.message}"
    empty
  end

  def known?(account, contact)
    check(account, contact)[:known]
  end

  def empty
    { known: false, via: nil, lines: [], doctor: nil, other_contacts: [] }
  end

  def result(items, via, others)
    items = items.sort_by { |item| item[:at] || Time.zone.at(0) }.reverse
    { known: true, via: via, lines: items.first(4).pluck(:text),
      doctor: items.find { |item| item[:doctor].present? }&.dig(:doctor),
      other_contacts: others.map { |other| { id: other.id, name: other.name, phone: other.phone_number } } }
  end

  # [{ at:, text:, doctor: }]
  def history_for(account, contact)
    agenda_history(account, contact) + oftalmofacil_history(account, contact)
  end

  def agenda_history(account, contact)
    today = Crm::AgendaSlots::TZ.now.beginning_of_day
    scope = Task.for_patient(account, contact).where(canceled_at: nil).where.not(due_at: nil)
                .where("tasks.title NOT LIKE '⚠️%'")
    surgeries = scope.where(task_type: 'cirurgia').order(due_at: :desc).limit(5).to_a
    consults = scope.where(task_type: 'consulta').where('due_at < ?', today)
                    .where("attendance = 'attended' OR (modality IN (?) AND (attendance IS NULL OR attendance <> 'missed'))", PAST_TYPES)
                    .order(due_at: :desc).limit(5).to_a
    surgeries.map { |task| task_item(task, 'cirurgia') } + consults.map { |task| task_item(task, consult_label(task)) }
  end

  def consult_label(task)
    { 'retorno' => 'retorno', 'pos_op' => 'consulta de pós-operatório', 'exames' => 'exames' }[task.modality.to_s] || 'consulta'
  end

  def task_item(task, label)
    at = task.due_at.in_time_zone(Crm::AgendaSlots::TZ)
    future = at > Time.current
    text = [("#{label} marcada para" if future) || label, at.strftime('%d/%m/%Y'), task.procedure.presence&.truncate(60),
            task.doctor.presence].compact.join(' · ')
    { at: at, text: text, doctor: task.doctor.presence }
  end

  def oftalmofacil_history(account, contact)
    Crm::OftalmofacilSurgery.where(account_id: account.id, contact_id: contact.id).where.not(status_kind: 'cancelada')
                            .order(surgery_date: :desc).limit(5).map do |surgery|
      date = surgery.surgery_date
      text = ['cirurgia (Oftalmofácil)', date&.strftime('%d/%m/%Y'), surgery.procedure_name.presence&.truncate(60),
              surgery.eye.presence, surgery.status_kind_label].compact.join(' · ')
      { at: date&.in_time_zone(Crm::AgendaSlots::TZ), text: text, doctor: nil }
    end
  end

  # outros cadastros da MESMA pessoa: nome completo igual (sem acento, sem
  # diferença de maiúscula) e telefone igual ou com UM dígito de diferença
  def similar_contacts(account, contact) # rubocop:disable Metrics/AbcSize
    name = contact.name.to_s.squish
    return [] if name.split.size < 2

    digits = national(contact.phone_number)
    return [] if digits.length < 10

    folded = fold(name)
    account.contacts.where.not(id: contact.id).where('LOWER(name) LIKE ?', "#{name.split.first.downcase}%")
           .limit(200).select { |other| fold(other.name) == folded && close_phone?(digits, national(other.phone_number)) }
           .first(MAX_SIMILAR)
  end

  def close_phone?(left, right)
    return false if right.length < 10
    return true if Crm::AppointmentRecorder.same_phone_line?(left, right)

    distance(left, right) <= 1
  end

  # só os números, sem o 55 do Brasil
  def national(phone)
    digits = phone.to_s.gsub(/\D/, '')
    digits.length >= 12 && digits.start_with?('55') ? digits[2..] : digits
  end

  def fold(text)
    I18n.transliterate(text.to_s).downcase.squish
  end

  # quantas trocas/faltas de dígito separam os dois números
  def distance(left, right) # rubocop:disable Metrics/AbcSize
    return (left.length - right.length).abs if left.empty? || right.empty?

    row = (0..right.length).to_a
    left.each_char.with_index(1) do |lc, i|
      prev = row.dup
      row[0] = i
      right.each_char.with_index(1) do |rc, j|
        row[j] = [prev[j] + 1, row[j - 1] + 1, prev[j - 1] + (lc == rc ? 0 : 1)].min
      end
    end
    row.last
  end

  # ── texto para o atendente de IA ─────────────────────────────────────────
  RULE = 'REGRA DO PACIENTE ANTIGO (equipe, 11/12): quem JÁ consultou ou operou na CEVICO não é avaliação nova — ' \
         'NÃO informe valor nenhum, NÃO ofereça horários e NÃO agende. Diga que vai confirmar com a equipe o médico que ' \
         'acompanha, o valor e se precisa de exames, e chame a equipe (chamar_humano). Vale também quando o paciente CONTA ' \
         'que já é paciente (já operou, fez cirurgia aqui, já consultou, "meu médico", retorno, revisão) — mesmo sem nada no histórico.'.freeze

  def context_line(info)
    return "- Histórico do paciente na CEVICO: nada encontrado por este telefone.\n- #{RULE}" unless info[:known]

    where = if info[:via] == :parecido
              others = info[:other_contacts].map { |other| "#{other[:name]} #{other[:phone]}" }.join(', ')
              " (achado em outro cadastro com o mesmo nome e telefone quase igual: #{others})"
            end
    "- Histórico do paciente na CEVICO: JÁ É PACIENTE#{where} — #{info[:lines].join('; ')}.\n- #{RULE}"
  end
end
