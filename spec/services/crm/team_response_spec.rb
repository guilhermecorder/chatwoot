require 'rails_helper'

# 🎧 item 455: Dashboard dos Agentes 2.0 — o que conta como da atendente, a espera do paciente no horário comercial,
# o dia útil sem mensagem e o que conta como "andou no funil".
RSpec.describe Crm::TeamResponse do
  let(:tz) { ActiveSupport::TimeZone['America/Sao_Paulo'] }
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, name: 'Vaneide', display_name: 'Vaneide') }
  let(:admin) { create(:user, :administrator, account: account, name: 'Guilherme', display_name: 'Guilherme') }
  let(:inbox) { create(:inbox, account: account) }
  let(:pipeline) { Crm::Pipeline.create!(account: account, name: 'CEVICO | Jornada do Paciente', position: 0) }
  let(:stages) do
    ['Novos Contatos', 'Envio de Orçamento', 'Agendamento de Consulta', 'Consulta Confirmada', 'Consulta Realizada']
      .each_with_index.to_h { |name, i| [name, Crm::Stage.create!(pipeline: pipeline, name: name, position: i, color: '#2563EB')] }
  end
  # terça 10/11/2026 e quarta 11/11 (dia útil sem nenhuma mensagem dela)
  let(:at) { ->(hhmm, day = 10) { tz.local(2026, 11, day, *hhmm.split(':').map(&:to_i)) } }

  def patient_with_card(stage_name)
    contact = create(:contact, account: account)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    card = Crm::Contact.create!(contact: contact, pipeline: pipeline, stage: stages[stage_name])
    Crm::StageLog.where(crm_contact_id: card.id).update_all(entered_at: at.call('07:00')) # rubocop:disable Rails/SkipsModelValidations
    [conversation, card]
  end

  def msg(conversation, type, time, sender, attrs = {})
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: type, sender: sender,
                     created_at: time, additional_attributes: attrs)
  end

  def enter(card, stage_name, time)
    stage = stages[stage_name]
    Crm::StageLog.create!(crm_contact: card, stage_id: stage.id, stage_name: stage.name, event_type: 'entered', entered_at: time)
  end

  def report(admins: false)
    described_class.new(account, since: at.call('00:00'), until_at: at.call('23:59', 11), admins: admins).call
  end

  before do
    travel_to tz.local(2026, 11, 12, 12, 0)
    booked, booked_card = patient_with_card('Envio de Orçamento')
    msg(booked, :incoming, at.call('09:00'), booked.contact)
    msg(booked, :outgoing, at.call('09:20'), agent)                                  # ela: 20 min depois
    msg(booked, :outgoing, at.call('09:25'), agent, 'cevico_ia_agent' => 'texto')    # IA no nome dela: não conta
    msg(booked, :outgoing, at.call('09:30'), agent, 'cevico_wa_billing' => { 'x' => 1 }) # cobrança da Meta: conta
    msg(booked, :outgoing, at.call('10:00'), admin)                                  # administrador: fora por padrão
    enter(booked_card, 'Agendamento de Consulta', at.call('11:00'))                   # agendou depois da resposta

    came, came_card = patient_with_card('Consulta Confirmada')
    msg(came, :incoming, at.call('13:00'), came.contact)
    msg(came, :outgoing, at.call('13:05'), agent)
    enter(came_card, 'Consulta Realizada', at.call('15:00')) # anda sozinho pela Agenda: não é mérito dela
  end

  it 'conta só o que a atendente escreveu e mede a espera no horário comercial', :aggregate_failures do
    data = report
    expect(data[:people].pluck(:name)).to eq(['Vaneide'])
    vaneide = data[:people].first
    expect(vaneide[:messages]).to eq(3)
    expect(vaneide[:reply]).to include(n: 2, mediana_min: 13, ate_30_min: 2, acima_4h: 0)
    expect(vaneide[:days]).to eq(2)
    expect(vaneide[:days_absent]).to eq(1)
    expect(vaneide[:absent_days]).to eq(['2026-11-11'])
    expect(data[:hours]).to eq('seg a sex, 8h às 17h')
  end

  it 'só conta como andou o que depende da atendente (agendou), não a consulta realizada', :aggregate_failures do
    vaneide = report[:people].first
    expect(vaneide[:conversations]).to eq(2)
    expect(vaneide[:moved_count]).to eq(1)
    expect(vaneide[:booked_count]).to eq(1)
    expect(vaneide[:moves].first[:moved]).to include(from: 'Envio de Orçamento', to: 'Agendamento de Consulta', booked: true)
    expect(vaneide[:stage_mix].pluck(:label)).to contain_exactly('Envio de Orçamento', 'Consulta Confirmada')
  end

  it 'os administradores entram só quando pedidos', :aggregate_failures do
    expect(report[:admins_hidden]).to eq(1)
    expect(report(admins: true)[:people].pluck(:name)).to contain_exactly('Vaneide', 'Guilherme')
  end

  it 'o login da IA nunca conta como gente' do
    CrmSetting.find_or_create_by!(account_id: account.id).update!(agenda_config: { 'ai_user_id' => agent.id })
    expect(report[:people]).to be_empty
  end

  it 'mede minutos comerciais atravessando a noite' do
    expect(described_class.business_minutes(at.call('16:50'), at.call('08:10', 11))).to eq(20)
  end
end
