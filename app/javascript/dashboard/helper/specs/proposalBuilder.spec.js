import {
  parseMoney,
  billTotal,
  kwhFromBill,
  bestOption,
  optionDetail,
  quotesFor,
  quotesAverage,
  prefillFromSummary,
  roofFromText,
  parseKitText,
  manualOption,
  manualKitProblem,
  avisoSemKit,
} from '../proposalBuilder';

const option = (extra = {}) => ({
  fornecedor: 'Bluesun',
  tipo: 'micro',
  preco: 7020.71,
  frete: 158.09,
  total: 7178.8,
  completa: true,
  falta: '',
  ...extra,
});

describe('proposalBuilder', () => {
  it('lê dinheiro digitado no formato brasileiro', () => {
    expect(parseMoney('1.234,56')).toBe(1234.56);
    expect(parseMoney('R$ 300')).toBe(300);
    expect(parseMoney('12880')).toBe(12880);
    expect(parseMoney(12.5)).toBe(12.5);
    expect(parseMoney('')).toBe(0);
    expect(parseMoney(null)).toBe(0);
  });

  it('soma a conta de hoje com o que vai ser acrescentado e passa para kWh', () => {
    const total = billTotal('300', [{ valor: '200' }, { valor: '' }]);
    expect(total).toBe(500);
    expect(kwhFromBill(total, 1.035)).toBe(483);
    expect(kwhFromBill(total, 0)).toBe(0);
  });

  it('escolhe a opção completa mais barata do tipo', () => {
    const options = [
      option({ total: 7500 }),
      option({ fornecedor: 'AVT', total: 7000, completa: false }),
      option({ total: 7178.8 }),
      option({ tipo: 'string', total: 6000 }),
    ];
    expect(bestOption(options, 'micro').total).toBe(7178.8);
    expect(bestOption(options, 'string').total).toBe(6000);
    expect(bestOption([options[1]], 'micro').fornecedor).toBe('AVT');
    expect(bestOption([], 'micro')).toBeNull();
  });

  it('descreve a cotação com o que ela tem e o que falta', () => {
    expect(optionDetail(option())).toMatch(
      /^kit R\$\s7\.020,71 \+ frete R\$\s158,09, com estrutura$/
    );
    expect(
      optionDetail(
        option({
          frete: null,
          completa: false,
          falta: 'estrutura do telhado e frete',
        })
      )
    ).toMatch(/^kit R\$\s7\.020,71, sem estrutura do telhado e frete$/);
  });

  it('monta as cotações: a escolhida, a dos outros fornecedores e as digitadas', () => {
    const averages = {
      micro: {
        cotacoes: [
          { fornecedor: 'Bluesun', valor: 7100, entra_na_media: true },
          {
            fornecedor: 'AVT',
            valor: 7011.82,
            detalhe: 'kit R$ 7.011,82, sem estrutura do telhado e frete',
            entra_na_media: false,
          },
        ],
      },
    };
    const quotes = quotesFor(averages, option(), [
      { fornecedor: ' Belenergy ', valor: '7.000,00' },
      { fornecedor: '', valor: '500' },
    ]);

    expect(quotes.map(q => [q.fornecedor, q.valor, q.entra_na_media])).toEqual([
      ['Bluesun', 7178.8, true],
      ['AVT', 7011.82, false],
      ['Belenergy', 7000, true],
    ]);
    expect(quotesAverage(quotes)).toBeCloseTo(7089.4, 2);
    expect(quotesFor(averages, null)).toEqual([]);
  });

  it('sem cotação completa, não há média', () => {
    const quotes = quotesFor({}, option({ completa: false, falta: 'frete' }));
    expect(quotesAverage(quotes)).toBeNull();
  });

  it('aproveita o resumo escrito do cliente para preencher a tela', () => {
    const summary = [
      { label: 'Conta de luz', value: 'R$ 300 por mês' },
      { label: 'Vai aumentar o consumo', value: 'vai pôr 2 ar-condicionados' },
      { label: 'Cidade', value: 'Piracicaba/SP' },
      { label: 'Telhado', value: 'metálico' },
    ];
    expect(prefillFromSummary(summary)).toEqual({
      hoje: 300,
      kwh: 0,
      acrescimo: 'vai pôr 2 ar-condicionados',
      cidade: 'Piracicaba',
      telhado: 'metalica',
    });
    expect(
      prefillFromSummary([{ label: 'Consumo médio', value: '350 kWh por mês' }])
    ).toEqual(expect.objectContaining({ hoje: 0, kwh: 350 }));
    // 02/12 (edson barbosa): a média da conta com vírgula virava 6 kWh
    expect(
      prefillFromSummary([
        { label: 'Conta de luz', value: 'R$ 365,95 (foto da conta)' },
        { label: 'Consumo médio', value: '296,6 kWh (média da conta)' },
        { label: 'Cidade', value: 'Mogi-Guaçu, Jardim Ypê III' },
      ])
    ).toEqual(
      expect.objectContaining({
        hoje: 365.95,
        kwh: 296.6,
        cidade: 'Mogi-Guaçu',
      })
    );
    expect(
      prefillFromSummary([
        { label: 'Conta de luz', value: 'R$ 1.250 por mês, 1.020 kWh' },
        { label: 'Cidade', value: 'Piracicaba - SP' },
      ])
    ).toEqual(
      expect.objectContaining({ hoje: 1250, kwh: 1020, cidade: 'Piracicaba' })
    );
    expect(prefillFromSummary([])).toEqual({
      hoje: 0,
      kwh: 0,
      acrescimo: '',
      cidade: '',
      telhado: '',
    });
  });

  it('reconhece o tipo de telhado pelo jeito que o cliente falou', () => {
    expect(roofFromText('telha de barro')).toBe('ceramica');
    expect(roofFromText('Eternit')).toBe('fibrocimento_madeira');
    expect(roofFromText('telhado de zinco')).toBe('metalica');
    expect(roofFromText('laje')).toBe('laje');
    expect(roofFromText('não sei')).toBe('');
  });

  describe('kit informado na mão (30/11)', () => {
    it('lê a descrição que o Fernando copia do portal', () => {
      expect(parseKitText('12 placas ZN 650 inversor de 7,5K')).toEqual({
        placas: 12,
        marca: 'ZN',
        watts: 650,
        inversorQtd: 1,
        inversorMarca: '',
        inversorKw: 7.5,
        tipo: 'string',
      });
      expect(
        parseKitText(
          '10 módulos Jinko 610W + 3 microinversores Hoymiles 2,25kW'
        )
      ).toMatchObject({
        placas: 10,
        marca: 'Jinko',
        watts: 610,
        inversorQtd: 3,
        inversorMarca: 'Hoymiles',
        inversorKw: 2.25,
        tipo: 'micro',
      });
    });

    it('monta a opção completa com o preço digitado e soma o frete', () => {
      const opcao = manualOption({
        fornecedor: 'AVT',
        placas: 12,
        marca: 'ZN',
        watts: 650,
        tipo: 'string',
        inversorKw: 7.5,
        preco: '9.850,00',
        frete: '150',
      });
      expect(opcao).toMatchObject({
        manual: true,
        fornecedor: 'AVT',
        tipo: 'string',
        placas: 12,
        potencia_kwp: 7.8,
        paineis: '12 x ZN 650 W',
        inversor: '1 x inversor 7,5 kW',
        total: 10000,
        completa: true,
      });
      expect(opcao.equipamento.placa).toEqual({
        quantidade: 12,
        marca: 'ZN',
        potencia_w: 650,
      });
    });

    it('com kit na mão, só ele entra no preço', () => {
      const opcao = manualOption({
        fornecedor: 'AVT',
        placas: 12,
        marca: 'ZN',
        watts: 650,
        preco: 10000,
      });
      const quotes = quotesFor(
        { string: { cotacoes: [{ fornecedor: 'Bluesun', valor: 1 }] } },
        opcao,
        [{ fornecedor: 'Cordeiro', valor: '9000' }]
      );
      expect(quotes).toHaveLength(1);
      expect(quotes[0]).toMatchObject({
        fornecedor: 'AVT',
        valor: 10000,
        entra_na_media: true,
      });
    });

    it('avisa o que falta antes de usar', () => {
      expect(manualKitProblem({ placas: 12, watts: 650, preco: 1 })).toMatch(
        /fornecedor/
      );
      expect(
        manualKitProblem({ fornecedor: 'AVT', watts: 650, preco: 1 })
      ).toMatch(/placas/);
      expect(
        manualKitProblem({ fornecedor: 'AVT', placas: 12, preco: 1 })
      ).toMatch(/potência/);
      expect(
        manualKitProblem({ fornecedor: 'AVT', placas: 12, watts: 650 })
      ).toMatch(/preço/);
      expect(
        manualKitProblem({
          fornecedor: 'AVT',
          placas: 12,
          watts: 650,
          preco: 1,
        })
      ).toBe('');
    });
  });
});

describe('aviso quando nenhum kit veio (01/12)', () => {
  it('diz que o acesso caiu quando nenhum fornecedor respondeu', () => {
    const aviso = avisoSemKit([
      { fornecedor: 'AVT', ok: false, motivo: 'captcha' },
      { fornecedor: 'Bluesun', ok: false, motivo: 'sessão venceu' },
    ]);
    expect(aviso).toMatch(/^O acesso caiu em AVT e Bluesun/);
    expect(aviso).toMatch(/Acessos dos fornecedores/);
  });

  it('separa quem está sem acesso de quem respondeu sem kit completo', () => {
    const aviso = avisoSemKit([
      { fornecedor: 'AVT', ok: false },
      { fornecedor: 'Bluesun', ok: true, completas: 0 },
    ]);
    expect(aviso).toMatch(
      /^AVT está sem acesso e Bluesun não trouxe kit completo/
    );
  });

  it('com todos respondendo, mantém o aviso de kit incompleto', () => {
    expect(avisoSemKit([{ fornecedor: 'Bluesun', ok: true }])).toMatch(
      /^Nenhum fornecedor trouxe um kit completo/
    );
  });
});
