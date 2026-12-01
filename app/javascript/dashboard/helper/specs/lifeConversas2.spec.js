import {
  ABAS,
  abaDaFila,
  alternarExtra,
  chaveDoFiltro,
  comMeuNome,
  combina,
  contarAbertas,
  contatoDaLinha,
  crmDaLinha,
  dicaDaLinha,
  ehDeTrabalho,
  etapaDaLinha,
  filtroDaAba,
  filtroDaFila,
  filtroDaLinha,
  filtroInicial,
  fraseDoAgora,
  gruposDaEtapa,
  lerPeriodoNumeros,
  listaDeTrabalho,
  mesmaLinha,
  metaDaLinha,
  numero,
  paramsDaFila,
  paramsDosNumeros,
  partesAtendimento,
  passaNosExtras,
  proximaAberta,
  respostaDela,
  rotuloDoRecorte,
  sugestaoDaEtapa,
  sugestaoDaLinha,
} from '../lifeConversas2';

const linha = (id, extra = {}) => ({
  conversation_id: id,
  fila: 'para_voce',
  status: 'aberto',
  temperatura: 'quente',
  etapa: 'orcamento',
  ...extra,
});

describe('lifeConversas2 — filas e filtro', () => {
  it('"Para você" junta as duas filas de trabalho', () => {
    expect(ABAS.map(a => a.key)).toEqual([
      'para_voce',
      'ia_cuidando',
      'follow_up',
      'encerrada',
      'fechou',
    ]);
    expect(ehDeTrabalho('sem_atendimento')).toBe(true);
    expect(ehDeTrabalho('follow_up')).toBe(false);
    expect(abaDaFila('sem_atendimento')).toBe('para_voce');
    expect(abaDaFila('fechou')).toBe('fechou');
  });

  it('o mapa preenche o recorte e a chavinha limpa', () => {
    const recorte = filtroDaLinha({
      fila: 'follow_up',
      sub: 'sem_resposta',
      etapa: 'orcamento',
    });
    expect(recorte).toEqual({
      aba: 'follow_up',
      etapa: 'orcamento',
      fila: 'follow_up',
      sub: 'sem_resposta',
    });
    expect(
      mesmaLinha(recorte, {
        fila: 'follow_up',
        sub: 'sem_resposta',
        etapa: 'orcamento',
      })
    ).toBe(true);
    expect(filtroDaAba('fechou')).toEqual({
      ...filtroInicial(),
      aba: 'fechou',
    });
    expect(filtroDaFila('sem_atendimento').aba).toBe('para_voce');
    expect(paramsDaFila(recorte)).toEqual({
      fila: 'follow_up',
      limit: 60,
      etapa: 'orcamento',
      sub: 'sem_resposta',
    });
    expect(chaveDoFiltro(recorte)).toBe('follow_up|orcamento|sem_resposta');
  });

  it('o rótulo do recorte usa a etapa e a linha do mapa', () => {
    const etapas = [{ key: 'orcamento', label: 'Orçamento enviado' }];
    expect(
      rotuloDoRecorte(
        {
          aba: 'follow_up',
          etapa: 'orcamento',
          fila: 'follow_up',
          sub: 'adiou',
        },
        etapas
      )
    ).toBe('Orçamento enviado · Pediu um tempo');
    expect(rotuloDoRecorte(filtroInicial(), etapas)).toBe('');
  });

  it('a etapa "fechou" mostra gente e cliente da casa; as outras, três grupos', () => {
    const fechou = gruposDaEtapa({
      key: 'fechou',
      filas: { sem_atendimento: 2 },
      sub: { so_ia: 3, com_pessoa: 1 },
    });
    expect(fechou.map(g => g.key)).toEqual(['gente', 'fechou']);
    expect(fechou[0].linhas[0].total).toBe(2);
    expect(fechou[1].linhas.map(l => l.total)).toEqual([3, 1]);
    expect(gruposDaEtapa({ key: 'orcamento' }).map(g => g.key)).toEqual([
      'gente',
      'ia',
      'resolveu',
    ]);
  });
});

describe('lifeConversas2 — a lista de trabalho', () => {
  const rows = [
    linha(1),
    linha(2, { status: 'visto' }),
    linha(3, { fila: 'sem_atendimento', etapa: 'novo_contato' }),
    linha(4, { fila: 'follow_up' }),
  ];

  it('separa abertos de vistos e respeita o recorte do mapa', () => {
    expect(listaDeTrabalho(rows).map(r => r.conversation_id)).toEqual([1, 3]);
    expect(
      listaDeTrabalho(rows, { vistos: true }).map(r => r.conversation_id)
    ).toEqual([2]);
    expect(
      listaDeTrabalho(rows, {
        filtro: { etapa: 'novo_contato', fila: 'sem_atendimento', sub: '' },
      }).map(r => r.conversation_id)
    ).toEqual([3]);
    expect(combina(rows[0], { etapa: 'fechou' })).toBe(false);
  });

  it('depois de responder, vai para a próxima aberta', () => {
    const abertas = listaDeTrabalho(rows);
    expect(proximaAberta(abertas, 1).conversation_id).toBe(3);
    expect(proximaAberta(abertas, 3).conversation_id).toBe(1);
    expect(proximaAberta([linha(9)], 9)).toBe(null);
  });

  it('a frase do topo fala primeiro dos quentes', () => {
    expect(fraseDoAgora(rows).texto).toBe(
      '2 pessoas quentes esperando. Comece por elas.'
    );
    expect(fraseDoAgora([linha(1, { temperatura: 'frio' })]).texto).toBe(
      '1 pessoa esperando você. Nenhuma quente agora.'
    );
    expect(fraseDoAgora([]).texto).toMatch(/Ninguém esperando agora/);
  });
});

describe('lifeConversas2 — o card', () => {
  it('a pílula é a coluna do cartão; sem cartão, "Novo contato"', () => {
    expect(etapaDaLinha({ etapa_nome: 'Vistoria Técnica Agendada' })).toBe(
      'Vistoria Técnica Agendada'
    );
    expect(etapaDaLinha({})).toBe('Novo contato');
  });

  it('a linha de baixo: motivo, assunto e há quanto tempo espera', () => {
    expect(
      metaDaLinha(
        linha(1, {
          rotulo: 'A IA chamou você',
          assunto: 'Preço, desconto ou contraproposta',
          minutos: 150,
          pedidos: 2,
        })
      )
    ).toBe(
      'A IA chamou você · Preço, desconto ou contraproposta · esperando 2 h 30 · 2 pedidos'
    );
    // "Sem atendimento" já tem o selo; o assunto "Outros" não ajuda
    expect(
      metaDaLinha(
        linha(2, {
          fila: 'sem_atendimento',
          rotulo: 'Ninguém respondeu',
          assunto: 'Outros',
          minutos: 30,
        })
      )
    ).toBe('esperando 30 min');
  });

  it('nas filas de leitura mostra o motivo, o tempo e a volta', () => {
    const agora = new Date('2026-12-01T15:00:00Z');
    expect(
      metaDaLinha(
        {
          fila: 'follow_up',
          rotulo: 'Pediu um tempo',
          ultima_at: '2026-12-01T13:00:00Z',
          proximo_toque: '2026-12-10T12:00:00Z',
        },
        agora
      )
    ).toBe('Pediu um tempo · há 2 h · volta em 10/12');
  });

  it('a dica segue a etapa da venda e a sugestão só vale no trabalho', () => {
    expect(dicaDaLinha({ etapa_key: 'enviado' })).toMatch(/orçamento/);
    expect(dicaDaLinha({ etapa_key: 'sem' })).toMatch(/conta de luz/);
    expect(dicaDaLinha({ etapa_key: 'xyz' })).toMatch(/Leia o que o cliente/);
    expect(sugestaoDaLinha(linha(1, { sugestao: 'Oi!' }))).toBe('Oi!');
    expect(sugestaoDaLinha({ fila: 'follow_up', sugestao: 'Oi!' })).toBe('');
    expect(dicaDaLinha({ etapa_key: 'enviado' })).toMatch(/vai ajudar/);
  });

  it('monta o contato do balão com a caixa da linha', () => {
    const contato = contatoDaLinha({
      contact_id: 7,
      name: 'Ana',
      conversation_id: 21,
      inbox: 'WhatsApp',
      inbox_id: 3,
      channel_type: 'Channel::Whatsapp',
    });
    expect(contato.last_conversation_id).toBe(21);
    expect(contato.last_conversation.inbox_id).toBe(3);
  });
});

describe('lifeConversas2 — números e período', () => {
  it('lê o período guardado e cai em 7 dias se estiver estragado', () => {
    expect(lerPeriodoNumeros('{"preset":"month"}').preset).toBe('month');
    expect(lerPeriodoNumeros('lixo').preset).toBe('last7');
    expect(
      lerPeriodoNumeros(
        '{"preset":"custom","from":"2026-11-01","to":"2026-11-30"}'
      )
    ).toEqual({ preset: 'custom', from: '2026-11-01', to: '2026-11-30' });
    expect(paramsDosNumeros({ preset: 'last7' })).toEqual({
      parte: 'numeros',
      preset: 'last7',
    });
  });

  it('as partes do atendimento somam 100%', () => {
    const partes = partesAtendimento({
      so_ia: 6,
      com_pessoa: 2,
      esperando: 1,
      sem_atendimento: 1,
    });
    expect(partes.map(p => p.valor)).toEqual([6, 2, 1, 1]);
    expect(Math.round(partes.reduce((s, p) => s + p.pct, 0))).toBe(100);
    expect(numero({ total: 4 })).toBe(4);
    expect(numero(undefined)).toBe(0);
  });
});

describe('lifeConversas2 — ela respondeu?', () => {
  const base = {
    id: 10,
    message_type: 1,
    private: false,
    sender_id: 5,
    sender_type: 'User',
    created_at: 2000,
  };
  const opcoes = { eu: 5, desde: 1000, conhecidas: new Set([1, 2]) };

  it('conta só mensagem pública de saída escrita por esta pessoa', () => {
    expect(respostaDela([base], opcoes)).toBe(base);
    expect(respostaDela([{ ...base, private: true }], opcoes)).toBe(null);
    expect(respostaDela([{ ...base, sender_id: 9 }], opcoes)).toBe(null);
    expect(respostaDela([{ ...base, id: 2 }], opcoes)).toBe(null);
    expect(
      respostaDela(
        [{ ...base, additional_attributes: { cevico_ia_agent: 'x' } }],
        opcoes
      )
    ).toBe(null);
    expect(
      respostaDela(
        [{ ...base, additional_attributes: { cevico_orcamento_enviado: 3 } }],
        opcoes
      )
    ).toBe(null);
  });
});

describe('lifeConversas2 — os filtros do cabeçalho', () => {
  const rows = [
    linha(1, { fundo: true, cliente_esperando: true, motivo: 'ia_chamou' }),
    linha(2, { temperatura: 'morno', etapa: 'novo_contato' }),
    linha(3, {
      fila: 'sem_atendimento',
      temperatura: 'frio',
      etapa: 'novo_contato',
      cliente_esperando: true,
    }),
    linha(4, { status: 'visto', fundo: true }),
    linha(5, { fila: 'follow_up' }),
  ];

  it('conta só quem espera agora (abertas das filas de trabalho)', () => {
    const c = contarAbertas(rows);
    expect(c.total).toBe(3);
    expect(c.temperatura).toEqual({ quente: 1, morno: 1, frio: 1 });
    expect(c.etapa).toMatchObject({ '': 3, orcamento: 1, novo_contato: 2 });
    expect(c.extras).toEqual({
      fundo: 1,
      cliente: 2,
      ia_chamou: 1,
      sem_dono: 1,
    });
  });

  it('as chaves somam: ligar duas exige passar nas duas', () => {
    expect(passaNosExtras(rows[0], ['fundo', 'cliente'])).toBe(true);
    expect(passaNosExtras(rows[2], ['fundo', 'cliente'])).toBe(false);
    expect(passaNosExtras(rows[2], [])).toBe(true);
    expect(
      listaDeTrabalho(rows, { extras: ['cliente'] }).map(r => r.conversation_id)
    ).toEqual([1, 3]);
    expect(alternarExtra(['fundo'], 'cliente')).toEqual(['fundo', 'cliente']);
    expect(alternarExtra(['fundo', 'cliente'], 'fundo')).toEqual(['cliente']);
  });

  it('o CRM da linha junta o funil e a coluna', () => {
    expect(crmDaLinha({ funil: 'Life', etapa_nome: 'Orçamento Enviado' })).toBe(
      'Life · Orçamento Enviado'
    );
    expect(crmDaLinha({})).toBe('Novo contato');
  });

  it('o mapa usa os tons do padrão novo (primeiro e por último)', () => {
    expect(gruposDaEtapa({ key: 'orcamento' }).map(g => g.tom)).toEqual([
      'primeiro',
      'ia',
      'ultimo',
    ]);
  });
});

describe('lifeConversas2 — a mensagem sugerida abre com a intenção de ajudar', () => {
  it('sem resposta gravada, vale a mensagem da etapa com os dois nomes', () => {
    expect(
      sugestaoDaEtapa(
        { name: 'ana paula rocha', etapa_key: 'sem' },
        'Rogério Silva'
      )
    ).toBe(
      'Oi, Ana! Aqui é Rogério, da LIFE. Vou te ajudar com o seu orçamento de energia solar. Me manda uma foto da sua conta de luz?'
    );
    expect(sugestaoDaEtapa({ name: '.', etapa_key: 'enviado' })).toBe(
      'Oi! Aqui é da LIFE. Vou te ajudar com o orçamento que você recebeu. Qual dúvida eu posso esclarecer para você?'
    );
    expect(sugestaoDaEtapa({ name: 'Zé', etapa_key: 'outro' })).toMatch(
      /Vou te ajudar com a sua energia solar/
    );
  });

  it('toda etapa tem a palavra ajudar', () => {
    [
      'leads',
      'sondagem',
      'conta',
      'enviado',
      'investimento',
      'pagamento',
      'credito',
      'proposta',
      'vistoria',
      'fechado',
      'instalado',
      'qualquer',
    ].forEach(etapa => {
      expect(sugestaoDaEtapa({ name: 'Ana', etapa_key: etapa })).toMatch(
        /Vou te ajudar/
      );
      expect(dicaDaLinha({ etapa_key: etapa })).toMatch(/ajudar/);
    });
  });

  it('a resposta gravada em nome do Fernando sai com o nome de quem atende', () => {
    const gravada =
      'Oi, Dashyel! Aqui é o Fernando, da Life. O banco já deu retorno?';
    expect(comMeuNome(gravada, 'Rogério')).toBe(
      'Oi, Dashyel! Aqui é Rogério, da Life. O banco já deu retorno?'
    );
    expect(comMeuNome(gravada, 'Fernando Srair')).toBe(gravada);
    expect(comMeuNome(gravada, '')).toBe(gravada);
    expect(sugestaoDaLinha(linha(1, { sugestao: gravada }), 'Rogério')).toMatch(
      /Aqui é Rogério, da Life/
    );
  });

  it('na fila de trabalho sem resposta gravada, usa a da etapa; fora dela, nada', () => {
    expect(
      sugestaoDaLinha(
        linha(1, { name: 'Bia', etapa_key: 'vistoria' }),
        'Rogério'
      )
    ).toMatch(
      /Oi, Bia! Aqui é Rogério, da LIFE\. Vou te ajudar com a sua vistoria/
    );
    expect(sugestaoDaLinha({ fila: 'follow_up', name: 'Bia' }, 'Rogério')).toBe(
      ''
    );
  });

  it('o mapa mostra quem só agradeceu', () => {
    const ia = gruposDaEtapa({ key: 'orcamento', sub: { cortesia: 4 } }).find(
      g => g.key === 'ia'
    );
    expect(ia.linhas.find(l => l.sub === 'cortesia').total).toBe(4);
  });
});
