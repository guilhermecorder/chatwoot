import {
  contarLife,
  dicaLife,
  montarBlocoLife,
  montarMacroLife,
  ordenarLife,
  periodoAnterior,
  temperaturaLife,
  tempoEsperando,
  BLOCOS_LIFE,
} from '../lifePainel3';

const journey = counts => ({
  steps: Object.entries(counts).map(([key, count]) => ({
    key,
    label: key,
    short: key,
    count,
    to_next: 50,
    of_leads: 10,
  })),
  series: { values: { leads: [1, 2, 3] } },
});

describe('Meu Painel 3 da LIFE (30/11)', () => {
  it('temperatura pelo tempo de espera em horário comercial', () => {
    expect(temperaturaLife({ minutes: 120, etapa_key: 'sondagem' })).toBe(
      'quente'
    );
    expect(temperaturaLife({ minutes: 600, etapa_key: 'sondagem' })).toBe(
      'morno'
    );
    expect(temperaturaLife({ minutes: 2000, etapa_key: 'sondagem' })).toBe(
      'frio'
    );
  });

  it('quem já passou do orçamento esfria mais devagar', () => {
    expect(temperaturaLife({ minutes: 500, etapa_key: 'proposta' })).toBe(
      'quente'
    );
    expect(temperaturaLife({ minutes: 2000, etapa_key: 'credito' })).toBe(
      'morno'
    );
  });

  it('ordena quente primeiro e, dentro dela, quem espera há mais tempo', () => {
    const lista = [
      { conversation_id: 1, minutes: 3000 },
      { conversation_id: 2, minutes: 30 },
      { conversation_id: 3, minutes: 200 },
    ];
    expect(ordenarLife(lista).map(w => w.conversation_id)).toEqual([3, 2, 1]);
    expect(contarLife(lista)).toEqual({ quente: 2, morno: 0, frio: 1 });
  });

  it('tempo em palavras e dica por etapa', () => {
    expect(tempoEsperando(45)).toBe('45 min');
    expect(tempoEsperando(150)).toBe('2 h 30');
    expect(tempoEsperando(2700)).toBe('5 dias úteis');
    expect(dicaLife({ etapa_key: 'sondagem' })).toMatch(/conta de luz/);
    expect(dicaLife({})).toMatch(/resposta sugerida/);
    expect(dicaLife({ etapa_key: 'enviado' })).toMatch(/vai ajudar/);
  });

  it('monta o bloco com a conversão e a variação contra antes', () => {
    const atual = journey({ leads: 100, sondagem: 80, conta: 60, enviado: 50 });
    const antes = journey({ leads: 50, sondagem: 40, conta: 30, enviado: 20 });
    const bloco = montarBlocoLife(atual, antes, BLOCOS_LIFE[0]);
    expect(bloco.tiles.map(t => t.n)).toEqual([1, 2, 3, 4]);
    expect(bloco.tiles[0].variacao).toEqual({ sentido: 'sobe', pct: 100 });
    expect(bloco.principal.atual).toBe(50);
    expect(bloco.principal.anterior).toBe(40);
    expect(bloco.principal.variacao).toEqual({ sentido: 'sobe', pontos: 10 });
    expect(bloco.linhas.map(l => l.taxa)).toEqual([80, 75, 83.3]);
  });

  it('macroindicadores sem base ficam nulos', () => {
    const atual = journey({ leads: 0, enviado: 0, fechado: 0 });
    const [orcamento] = montarMacroLife(atual, null);
    expect(orcamento.atual).toBeNull();
    expect(orcamento.variacao.sentido).toBe('sem_base');
  });

  it('o período anterior tem o mesmo tamanho e termina na véspera', () => {
    expect(
      periodoAnterior({
        preset: 'custom',
        from: '2026-11-24',
        to: '2026-11-30',
      })
    ).toEqual({ preset: 'custom', from: '2026-11-17', to: '2026-11-23' });
    expect(
      periodoAnterior({
        preset: 'custom',
        from: '2026-11-30',
        to: '2026-11-30',
      })
    ).toEqual({ preset: 'custom', from: '2026-11-29', to: '2026-11-29' });
  });
});
