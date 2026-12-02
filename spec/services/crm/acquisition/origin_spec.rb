require 'rails_helper'

# 🧭 item 446 (01/12) — a ORIGEM em todos os indicadores: cada etapa da Jornada
# dividida pelas fontes (6 desde o item 451) e pelas caixas de entrada. O total de cada etapa TEM de
# bater com o `valor` da Jornada (mesma régua, mesma lente) — o spec confere.
RSpec.describe Crm::Acquisition::Origin do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:google) { create(:inbox, account: account, name: 'Caixa Google') }
  let(:insta) { create(:inbox, account: account, name: 'Caixa Instagram') }
  let!(:pipeline) do
    Crm::Pipeline.create!(account: account, name: 'CEVICO', position: 0).tap do |p|
      ['Novos Contatos', 'Envio de Orçamento', 'Agendamento de Consulta', 'Cirurgia Realizada'].each_with_index do |name, i|
        p.stages.create!(name: name, color: '#000', position: i)
      end
    end
  end
  let(:now) { ActiveSupport::TimeZone['America/Sao_Paulo'].now }
  let(:since) { (now - 6.days).beginning_of_day }
  let(:until_at) { now.end_of_day }
  let(:compare) { Crm::PeriodComparison.new(since, until_at) }

  before do
    travel_to Time.current.in_time_zone('America/Sao_Paulo').change(hour: 12)
    Rails.cache.clear
    Current.reset
    CrmSetting.create!(account: account, agenda_config: {})

    # ESTA semana, uma pessoa por fonte; SEMANA PASSADA, o Fabio (sem rastro)
    ana = person('Ana', now, insta, 'meta_ads' => { 'source_id' => '111', 'captured_at' => now.iso8601 })
    bia = person('Bia', now - 1.day, google,
                 'page_ads' => { 'source' => 'google_ads', 'campaign' => 'lasik', 'captured_at' => (now - 1.day).iso8601 })
    person('Caio', now - 2.days, insta, 'page_ads' => { 'source' => 'social', 'captured_at' => (now - 2.days).iso8601 })
    person('Duda', now - 2.days, google, 'canal_origem' => { 'key' => 'google_busca' })
    person('Edu', now - 3.days, google)
    fabio = person('Fabio', now - 9.days, google)
    enter(ana, 'Agendamento de Consulta', now)
    enter(bia, 'Agendamento de Consulta', now - 1.day)
    enter(fabio, 'Agendamento de Consulta', now - 9.days)
    task(contact: ana, due_at: now - 1.hour, confirmed_at: now - 3.hours, attendance: 'attended', surgery_indication: 'indicated')
    task(contact: bia, due_at: now - 1.day, attendance: 'missed')
    Rails.cache.clear
  end

  after { Current.reset }

  def person(name, arrived, inbox, attrs = {})
    create(:contact, account: account, name: name, created_at: arrived, additional_attributes: attrs).tap do |c|
      create(:conversation, account: account, inbox: inbox, contact: c, created_at: arrived)
    end
  end

  def enter(contact, stage_name, moment)
    stage = pipeline.stages.find_by(name: stage_name)
    card = Crm::Contact.find_by(contact: contact, pipeline: pipeline) ||
           Crm::Contact.new(contact: contact, pipeline: pipeline, stage: stage).tap { |c| c.save!(validate: false) }
    Crm::StageLog.where(crm_contact_id: card.id, stage_id: stage.id).delete_all # o card novo já loga a entrada "agora"
    Crm::StageLog.create!(crm_contact_id: card.id, stage_id: stage.id, stage_name: stage.name, event_type: 'entered', entered_at: moment)
  end

  def task(attrs = {})
    Task.create!({ account: account, creator: user, title: 'Consulta: Paciente', task_type: 'consulta' }.merge(attrs))
  end

  def origin
    described_class.new(account: account, since: since, until_at: until_at, compare: compare).call
  end

  def fontes(etapa)
    etapa[:fontes].transform_values { |v| [v[:valor], v[:anterior]] }
  end

  it 'divide cada etapa pelas 6 fontes, com a base de comparação', :aggregate_failures do
    payload = origin

    expect(payload[:fontes].pluck(:key)).to eq(%w[google_ads meta_ads instagram_organico google_organico parceiros outros])
    expect(payload[:fontes].last).to eq(key: 'outros', label: 'Sem origem')
    expect(payload[:etapas].keys).to eq(Crm::Acquisition::People::KEYS)
    expect(payload[:etapas]['chegaram']).to include(total: 5, anterior: 1)
    expect(fontes(payload[:etapas]['chegaram'])).to eq('google_ads' => [1, 0], 'meta_ads' => [1, 0], 'instagram_organico' => [1, 0],
                                                       'google_organico' => [1, 0], 'parceiros' => [0, 0], 'outros' => [1, 1])
    expect(fontes(payload[:etapas]['agendaram'])).to include('meta_ads' => [1, 0], 'google_ads' => [1, 0], 'outros' => [0, 1])
    expect(fontes(payload[:etapas]['faltaram'])).to include('google_ads' => [1, 0], 'meta_ads' => [0, 0])
    expect(fontes(payload[:etapas]['compareceram_av'])).to include('meta_ads' => [1, 0], 'google_ads' => [0, 0])
  end

  # 🧭 item 451: quem fica sem origem aparece com o MOTIVO
  it 'traz o motivo de quem ficou sem origem e as etapas novas da turma', :aggregate_failures do
    etapas = origin[:etapas]

    # Edu: conversa na Caixa Google sem mensagem nenhuma → "escreveu sem nenhuma pista"
    expect(etapas['chegaram'][:motivos]).to eq([{ key: 'sem_pista', label: 'Escreveu sem nenhuma pista', valor: 1 }])
    expect(etapas['agendaram'][:motivos]).to eq([])
    expect(etapas.keys).to include('indicacao_tm', 'fecharam_tm', 'operaram_tm', 'cirurgias_marcadas')
    expect(fontes(etapas['indicacao_tm'])).to include('meta_ads' => [1, 0]) # Ana: veio com indicação
  end

  it 'conta as caixas de entrada da 1ª conversa, da maior para a menor' do
    caixas = origin[:etapas]['chegaram'][:caixas]

    expect(caixas).to eq([{ key: google.id.to_s, label: 'Caixa Google', valor: 3, anterior: 1 },
                          { key: insta.id.to_s, label: 'Caixa Instagram', valor: 2, anterior: 0 }])
  end

  it 'passou de 8 caixas, o resto soma em "Outras caixas"', :aggregate_failures do
    10.times { |i| person("Extra #{i}", now - 1.hour, create(:inbox, account: account, name: "Google #{i}")) }

    caixas = origin[:etapas]['chegaram'][:caixas]

    expect(caixas.size).to eq(9)
    expect(caixas.last).to include(key: 'outras', label: 'Outras caixas')
    expect(caixas.sum { |c| c[:valor] }).to eq(15)
  end

  it 'o total de cada etapa bate com o valor da Jornada no mesmo período', :aggregate_failures do
    lens = Crm::SourceLens.for(account, Crm::Source::OWN_KEY)
    journey = Crm::JourneyService.new(account: account, since: since, until_at: until_at, lens: lens, compare: compare).call
    steps = (journey[:etapas] + journey[:desvios] + journey[:etapas_avaliacao] + journey[:etapas_turma]).index_by { |e| e[:key] }
    steps['cirurgias_marcadas'] = journey[:funil][:atividade][:cirurgias_marcadas]
    etapas = origin[:etapas]

    Crm::Acquisition::People::JOURNEY_KEYS.each do |mine, theirs|
      expect([etapas[mine][:total], etapas[mine][:anterior]]).to eq([steps[theirs][:valor], steps[theirs][:anterior]]), mine
    end
  end
end
