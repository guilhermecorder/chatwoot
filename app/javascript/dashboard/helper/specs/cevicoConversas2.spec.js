import {
  ABAS,
  COR_EQUIPE,
  COR_IA,
  PERIODO_PADRAO,
  abaDaFila,
  atendentesTop,
  blocosIa,
  chaveDoFiltro,
  chaveDoPeriodo,
  combina,
  contatoDaLinha,
  diaCurto,
  diaMes,
  filtroDaAba,
  filtroDaFila,
  filtroDaLinha,
  filtroInicial,
  gruposDaEtapa,
  haQuanto,
  insightDoDia,
  lerPeriodoNumeros,
  listaDeTrabalho,
  mesmaLinha,
  metaDaLinha,
  numero,
  paramsDaFila,
  paramsDaIa,
  paramsDosNumeros,
  partesAtendimento,
  pctInteiro,
  proximaAberta,
  respostaDela,
  rotuloDoRecorte,
  semDadosIa,
  temRecorte,
  variacaoIa,
} from '../cevicoConversas2';

const NOW = new Date('2026-11-30T15:00:00');
const minutosAtras = m => new Date(NOW.getTime() - m * 60000).toISOString();

const ETAPA_NOVO = {
  key: 'novo_contato',
  label: 'Novo contato',
  total: 40,
  filas: {
    sem_atendimento: 2,
    para_voce: 5,
    ia_cuidando: 10,
    follow_up: 8,
    encerrada: 15,
  },
  sub: {
    sem_resposta: 4,
    adiou: 3,
    salvou_contato: 1,
    recusou: 0,
    encerrada: 15,
    ia_conversando: 9,
    equipe_conversando: 1,
  },
};
const ETAPA_ORCAMENTO = {
  ...ETAPA_NOVO,
  key: 'orcamento',
  label: 'Orçamento enviado',
};
const ETAPA_AGENDOU = {
  key: 'agendou',
  label: 'Agendou',
  total: 7,
  filas: { agendou: 7 },
  sub: { so_ia: 5, com_pessoa: 2 },
};

const linha = (id, extra = {}) => ({
  conversation_id: id,
  fila: 'para_voce',
  status: 'aberto',
  etapa: 'novo_contato',
  sub: null,
  ...extra,
});

describe('cevicoConversas2', () => {
  // ajuste 442: a régua de sempre só para os números; a lista não tem período
  describe('período dos números', () => {
    it('lê o que estava guardado: régua inteira, Hoje + ontem e Personalizado', () => {
      expect(lerPeriodoNumeros('{"preset":"last90"}', NOW)).toMatchObject({
        preset: 'last90',
        to: '2026-11-30',
      });
      expect(lerPeriodoNumeros('{"preset":"last2"}', NOW)).toEqual({
        preset: 'last2',
        from: '2026-11-29',
        to: '2026-11-30',
      });
      expect(
        lerPeriodoNumeros(
          '{"preset":"custom","from":"2026-11-01","to":"2026-11-15"}',
          NOW
        )
      ).toEqual({ preset: 'custom', from: '2026-11-01', to: '2026-11-15' });
    });
    it('volta para 7 dias com valor estranho, estragado ou vazio', () => {
      ['{"preset":"semana"}', '{oi', '', null, '{"preset":"custom"}'].forEach(
        texto =>
          expect(lerPeriodoNumeros(texto, NOW)).toEqual({
            preset: PERIODO_PADRAO,
            from: '2026-11-24',
            to: '2026-11-30',
          })
      );
    });
    it('parâmetros: os números levam parte=numeros; De/Até só no Personalizado', () => {
      expect(paramsDosNumeros({ preset: 'month', from: 'x', to: 'y' })).toEqual(
        { parte: 'numeros', preset: 'month' }
      );
      expect(
        paramsDaIa({ preset: 'custom', from: '2026-11-01', to: '2026-11-15' })
      ).toEqual({ preset: 'custom', from: '2026-11-01', to: '2026-11-15' });
      expect(paramsDaIa(null)).toEqual({ preset: 'last7' });
      expect(chaveDoPeriodo({ preset: 'custom', from: 'a', to: 'b' })).toBe(
        'custom:a:b'
      );
      expect(chaveDoPeriodo({ preset: 'today', from: 'a' })).toBe('today');
    });
  });

  describe('numero', () => {
    it('lê número puro, fila com total e o que faltar', () => {
      expect(numero(3)).toBe(3);
      expect(numero({ total: 9 })).toBe(9);
      expect(numero(undefined)).toBe(0);
      expect(numero({ total: 'x' })).toBe(0);
    });
  });

  describe('gruposDaEtapa', () => {
    it('monta as linhas na ordem combinada, em três grupos', () => {
      const grupos = gruposDaEtapa(ETAPA_NOVO);
      expect(grupos.map(g => g.titulo)).toEqual([
        'Precisa de gente',
        'A IA está cuidando',
        'A IA resolveu',
      ]);
      expect(grupos.flatMap(g => g.linhas).map(l => l.rotulo)).toEqual([
        'Sem atendimento',
        'Para você',
        'IA conversando',
        'Equipe conversando',
        'Sem resposta',
        'Pediu um tempo',
        'Salvou o contato',
        'Não quis',
        'Conversa encerrada',
      ]);
    });
    it('dá a cor de orientação de cada grupo: verde, IA e vermelho', () => {
      expect(gruposDaEtapa(ETAPA_NOVO).map(g => g.tom)).toEqual([
        'verde',
        'ia',
        'vermelho',
      ]);
      expect(gruposDaEtapa(ETAPA_AGENDOU).map(g => g.tom)).toEqual(['marca']);
    });
    it('marca para olhar depois só "Pediu um tempo" e "Salvou o contato"', () => {
      const depois = gruposDaEtapa(ETAPA_NOVO)
        .flatMap(g => g.linhas)
        .filter(l => l.depois)
        .map(l => l.rotulo);
      expect(depois).toEqual(['Pediu um tempo', 'Salvou o contato']);
    });
    it('tira o total da fila ou da sub-fila e mantém a linha com zero', () => {
      const linhas = gruposDaEtapa(ETAPA_NOVO).flatMap(g => g.linhas);
      const porRotulo = Object.fromEntries(
        linhas.map(l => [l.rotulo, l.total])
      );
      expect(porRotulo['Sem atendimento']).toBe(2);
      expect(porRotulo['IA conversando']).toBe(9);
      expect(porRotulo['Não quis']).toBe(0);
      expect(linhas.every(l => l.etapa === 'novo_contato')).toBe(true);
    });
    it('na etapa Agendou mostra só com a IA e com uma pessoa', () => {
      const linhas = gruposDaEtapa(ETAPA_AGENDOU).flatMap(g => g.linhas);
      expect(linhas.map(l => [l.rotulo, l.total])).toEqual([
        ['Só com a IA', 5],
        ['Com uma pessoa', 2],
      ]);
    });
    it('aguenta etapa sem números', () => {
      const linhas = gruposDaEtapa({ key: 'orcamento' }).flatMap(g => g.linhas);
      expect(linhas).toHaveLength(9);
      expect(linhas.every(l => l.total === 0)).toBe(true);
    });
  });

  describe('filtros', () => {
    it('as filas de trabalho caem na aba Para você', () => {
      expect(abaDaFila('sem_atendimento')).toBe('para_voce');
      expect(abaDaFila('para_voce')).toBe('para_voce');
      expect(abaDaFila('follow_up')).toBe('follow_up');
      expect(ABAS.map(a => a.key)).toEqual([
        'para_voce',
        'ia_cuidando',
        'follow_up',
        'encerrada',
        'agendou',
      ]);
    });
    it('a linha do mapa vira filtro e fica marcada', () => {
      const [, ia] = gruposDaEtapa(ETAPA_ORCAMENTO);
      const semResposta = ia.linhas[2];
      const filtro = filtroDaLinha(semResposta);
      expect(filtro).toEqual({
        aba: 'follow_up',
        etapa: 'orcamento',
        fila: 'follow_up',
        sub: 'sem_resposta',
      });
      expect(mesmaLinha(filtro, semResposta)).toBe(true);
      expect(mesmaLinha(filtro, ia.linhas[3])).toBe(false);
      expect(temRecorte(filtro)).toBe(true);
    });
    it('a chavinha limpa o recorte; a legenda filtra a fila', () => {
      expect(temRecorte(filtroInicial())).toBe(false);
      expect(temRecorte(filtroDaAba('agendou'))).toBe(false);
      expect(filtroDaFila('sem_atendimento')).toEqual({
        aba: 'para_voce',
        etapa: '',
        fila: 'sem_atendimento',
        sub: '',
      });
    });
    it('combina olha etapa, fila e sub só quando vêm', () => {
      const row = linha(1, { etapa: 'orcamento', fila: 'para_voce' });
      expect(combina(row, filtroInicial())).toBe(true);
      expect(combina(row, { etapa: 'orcamento', fila: '', sub: '' })).toBe(
        true
      );
      expect(combina(row, { etapa: 'novo_contato', fila: '', sub: '' })).toBe(
        false
      );
      expect(combina(row, filtroDaFila('sem_atendimento'))).toBe(false);
    });
    it('monta os parâmetros e a chave da fila pedida ao servidor (sem período)', () => {
      const filtro = filtroDaLinha({
        fila: 'encerrada',
        sub: 'recusou',
        etapa: 'novo_contato',
      });
      expect(paramsDaFila(filtro)).toEqual({
        fila: 'encerrada',
        etapa: 'novo_contato',
        sub: 'recusou',
        limit: 60,
      });
      expect(paramsDaFila(filtroDaAba('agendou'), 120)).toEqual({
        fila: 'agendou',
        limit: 120,
      });
      expect(chaveDoFiltro(filtroDaAba('agendou'))).toBe('agendou||');
      expect(chaveDoFiltro(filtro)).not.toBe(
        chaveDoFiltro(filtroDaAba('encerrada'))
      );
    });
    it('escreve o recorte como etapa · linha', () => {
      const etapas = [ETAPA_NOVO, ETAPA_ORCAMENTO, ETAPA_AGENDOU];
      const filtro = filtroDaLinha({
        fila: 'follow_up',
        sub: 'sem_resposta',
        etapa: 'orcamento',
      });
      expect(rotuloDoRecorte(filtro, etapas)).toBe(
        'Orçamento enviado · Sem resposta'
      );
      expect(rotuloDoRecorte(filtroDaFila('para_voce'), etapas)).toBe(
        'Para você'
      );
      expect(rotuloDoRecorte(filtroInicial(), etapas)).toBe('');
    });
  });

  describe('listaDeTrabalho e proximaAberta', () => {
    const rows = [
      linha(1, { fila: 'sem_atendimento' }),
      linha(2),
      linha(3, { status: 'visto' }),
      linha(4, { etapa: 'orcamento' }),
      linha(5, { fila: 'follow_up', status: 'follow_up' }),
    ];
    it('separa abertos e vistos, na ordem do servidor', () => {
      expect(listaDeTrabalho(rows).map(r => r.conversation_id)).toEqual([
        1, 2, 4,
      ]);
      expect(
        listaDeTrabalho(rows, { vistos: true }).map(r => r.conversation_id)
      ).toEqual([3]);
      expect(
        listaDeTrabalho(rows, {
          filtro: { etapa: 'orcamento', fila: '', sub: '' },
        }).map(r => r.conversation_id)
      ).toEqual([4]);
    });
    it('vai para a próxima aberta abaixo; no fim, volta para a primeira', () => {
      const lista = listaDeTrabalho(rows);
      expect(proximaAberta(lista, 2).conversation_id).toBe(4);
      expect(proximaAberta(lista, 4).conversation_id).toBe(1);
      expect(proximaAberta([lista[0]], 1)).toBeNull();
    });
  });

  describe('partesAtendimento', () => {
    it('quatro partes na ordem fixa, com a porcentagem de cada', () => {
      const partes = partesAtendimento({
        so_ia: 6,
        com_pessoa: 2,
        esperando: 1,
        sem_atendimento: 1,
      });
      expect(partes.map(p => [p.key, p.valor, p.pct])).toEqual([
        ['so_ia', 6, 60],
        ['com_pessoa', 2, 20],
        ['esperando', 1, 10],
        ['sem_atendimento', 1, 10],
      ]);
      expect(partes.every(p => p.icone && p.rotulo)).toBe(true);
      expect(new Set(partes.map(p => p.icone)).size).toBe(4);
    });
    it('sem conversas, tudo zero', () => {
      expect(partesAtendimento(null).every(p => p.pct === 0)).toBe(true);
    });
    it('pctInteiro arredonda e fica entre 0 e 100', () => {
      expect(pctInteiro(66.6)).toBe(67);
      expect(pctInteiro(120)).toBe(100);
      expect(pctInteiro(null)).toBe(0);
    });
  });

  describe('insightDoDia', () => {
    const FILAS_COM = sem => [
      { key: 'sem_atendimento', total: sem },
      { key: 'para_voce', total: 4 },
    ];
    it('sem atendimento agora vem primeiro, com ícone e palavra', () => {
      expect(insightDoDia({ filas: FILAS_COM(3), esperando: 5 })).toEqual({
        icone: 'i-lucide-triangle-alert',
        texto: '3 conversas sem atendimento agora.',
      });
      expect(insightDoDia({ filas: FILAS_COM(1) }).texto).toBe(
        '1 conversa sem atendimento agora.'
      );
    });
    it('depois, quantas pessoas esperam você agora', () => {
      expect(insightDoDia({ filas: FILAS_COM(0), esperando: 1 })).toEqual({
        icone: 'i-lucide-hand',
        texto: '1 pessoa esperando você agora.',
      });
    });
    it('ninguém esperando: quanto a IA resolveu sozinha; sem base, tudo calmo', () => {
      expect(
        insightDoDia({
          filas: FILAS_COM(0),
          esperando: 0,
          resumo: { pct_so_ia: 54.6 },
        })
      ).toEqual({ icone: 'i-lucide-bot', texto: 'A IA resolveu 55% sozinha.' });
      expect(
        insightDoDia({ filas: FILAS_COM(0), resumo: { pct_so_ia: null } }).texto
      ).toBe('Ninguém esperando agora.');
      expect(insightDoDia({})).toBeNull();
    });
  });

  describe('textos', () => {
    it('haQuanto em minutos, horas e dias', () => {
      expect(haQuanto(minutosAtras(5), NOW)).toBe('há 5 min');
      expect(haQuanto(minutosAtras(120), NOW)).toBe('há 2 h');
      expect(haQuanto(minutosAtras(60 * 72), NOW)).toBe('há 3 dias');
      expect(haQuanto(null, NOW)).toBe('');
    });
    it('diaMes no formato 12/12', () => {
      expect(diaMes('2026-12-12T10:00:00')).toBe('12/12');
      expect(diaMes('')).toBe('');
    });
    it('linha de baixo: caixa, há quanto e a volta do follow-up', () => {
      expect(
        metaDaLinha(
          {
            inbox: 'INSTAGRAM 2',
            ultima_at: minutosAtras(120),
            fila: 'follow_up',
            proximo_toque: '2026-12-12T10:00:00',
          },
          NOW
        )
      ).toBe('INSTAGRAM 2 · há 2 h · volta em 12/12');
      expect(
        metaDaLinha({ inbox: 'GOOGLE', ultima_at: null, fila: 'agendou' }, NOW)
      ).toBe('GOOGLE');
    });
  });

  describe('contatoDaLinha', () => {
    it('completa caixa e canal pela lista de caixas', () => {
      const contato = contatoDaLinha(
        {
          conversation_id: 77,
          contact_id: 9,
          name: 'Maria',
          inbox: 'GOOGLE',
          inbox_id: null,
          channel_type: null,
        },
        [{ id: 5, name: 'GOOGLE', channel_type: 'Channel::Whatsapp' }]
      );
      expect(contato.last_conversation_id).toBe(77);
      expect(contato.last_conversation.inbox_id).toBe(5);
      expect(contato.last_conversation.channel_type).toBe('Channel::Whatsapp');
    });
  });

  describe('respostaDela', () => {
    const base = {
      message_type: 1,
      private: false,
      sender_type: 'User',
      sender_id: 3,
      created_at: 1000,
    };
    const opcoes = { eu: 3, desde: 900, conhecidas: new Set([1]) };
    it('acha a mensagem nova, pública, de saída, escrita por ela', () => {
      expect(respostaDela([{ ...base, id: 2 }], opcoes)?.id).toBe(2);
      // resposta da API: só o objeto sender
      expect(
        respostaDela(
          [
            {
              id: 2,
              message_type: 1,
              private: false,
              created_at: 1000,
              sender: { id: 3, type: 'user' },
            },
          ],
          opcoes
        )?.id
      ).toBe(2);
    });
    it('ignora o que já existia, nota interna, a IA, robôs e outra pessoa', () => {
      const ignoradas = [
        { ...base, id: 1 },
        { ...base, id: 'uuid-pendente' },
        { ...base, id: 3, private: true },
        { ...base, id: 4, message_type: 0 },
        { ...base, id: 5, sender_type: 'AgentBot' },
        { ...base, id: 6, sender_id: 8 },
        { ...base, id: 7, additional_attributes: { cevico_auto: 'x' } },
        { ...base, id: 8, additional_attributes: { cevico_ia_agent: 1 } },
        { ...base, id: 9, created_at: 10 },
        { ...base, id: 10, sender_type: null, sender_id: null },
      ];
      expect(respostaDela(ignoradas, opcoes)).toBeNull();
    });
  });
});

// 🤖 retorno dele de 30/11: a IA no atendimento (C2IA)
describe('a IA no atendimento', () => {
  const DADOS = {
    cuidou: {
      atual: {
        respondidas: 10,
        so_ia: 7,
        ia_pessoa: 2,
        so_pessoa: 1,
        pct_so_ia: 70,
      },
      anterior: {
        respondidas: 8,
        so_ia: 4,
        ia_pessoa: 2,
        so_pessoa: 2,
        pct_so_ia: 50,
      },
    },
    acertou: {
      atual: { ia_atuou: 9, resolveu: 6, precisou_gente: 3, pct: 67 },
      anterior: { ia_atuou: 6, resolveu: 5, precisou_gente: 1, pct: 83 },
      definicao: 'Das conversas em que a IA respondeu…',
    },
    agendamentos: {
      atual: { total: 4, ia: 3, equipe: 1, so_ia_sem_pessoa: 2, pct_ia: 75 },
      anterior: { total: 4, ia: 1, equipe: 3, so_ia_sem_pessoa: 0, pct_ia: 25 },
    },
    mensagens: {
      atual: {
        total: 30,
        agendamento: 12,
        outro: 18,
        atendentes: [
          { id: 1, nome: 'Vaneide', total: 30, agendamento: 12, outro: 18 },
        ],
      },
      anterior: { total: 0, agendamento: 0, outro: 0 },
    },
    serie: [
      { dia: '2026-11-29', respondidas: 0, pct_so_ia: null },
      { dia: '2026-11-30', respondidas: 10, pct_so_ia: 70 },
    ],
  };

  it('variação com seta E palavra: taxa em pontos, contagem em %', () => {
    expect(variacaoIa(70, 50, { pontos: true })).toMatchObject({
      sentido: 'sobe',
      texto: 'subiu 20 pts',
      icone: 'i-lucide-arrow-up',
    });
    expect(variacaoIa(5, 10)).toMatchObject({
      sentido: 'desce',
      texto: 'caiu 50%',
      classe: 'p3-var-desce',
    });
    expect(variacaoIa(4, 4).texto).toBe('igual');
    expect(variacaoIa(4, 0).sentido).toBe('sem_base');
    expect(variacaoIa(null, 50, { pontos: true }).texto).toBe('sem comparação');
  });

  it('atendentes: até 5 nomes, o resto em "Outros"', () => {
    const lista = [1, 2, 3, 4, 5, 6, 7].map(i => ({
      nome: `P${i}`,
      total: i,
      agendamento: 1,
      outro: i - 1,
    }));
    const top = atendentesTop(lista);
    expect(top.map(p => p.nome)).toEqual([
      'P7',
      'P6',
      'P5',
      'P4',
      'P3',
      'Outros',
    ]);
    expect(top.at(-1)).toEqual({
      nome: 'Outros',
      total: 3,
      agendamento: 2,
      outro: 1,
    });
    expect(atendentesTop(lista.slice(0, 2)).map(p => p.nome)).toEqual([
      'P2',
      'P1',
    ]);
  });

  it('os quatro blocos prontos para desenhar', () => {
    const b = blocosIa(DADOS);
    expect(b.cuidou).toMatchObject({ pct: 70, soIa: 7, base: 10 });
    expect(b.cuidou.variacao.texto).toBe('subiu 20 pts');
    expect(b.cuidou.linha).toEqual([null, 70]);
    expect(b.cuidou.dias).toEqual(['29/11', '30/11']);
    expect(b.acertou).toMatchObject({ pct: 67, resolveu: 6, base: 9 });
    expect(b.acertou.variacao.texto).toBe('caiu 16 pts');
    expect(b.agendou).toMatchObject({ total: 4, ia: 3, equipe: 1, soIa: 2 });
    expect(b.agendou.variacao.texto).toBe('igual');
    expect(b.agendou.fatias.map(f => f.color)).toEqual([COR_IA, COR_EQUIPE]);
    expect(b.mensagens).toMatchObject({
      total: 30,
      agendamento: 12,
      outro: 18,
    });
    expect(b.mensagens.variacao.sentido).toBe('sem_base');
  });

  it('sem dados: tudo zero; dia curto sem fuso', () => {
    expect(semDadosIa(DADOS)).toBe(false);
    expect(semDadosIa({})).toBe(true);
    expect(blocosIa({}).cuidou.pct).toBeNull();
    expect(diaCurto('2026-12-01')).toBe('01/12');
    expect(diaCurto('')).toBe('');
  });
});
