import {
  CORES_MOTIVOS,
  ELOGIOS,
  MOTIVOS_P3,
  ORDEM_TOQUE,
  ORIENTACAO_TEMP,
  SUGESTOES_P3,
  TEMP_INFO,
  contarTemperaturas,
  dicaCurta,
  dicaPara,
  elogioDoDia,
  fatiasDosMotivos,
  ordenarPorTemperatura,
  primeiroNome,
  progressoDoDia,
  quemResolve,
  rotuloCurto,
  sugestaoPara,
  temperaturaDe,
  acessoDoPainel,
} from '../cevicoPainel3';

const NOW = new Date('2026-11-30T15:00:00');
const horasAtras = h => new Date(NOW.getTime() - h * 3600000).toISOString();
const linha = (motivo, horas, extra = {}) => ({
  conversation_id: Math.round(horas * 100),
  motivo,
  desde: horasAtras(horas),
  status: 'aberto',
  ...extra,
});
const temp = (motivo, horas, extra) =>
  temperaturaDe(linha(motivo, horas, extra), NOW);

const URGENTES = [
  'reservou_sem_gravar',
  'a_um_passo',
  'agendar_agora',
  'horario_recusado',
  'pediu_humano',
];

describe('cevicoPainel3', () => {
  describe('temperaturaDe', () => {
    it('usa a temperatura do servidor quando ela vem', () => {
      expect(temp('sem_resposta', 100, { temperatura: 'quente' })).toBe(
        'quente'
      );
    });

    it('ignora valor desconhecido do servidor e cai na regra', () => {
      expect(temp('sem_resposta', 1, { temperatura: 'fervendo' })).toBe(
        'quente'
      );
    });

    it('quem estava a um passo: quente < 24 h, morno < 72 h', () => {
      URGENTES.forEach(motivo => {
        expect(temp(motivo, 23.9)).toBe('quente');
        expect(temp(motivo, 24)).toBe('morno');
        expect(temp(motivo, 71.9)).toBe('morno');
        expect(temp(motivo, 72)).toBe('frio');
      });
    });

    it('sem resposta: quente < 6 h, morno < 48 h', () => {
      expect(temp('sem_resposta', 5.9)).toBe('quente');
      expect(temp('sem_resposta', 6)).toBe('morno');
      expect(temp('sem_resposta', 47.9)).toBe('morno');
      expect(temp('sem_resposta', 48)).toBe('frio');
    });

    it('outros motivos nunca são quentes: morno < 48 h, depois frio', () => {
      expect(temp('retomar', 0.1)).toBe('morno');
      expect(temp('negado', 47.9)).toBe('morno');
      expect(temp('negado', 48)).toBe('frio');
      expect(temp(undefined, 1)).toBe('morno');
    });

    it('sem `desde` usa `detectado_at`; sem data nenhuma é frio', () => {
      const soDetectado = { motivo: 'a_um_passo', detectado_at: horasAtras(2) };
      expect(temperaturaDe(soDetectado, NOW)).toBe('quente');
      expect(temperaturaDe({ motivo: 'a_um_passo' }, NOW)).toBe('frio');
    });
  });

  it('ordena do mais quente ao mais frio; empatados, quem espera mais', () => {
    const rows = [
      linha('retomar', 10),
      linha('a_um_passo', 2),
      linha('negado', 100),
      linha('a_um_passo', 20),
      linha('sem_resposta', 30),
    ];
    const ordenadas = ordenarPorTemperatura(rows, NOW);
    expect(ordenadas.map(r => [r.motivo, temperaturaDe(r, NOW)])).toEqual([
      ['a_um_passo', 'quente'],
      ['a_um_passo', 'quente'],
      ['sem_resposta', 'morno'],
      ['retomar', 'morno'],
      ['negado', 'frio'],
    ]);
    expect(ordenadas[0].desde).toBe(horasAtras(20));
    // não mexe na lista original
    expect(rows[0].motivo).toBe('retomar');
  });

  it('conta as temperaturas', () => {
    const rows = [
      linha('a_um_passo', 1),
      linha('a_um_passo', 30),
      linha('retomar', 100),
    ];
    expect(contarTemperaturas(rows, NOW)).toEqual({
      quente: 1,
      morno: 1,
      frio: 1,
    });
    expect(contarTemperaturas([], NOW)).toEqual({
      quente: 0,
      morno: 0,
      frio: 0,
    });
  });

  it('rótulo curto de até três palavras; motivo novo usa o do servidor', () => {
    Object.values(MOTIVOS_P3).forEach(rotulo => {
      expect(rotulo.split(' ').length).toBeLessThanOrEqual(3);
    });
    expect(rotuloCurto({ motivo: 'reservou_sem_gravar' })).toBe('Falta gravar');
    expect(rotuloCurto({ motivo: 'novo', rotulo: 'Algo novo' })).toBe(
      'Algo novo'
    );
    expect(rotuloCurto({})).toBe('Em aberto');
  });

  it('quem resolve: gente quando é da equipe ou precisa de gente', () => {
    expect(quemResolve({ tipo: 'equipe' })).toBe('gente');
    expect(quemResolve({ tipo: 'sistema', precisa_gente: true })).toBe('gente');
    expect(quemResolve({ tipo: 'sistema', precisa_gente: false })).toBe('ia');
  });

  describe('sugestaoPara', () => {
    it('troca [nome] e [atendente] pelos primeiros nomes', () => {
      const row = { motivo: 'pediu_humano', name: 'maria da silva' };
      expect(sugestaoPara(row, 'Vaneide Souza')).toBe(
        'Oi, Maria! Aqui é Vaneide, da CEVICO. Estou com a sua conversa. Como posso te ajudar?'
      );
    });

    it('sem nome de verdade, tira o nome sem sobrar vírgula', () => {
      expect(sugestaoPara({ motivo: 'negado', name: 'Paciente' })).toBe(
        'Oi! Revi a agenda e consigo te oferecer outras opções. Quer que eu mande?'
      );
      expect(
        sugestaoPara({ motivo: 'negado', name: '+55 11 99999-0000' })
      ).toMatch(/^Oi! /);
    });

    it('motivo sem texto próprio usa o padrão; todo texto tem [nome]', () => {
      expect(sugestaoPara({ motivo: 'xyz', name: 'Ana' })).toBe(
        SUGESTOES_P3.padrao.replace('[nome]', 'Ana')
      );
      Object.values(SUGESTOES_P3).forEach(texto => {
        expect(texto).toContain('[nome]');
      });
    });
  });

  it('primeiro nome sem símbolos e com a primeira letra maiúscula', () => {
    expect(primeiroNome('JOÃO PEDRO')).toBe('João');
    expect(primeiroNome('😀 ana')).toBe('Ana');
    expect(primeiroNome('')).toBe('');
  });

  it('dica: uma frase por motivo, com padrão', () => {
    expect(dicaPara({ motivo: 'a_um_passo' })).toMatch(/confirme/);
    expect(dicaPara({ motivo: 'xyz' })).toBe(dicaPara({}));
  });

  describe('elogioDoDia', () => {
    it('tem pelo menos 14 pares, sem travessão', () => {
      expect(ELOGIOS.length).toBeGreaterThanOrEqual(14);
      ELOGIOS.forEach(({ linha1, linha2 }) => {
        expect(linha1).toContain('{nome}');
        expect(`${linha1}${linha2}`).not.toMatch(/[—–]/);
      });
    });

    it('é o mesmo o dia inteiro e muda no dia seguinte', () => {
      const manha = elogioDoDia('Vaneide', new Date('2026-11-30T08:00:00'));
      const noite = elogioDoDia('Vaneide', new Date('2026-11-30T22:00:00'));
      const amanha = elogioDoDia('Vaneide', new Date('2026-12-01T08:00:00'));
      expect(noite).toEqual(manha);
      expect(amanha).not.toEqual(manha);
      expect(manha.linha1).toContain('Vaneide');
    });

    it('sem nome, a frase fica inteira e começa com maiúscula', () => {
      for (let d = 0; d < ELOGIOS.length; d += 1) {
        const { linha1 } = elogioDoDia('', new Date(2026, 0, 1 + d));
        expect(linha1).not.toMatch(/\{nome\}|^,|,\s*\.$/);
        expect(linha1.charAt(0)).toBe(linha1.charAt(0).toUpperCase());
      }
    });
  });

  describe('progressoDoDia', () => {
    it('resolvidos hoje ÷ (resolvidos hoje + quentes em aberto)', () => {
      const rows = [
        linha('a_um_passo', 1), // quente em aberto
        linha('a_um_passo', 2), // quente em aberto
        linha('retomar', 3), // morno: não entra
        linha('a_um_passo', 1, { status: 'visto', visto_at: horasAtras(0.5) }),
        linha('sem_resposta', 3, {
          status: 'agendou',
          visto_at: horasAtras(1),
        }),
        linha('sem_resposta', 3, {
          status: 'agendou',
          fechado_at: horasAtras(1),
        }),
        // visto ontem: não conta
        linha('sem_resposta', 40, {
          status: 'visto',
          visto_at: horasAtras(30),
        }),
        linha('sem_resposta', 3, {
          status: 'expirado',
          fechado_at: horasAtras(1),
        }),
        // fechado sem data: não conta
        linha('sem_resposta', 3, { status: 'resolvido' }),
      ];
      const p = progressoDoDia(rows, NOW);
      expect(p.feitos).toBe(3);
      expect(p.faltam).toBe(2);
      expect(p.pct).toBe(60);
    });

    it('geral: feitos hoje ÷ (feitos hoje + TODOS em aberto)', () => {
      const rows = [
        linha('a_um_passo', 1), // quente em aberto
        linha('retomar', 3), // morno em aberto
        linha('negado', 100), // frio em aberto
        linha('negado', 100), // frio em aberto
        linha('a_um_passo', 1, { status: 'visto', visto_at: horasAtras(0.5) }),
        linha('sem_resposta', 30, {
          status: 'agendou',
          fechado_at: horasAtras(1),
        }),
        // visto ontem: nem feito nem em aberto
        linha('sem_resposta', 40, {
          status: 'visto',
          visto_at: horasAtras(30),
        }),
      ];
      expect(progressoDoDia(rows, NOW).total).toEqual({
        feitos: 2,
        faltam: 4,
        pct: 33,
      });
    });

    it('por temperatura: cada caso conta na temperatura que tem agora', () => {
      const rows = [
        linha('a_um_passo', 1),
        linha('a_um_passo', 2, { status: 'visto', visto_at: horasAtras(1) }),
        linha('retomar', 3),
        linha('retomar', 5),
        linha('sem_resposta', 30, {
          status: 'resolvido',
          fechado_at: horasAtras(2),
        }),
        linha('negado', 100, { status: 'visto', visto_at: horasAtras(3) }),
      ];
      const { porTemp, total, feitos } = progressoDoDia(rows, NOW);
      expect(porTemp).toEqual({
        quente: { feitos: 1, faltam: 1, pct: 50 },
        morno: { feitos: 1, faltam: 2, pct: 33 },
        frio: { feitos: 1, faltam: 0, pct: 100 },
      });
      // a soma das temperaturas bate com o geral
      expect(total).toEqual({ feitos: 3, faltam: 3, pct: 50 });
      expect(feitos).toBe(total.feitos);
    });

    it('tudo feito: 100% no geral e nas temperaturas com caso', () => {
      const rows = [
        linha('a_um_passo', 1, { status: 'visto', visto_at: horasAtras(0.5) }),
        linha('retomar', 3, { status: 'visto', visto_at: horasAtras(1) }),
      ];
      const p = progressoDoDia(rows, NOW);
      expect(p.total).toEqual({ feitos: 2, faltam: 0, pct: 100 });
      expect(p.porTemp.quente.pct).toBe(100);
      expect(p.porTemp.morno.pct).toBe(100);
      expect(p.porTemp.frio).toEqual({ feitos: 0, faltam: 0, pct: 0 });
    });

    it('tudo zerado: só casos de ontem ou descartados', () => {
      const rows = [
        linha('sem_resposta', 40, {
          status: 'visto',
          visto_at: horasAtras(30),
        }),
        linha('a_um_passo', 1, { status: 'descartado' }),
      ];
      const p = progressoDoDia(rows, NOW);
      expect(p.total).toEqual({ feitos: 0, faltam: 0, pct: 0 });
      expect(p.pct).toBe(0);
    });

    it('nenhum caso: zero, sem dividir por zero', () => {
      const zero = { feitos: 0, faltam: 0, pct: 0 };
      [[], null, undefined].forEach(vazio => {
        expect(progressoDoDia(vazio, NOW)).toEqual({
          ...zero,
          total: zero,
          porTemp: { quente: zero, morno: zero, frio: zero },
        });
      });
    });
  });

  it('dica curta: até 8 palavras inteira; mais que isso, só a ação', () => {
    expect(dicaCurta({ motivo: 'a_um_passo' })).toBe(
      dicaPara({ motivo: 'a_um_passo' })
    );
    expect(dicaCurta({ motivo: 'sem_resposta' })).toBe(
      'Peça desculpas e ofereça um dia.'
    );
    Object.keys(MOTIVOS_P3).forEach(motivo => {
      expect(dicaCurta({ motivo }).split(/\s+/).length).toBeLessThanOrEqual(8);
    });
  });

  // 💎 item 442: "valeria mais a pena chamar de oportunidade"
  it('a chave quente aparece como Oportunidade, com joia e sem chama', () => {
    expect(TEMP_INFO.quente).toMatchObject({
      rotulo: 'Oportunidade',
      plural: 'Oportunidades',
      icone: 'i-lucide-gem',
      classe: 'p3-quente',
      vazio: 'Nenhuma oportunidade aqui.',
    });
    expect(ORDEM_TOQUE.quente.titulo).toBe('Oportunidades primeiro');
    Object.values(TEMP_INFO).forEach(info => {
      expect(info.icone).not.toBe('i-lucide-flame');
      expect(`${info.rotulo} ${info.plural} ${info.vazio}`).not.toMatch(
        /quente/i
      );
    });
  });

  it('ordem de toque: quente 1º, morno 2º, frio 3º, título de até 4 palavras', () => {
    expect(['quente', 'morno', 'frio'].map(t => ORDEM_TOQUE[t].ordem)).toEqual([
      1, 2, 3,
    ]);
    Object.values(ORDEM_TOQUE).forEach(o => {
      expect(o.titulo.split(' ').length).toBeLessThanOrEqual(4);
    });
  });

  it('o que cada pessoa vê: os nós inicio.indicadores e cifrao decidem', () => {
    const simples = { completo: false, cifrao: false };
    expect(acessoDoPainel()).toEqual(simples);
    expect(acessoDoPainel({ indicadores: true })).toEqual({
      completo: true,
      cifrao: false,
    });
    expect(acessoDoPainel({ cifrao: true })).toEqual({
      completo: false,
      cifrao: true,
    });
    expect(acessoDoPainel({ indicadores: true, cifrao: true })).toEqual({
      completo: true,
      cifrao: true,
    });
    // o administrador vê tudo e pode simular a equipe
    expect(acessoDoPainel({ ehAdmin: true })).toEqual({
      completo: true,
      cifrao: true,
    });
    expect(acessoDoPainel({ ehAdmin: true, verComoEquipe: true })).toEqual(
      simples
    );
    // a chavinha só vale para o administrador
    expect(
      acessoDoPainel({ indicadores: true, cifrao: true, verComoEquipe: true })
    ).toEqual({ completo: true, cifrao: true });
  });

  it('orientação por temperatura: uma linha curta para cada uma', () => {
    ['quente', 'morno', 'frio'].forEach(t => {
      expect(ORIENTACAO_TEMP[t].split(' ').length).toBeLessThanOrEqual(8);
      expect(ORIENTACAO_TEMP[t]).not.toMatch(/[—–]/);
    });
  });

  describe('fatiasDosMotivos', () => {
    const m = (label, n) => ({ label, values: [n] });

    it('mesmo motivo = mesma cor, em qualquer ordem', () => {
      const a = fatiasDosMotivos([m('A um passo', 3), m('Sem resposta', 1)]);
      const b = fatiasDosMotivos([m('Sem resposta', 5), m('A um passo', 1)]);
      const corDe = (fatias, label) =>
        fatias.find(f => f.label === label).color;
      expect(corDe(a, 'A um passo')).toBe(corDe(b, 'A um passo'));
      expect(corDe(a, 'Sem resposta')).toBe(corDe(b, 'Sem resposta'));
      // quem divide o tom não tira a cor do dono, mesmo sendo maior
      const c = fatiasDosMotivos([
        m('Pediu uma pessoa', 9),
        m('Falta gravar', 1),
      ]);
      const d = fatiasDosMotivos([m('Falta gravar', 1)]);
      expect(corDe(c, 'Falta gravar')).toBe(corDe(d, 'Falta gravar'));
      expect(corDe(c, 'Pediu uma pessoa')).not.toBe(corDe(c, 'Falta gravar'));
    });

    it('cores sem repetir no mesmo gráfico e só da paleta', () => {
      const todos = Object.values(MOTIVOS_P3).map((label, i) =>
        m(label, i + 1)
      );
      const fatias = fatiasDosMotivos(todos, 9);
      const cores = fatias.filter(f => f.key !== 'outros').map(f => f.color);
      expect(new Set(cores).size).toBe(cores.length);
      cores.forEach(cor => expect(CORES_MOTIVOS).toContain(cor));
    });

    it('mais de 6: 5 maiores + "Outros" com a soma do resto', () => {
      const lista = [1, 2, 3, 4, 5, 6, 7].map(n => m(`M${n}`, n));
      const fatias = fatiasDosMotivos(lista);
      expect(fatias).toHaveLength(6);
      expect(fatias.map(f => f.value)).toEqual([7, 6, 5, 4, 3, 3]);
      expect(fatias[5].label).toBe('Outros');
    });

    it('sem motivos ou só zeros: nenhuma fatia', () => {
      expect(fatiasDosMotivos([])).toEqual([]);
      expect(fatiasDosMotivos([m('A um passo', 0)])).toEqual([]);
    });
  });
});
