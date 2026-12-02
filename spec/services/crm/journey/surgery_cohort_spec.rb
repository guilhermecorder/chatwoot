require 'rails_helper'

# 🩺 item 451 (02/12) — a TURMA da cirurgia: das avaliações realizadas no período,
# quem teve indicação, fechou e operou — mesmo DEPOIS do período. Sempre aninhado:
# operaram ⊂ fecharam ⊂ indicação ⊂ consultas. A atividade do período (cirurgias,
# cirurgias marcadas) segue à parte e pode ser de outra turma.
RSpec.describe Crm::Journey::SurgeryCohort do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let!(:pipeline) do
    Crm::Pipeline.create!(account: account, name: 'CEVICO', position: 0).tap do |p|
      ['Novos Contatos', 'Indicação de Cirurgia', 'Sem Indicação de Cirurgia', 'Cirurgia Agendada', 'Cirurgia Realizada'].each_with_index do |name, i|
        p.stages.create!(name: name, color: '#000', position: i)
      end
    end
  end
  let(:now) { ActiveSupport::TimeZone['America/Sao_Paulo'].now }
  # o período acabou ONTEM: o que acontece hoje é "depois do período"
  let(:since) { (now - 6.days).beginning_of_day }
  let(:until_at) { (now - 1.day).end_of_day }
  let(:service) { Crm::JourneyService.new(account: account, since: since, until_at: until_at) }
  let(:people) { {} }

  before do
    travel_to Time.current.in_time_zone('America/Sao_Paulo').change(hour: 12)
    Rails.cache.clear
    Current.reset
    CrmSetting.create!(account: account, agenda_config: {})

    # Ana: avaliação com indicação e cirurgia marcada ontem → fechou
    people[:ana] = evaluation('Ana', now - 3.days, surgery_indication: 'indicated')
    task(contact: people[:ana], task_type: 'cirurgia', title: 'Cirurgia: Ana', due_at: now + 7.days, created_at: now - 1.day)
    # Bia: avaliação há 2 dias e operou HOJE (depois do período) → conta na turma
    people[:bia] = evaluation('Bia', now - 2.days)
    enter(people[:bia], 'Cirurgia Realizada', now)
    # Caio: veio, o médico não marcou nada → sem registro
    people[:caio] = evaluation('Caio', now - 4.days)
    # Duda: coluna "Sem indicação de cirurgia" (não confunde com a de indicação)
    people[:duda] = evaluation('Duda', now - 4.days)
    enter(people[:duda], 'Sem Indicação de Cirurgia', now - 3.days)
    # Gil: entrou na coluna de indicação depois da avaliação
    people[:gil] = evaluation('Gil', now - 5.days)
    enter(people[:gil], 'Indicação de Cirurgia', now - 4.days)
    # Hugo: operou um olho há 30 dias; a cirurgia velha não conta para a avaliação nova
    people[:hugo] = evaluation('Hugo', now - 2.days)
    task(contact: people[:hugo], task_type: 'cirurgia', title: 'Cirurgia: Hugo', due_at: now - 30.days, created_at: now - 31.days,
         attendance: 'attended')
    # Edu: consultou ANTES do período e operou no período → fora da turma, dentro da atividade
    people[:edu] = evaluation('Edu', now - 20.days, surgery_indication: 'indicated')
    task(contact: people[:edu], task_type: 'cirurgia', title: 'Cirurgia: Edu', due_at: now - 2.days, created_at: now - 2.days)
    enter(people[:edu], 'Cirurgia Realizada', now - 2.days)
    # Fabio: faltou → não é da turma
    people[:fabio] = person('Fabio')
    task(contact: people[:fabio], due_at: now - 3.days, attendance: 'missed', surgery_indication: 'indicated')
  end

  after { Current.reset }

  def person(name)
    create(:contact, account: account, name: name, created_at: now - 40.days)
  end

  def evaluation(name, due_at, attrs = {})
    person(name).tap { |c| task({ contact: c, due_at: due_at, attendance: 'attended' }.merge(attrs)) }
  end

  def task(attrs = {})
    Task.create!({ account: account, creator: user, title: 'Consulta: Paciente', task_type: 'consulta' }.merge(attrs))
  end

  def enter(contact, stage_name, moment)
    stage = pipeline.stages.find_by(name: stage_name)
    card = Crm::Contact.find_by(contact: contact, pipeline: pipeline) ||
           Crm::Contact.new(contact: contact, pipeline: pipeline, stage: stage).tap { |c| c.save!(validate: false) }
    Crm::StageLog.where(crm_contact_id: card.id).delete_all # o card novo já loga a entrada "agora"
    Crm::StageLog.create!(crm_contact_id: card.id, stage_id: stage.id, stage_name: stage.name, event_type: 'entered', entered_at: moment)
  end

  def who(key)
    names = people.to_h { |name, contact| [contact.id, name] }
    service.events(key).map { |id, _| names[id] }.sort
  end

  it 'monta a turma aninhada: operaram ⊂ fecharam ⊂ indicação ⊂ consultas', :aggregate_failures do
    expect(who('consultas_tm')).to eq(%i[ana bia caio duda gil hugo])
    expect(who('indicacao_tm')).to eq(%i[ana bia gil])
    expect(who('fecharam_tm')).to eq(%i[ana bia])
    expect(who('operaram_tm')).to eq(%i[bia]) # operou depois do período: conta
    expect(who('sem_indicacao_tm')).to eq(%i[duda])
    expect(who('operaram_tm') - who('fecharam_tm')).to be_empty
    expect(who('fecharam_tm') - who('indicacao_tm')).to be_empty
    expect(who('indicacao_tm') - who('consultas_tm')).to be_empty
    expect(who('consultas_tm')).to eq(who('compareceram_av'))
  end

  it 'quem consultou antes do período fica fora da turma, mas entra na atividade', :aggregate_failures do
    expect(who('consultas_tm')).not_to include(:edu)
    expect(who('operaram')).to eq(%i[edu])
    expect(who('cirurgias_marcadas')).to eq(%i[ana edu]) # a do Hugo foi criada há 31 dias
  end

  it 'a linha de cada avaliação vem na data da avaliação' do
    ana = service.events('fecharam_tm').find { |id, _| id == people[:ana].id }

    expect(ana.last).to be_within(1.second).of(now - 3.days)
  end

  it 'o bloco cirurgia do funil fecha com a turma e traz as conversões', :aggregate_failures do
    cirurgia = service.call[:funil][:cirurgia]

    expect(cirurgia).to include(consultas: 6, indicacao: 3, sem_indicacao: 1, sem_registro: 2, fecharam: 2, operaram: 1)
    expect(cirurgia[:taxas]).to eq(indicacao_por_consulta: 50.0, fechamento_por_indicacao: 66.7, fechamento_por_consulta: 33.3,
                                   cirurgia_por_fechamento: 50.0)
  end

  it 'turma vazia devolve listas vazias' do
    result = described_class.new(account: account, lens: Crm::SourceLens.for(account, nil), cohort: [], stages: {}).call

    expect(result).to eq(described_class::KEYS.index_with { [] })
  end
end
