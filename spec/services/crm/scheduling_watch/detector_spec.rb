require 'rails_helper'

# 🔎 item 433: o detector do vigia do agendamento (regras puras, sem banco).
# As falas vêm dos casos reais de 16–29/11.
RSpec.describe Crm::SchedulingWatch::Detector do
  let(:now) { Time.zone.parse('2026-11-30 15:00:00') }
  let(:slot_taken) { Crm::ResponderAgentJob::SLOT_TAKEN_TEXT }
  let(:missing_slot) { Crm::ResponderAgentJob::MISSING_SLOT_TEXT }
  let(:offer) { 'Tenho segunda 30/11 às 08:00 ou terça 01/12 às 09:30 na Paulista. Qual prefere?' }

  # talk([[:paciente, 'oi', 180], [:ia, 'olá', 179]]) → minutos atrás
  def talk(lines)
    lines.each_with_index.map do |(from, text, minutes_ago), index|
      described_class::Msg.new(id: index + 1, from: from, text: text, at: now - minutes_ago.minutes)
    end
  end

  def detect(lines, pause: nil)
    described_class.new(messages: talk(lines), now: now, pause: pause).call
  end

  describe 'um caso por motivo' do
    it 'horário recusado pelo sistema: a IA mandou agendar, o sistema recusou e o paciente não respondeu', :aggregate_failures do
      found = detect([[:paciente, 'Quero agendar a avaliação', 200], [:ia, offer, 199],
                      [:paciente, 'Pode ser segunda às 08:00', 190], [:ia, slot_taken, 189]])
      expect(found).to include(motivo: 'horario_recusado', tipo: 'sistema', msg: 3)
      expect(found[:rotulo]).to eq('Horário recusado pelo sistema')
      expect(found[:desde]).to eq(now - 189.minutes)
    end

    it 'horário recusado também quando faltou dia/hora (texto fixo "Só me confirma o dia e a hora")' do
      found = detect([[:paciente, 'quero marcar consulta', 200], [:ia, offer, 199], [:paciente, 'sim', 190], [:ia, missing_slot, 189]])
      expect(found[:motivo]).to eq('horario_recusado')
    end

    it 'prometeu reservar e não gravou: "fica reservado" sem nota de agendamento', :aggregate_failures do
      found = detect([[:paciente, 'Tem horário segunda de manhã?', 300], [:ia, offer, 299], [:paciente, 'segunda 8h', 290],
                      [:ia, 'Perfeito! Fico com segunda 30/11 às 08:00 pra você. Qualquer coisa é só chamar.', 289]])
      expect(found).to include(motivo: 'reservou_sem_gravar', tipo: 'sistema')
      expect(found[:resumo]).to include('nada foi gravado na Agenda')
    end

    it 'prometeu reservar: continua valendo depois de o paciente agradecer' do
      found = detect([[:paciente, 'quero agendar', 300], [:ia, offer, 299], [:paciente, 'terça 9:30', 290],
                      [:ia, 'Combinado, deixo reservado terça às 09:30.', 289], [:paciente, 'Obrigada!', 280], [:ia, 'Por nada!', 279]])
      expect(found[:motivo]).to eq('reservou_sem_gravar')
    end

    it 'escolheu e ficou a um passo: respondeu sim e a IA perguntou de novo', :aggregate_failures do
      found = detect([[:paciente, 'Gostaria de agendar', 200], [:ia, offer, 199], [:paciente, 'Sim', 190], [:ia, '08:30, pode ser?', 189]])
      expect(found).to include(motivo: 'a_um_passo', tipo: 'sistema', msg: 3)
      expect(found[:resumo]).to include('08:30, pode ser?')
    end

    it 'a um passo: escolheu o horário e a IA pediu o nome completo' do
      found = detect([[:paciente, 'quero marcar terça às 9h30', 200], [:ia, 'Ótimo! Me passa o nome completo?', 199]])
      expect(found[:motivo]).to eq('a_um_passo')
    end

    it 'sem resposta: o paciente ficou com a última palavra', :aggregate_failures do
      found = detect([[:paciente, 'Gostaria de agendar a consulta de avaliação, fico no aguardo dos dias e horários', 90]])
      expect(found).to include(motivo: 'sem_resposta', tipo: 'sistema', msg: 1)
      expect(found[:desde]).to eq(now - 90.minutes)
    end

    it 'sem resposta com a IA pausada na conversa: precisa de gente' do
      found = detect([[:paciente, 'quero agendar para essa semana', 90]], pause: 'botao')
      expect(found).to include(motivo: 'sem_resposta', tipo: 'equipe')
    end

    it 'sem resposta: a IA pediu atendimento humano, se calou e ninguém assumiu (feriado de 20/11)', :aggregate_failures do
      found = detect([[:paciente, 'Quero agendar, tem vaga amanhã?', 300], [:ia, 'Vou verificar com a equipe e já te retorno.', 299],
                      [:nota_humano, '🙋 Atendente de Agendamento pediu ATENDIMENTO HUMANO nesta conversa', 299]])
      expect(found).to include(motivo: 'sem_resposta', tipo: 'equipe')
      expect(found[:resumo]).to include('ninguém da equipe assumiu')
    end

    it 'dia/horário/unidade negados: "Tatuapé sem vaga" e o paciente sumiu', :aggregate_failures do
      found = detect([[:paciente, 'Quero marcar no Tatuapé essa semana', 200],
                      [:ia, 'Essa semana o Tatuapé está sem vaga. Na Paulista tenho segunda às 08:00.', 199]])
      expect(found).to include(motivo: 'negado', tipo: 'equipe')
    end

    it 'negado: "janeiro ainda não abriu" e o paciente desistiu' do
      found = detect([[:paciente, 'quero agendar para janeiro', 200], [:ia, 'A agenda de janeiro ainda não abriu.', 199],
                      [:paciente, 'Ah, então deixa', 190]])
      expect(found).to include(motivo: 'negado', tipo: 'equipe')
    end

    it 'pedido que a clínica não atende: sábado', :aggregate_failures do
      found = detect([[:paciente, 'Vocês atendem no sábado? Quero marcar', 200], [:ia, 'Aos sábados não há atendimento.', 199]])
      expect(found).to include(motivo: 'nao_atende', tipo: 'equipe')
      expect(found[:rotulo]).to eq('Pedido que a clínica não atende')
    end

    it 'pedido que a clínica não atende: depois das 18h e recesso' do
      late = detect([[:paciente, 'só consigo depois das 18h, tem horário?', 200], [:ia, 'Nesse horário não temos atendimento.', 199]])
      recess = detect([[:paciente, 'tem vaga dia 22/12?', 200], [:ia, 'Nessa data estaremos em recesso, não há atendimento.', 199]])
      expect([late[:motivo], recess[:motivo]]).to eq(%w[nao_atende nao_atende])
    end
  end

  describe 'quem NÃO entra' do
    it 'só perguntou preço (sem sinal de querer marcar)' do
      expect(detect([[:paciente, 'Qual o valor da consulta?', 200], [:ia, 'A avaliação custa R$ 150.', 199]])).to be_nil
      expect(detect([[:paciente, 'Qual o valor da consulta?', 200]])).to be_nil
    end

    it 'disse que não quer' do
      expect(detect([[:paciente, 'quero agendar', 300], [:ia, offer, 299], [:paciente, 'Não quero mais, obrigado', 200]])).to be_nil
      expect(detect([[:paciente, 'quero agendar', 300], [:ia, offer, 299], [:paciente, 'sim', 290], [:ia, '08:30, pode ser?', 289],
                     [:paciente, 'não tenho interesse', 280], [:ia, 'Tudo bem!', 279]])).to be_nil
    end

    it 'adiou ("vou pensar", "depois eu vejo")' do
      expect(detect([[:paciente, 'quero agendar', 300], [:ia, offer, 299], [:paciente, 'vou pensar e te aviso depois', 200]])).to be_nil
      expect(detect([[:paciente, 'quero agendar', 300], [:ia, offer, 299], [:paciente, 'amanhã eu vejo e te falo', 200],
                     [:ia, 'Combinado!', 199]])).to be_nil
    end

    it 'a IA ofereceu horário e o paciente não escolheu (isso é do robô de follow-up)' do
      expect(detect([[:paciente, 'quero agendar', 300], [:ia, offer, 299]])).to be_nil
    end

    it 'alguém da equipe falou por último ou depois do problema' do
      expect(detect([[:paciente, 'quero agendar', 300], [:ia, slot_taken, 299], [:equipe, 'Oi, aqui é a Vaneide', 200]])).to be_nil
      expect(detect([[:paciente, 'quero agendar', 300], [:ia, 'Fica reservado segunda às 08:00.', 299],
                     [:equipe, 'Oi, aqui é a Vaneide, marquei pra você', 250], [:paciente, 'obrigada', 240]])).to be_nil
    end

    it 'conversa ainda quente: a IA falou há menos de 45 min, o paciente há menos de 30' do
      expect(detect([[:paciente, 'quero agendar', 50], [:ia, offer, 49], [:paciente, 'segunda 8h', 41], [:ia, slot_taken, 40]])).to be_nil
      expect(detect([[:paciente, 'quero agendar a avaliação', 20]])).to be_nil
    end

    it '"deu certo" com a nota de agendamento logo antes é promessa cumprida' do
      expect(detect([[:paciente, 'quero agendar', 300], [:ia, offer, 299], [:paciente, 'segunda 8h', 290],
                     [:nota_agendou, '📅 Atendente de Agendamento agendou: Ana — 30/11/2026 às 08:00', 289],
                     [:ia, 'Deu certo! Sua consulta ficou agendada para segunda às 08:00.', 289]])).to be_nil
    end

    it 'texto fixo "assim já deixo reservado" e pergunta "posso deixar reservado?" não são promessa' do
      expect(detect([[:paciente, 'oi, bom dia', 300], [:ia, 'Posso deixar reservado um horário pra você?', 299]])).to be_nil
    end

    it 'agradecimento com a última palavra não é pedido sem resposta' do
      expect(detect([[:paciente, 'quero agendar', 300], [:ia, 'Me chama quando quiser ver os horários.', 299],
                     [:paciente, 'Ok, obrigada', 200]])).to be_nil
    end

    it 'sem nenhuma fala do paciente' do
      expect(detect([[:ia, slot_taken, 200]])).to be_nil
    end
  end

  it '"ok" depois de uma oferta da IA é escolha sem resposta, não despedida' do
    found = detect([[:paciente, 'quero marcar', 300], [:ia, 'Posso marcar segunda 30/11 às 08:00?', 299], [:paciente, 'ok', 200]])
    expect(found).to include(motivo: 'sem_resposta', tipo: 'sistema')
  end

  it 'horário recusado e o paciente desistiu: vai para a equipe (a IA não cutuca quem disse "deixa")' do
    found = detect([[:paciente, 'quero agendar segunda 8h', 300], [:ia, slot_taken, 299], [:paciente, 'então deixa pra lá', 200]])
    expect(found).to include(motivo: 'horario_recusado', tipo: 'equipe')
  end

  it 'lembrete, follow-up e modelo (quem monta a linha do tempo já tira) não mudam quem falou por último' do
    found = detect([[:paciente, 'quero agendar', 300], [:ia, offer, 299], [:paciente, 'segunda 8h', 290], [:ia, slot_taken, 289],
                    [:sistema, 'Oi! Ainda quer agendar?', 100]])
    expect(found[:motivo]).to eq('horario_recusado')
  end

  # 📌 item 434: os falsos positivos provados em 30/11 (58 casos, cerca de um quarto errado)
  describe 'refino das regras (item 434)' do
    it '"se quiser, já deixo reservado" e "…, pode ser?" são oferta, não reserva feita', :aggregate_failures do
      conditional = detect([[:paciente, 'Qual o valor da avaliação?', 300],
                            [:ia, 'É R$ 150. Tenho segunda 30/11 às 08:30 na Paulista. Se quiser, já deixo reservado pra você.', 299]])
      expect(conditional&.dig(:motivo)).not_to eq('reservou_sem_gravar')

      question = detect([[:paciente, 'Tem horário segunda de manhã?', 300], [:ia, offer, 299], [:paciente, 'sim', 290],
                         [:ia, 'Então fico com segunda 30/11 às 08:00. Pode ser?', 289]])
      expect(question[:motivo]).to eq('a_um_passo')

      prefers = detect([[:paciente, 'quero agendar', 300], [:ia, 'Posso deixar reservado segunda às 08:00. Prefere assim?', 299]])
      expect(prefers&.dig(:motivo)).not_to eq('reservou_sem_gravar')
    end

    it 'negativa e adiamento não são "a um passo"', :aggregate_failures do
      ['Não será possível segunda às 08:00', 'Ela não quer marcar segunda às 08:00', 'Segunda 8h ainda não dá',
       'Sobre segunda às 08:00, amanhã eu respondo'].each do |text|
        found = detect([[:paciente, 'Quero agendar', 300], [:ia, offer, 299], [:paciente, text, 290],
                        [:ia, 'Sem problemas! Qualquer coisa é só me chamar.', 289]])
        expect(found).to be_nil, "virou caso: #{text}"
      end
    end

    it '"ok", "obrigado" e "eu que agradeço" não são paciente sem resposta', :aggregate_failures do
      ['Ok', 'Obrigada', 'Eu que agradeço', 'Obrigado pela atenção'].each do |text|
        found = detect([[:paciente, 'Quero agendar', 300], [:ia, 'Fico à disposição, tudo bem?', 299], [:paciente, text, 290]])
        expect(found).to be_nil, "virou caso: #{text}"
      end
      # agradecer depois de uma oferta de horário é despedida; "ok" depois da oferta ainda é resposta
      expect(detect([[:paciente, 'Quero agendar', 300], [:ia, offer, 299], [:paciente, 'Obrigada', 290]])).to be_nil
      expect(detect([[:paciente, 'Quero agendar', 300], [:ia, offer, 299], [:paciente, 'Ok', 290]])).to include(motivo: 'sem_resposta')
    end

    it '"quero atendimento humano" é caso da equipe', :aggregate_failures do
      waiting = detect([[:paciente, 'Quero agendar', 300], [:ia, offer, 299], [:paciente, 'Quero atendimento humano', 290]])
      expect(waiting).to include(motivo: 'pediu_humano', tipo: 'equipe')
      expect(waiting[:rotulo]).to eq('Pediu para falar com uma pessoa')
      answered = detect([[:paciente, 'Quero falar com uma atendente segunda às 08:00', 290], [:ia, 'Claro, já aviso a equipe.', 289]])
      expect(answered).to include(motivo: 'pediu_humano', tipo: 'equipe')
      seen = detect([[:paciente, 'Quero atendimento humano', 290], [:equipe, 'Oi, sou a Vaneide!', 280]])
      expect(seen).to be_nil
    end
  end
end
