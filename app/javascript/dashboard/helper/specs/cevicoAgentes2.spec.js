import {
  alertasPessoa,
  calendario,
  corEtapa,
  diaEscolhido,
  diaVizinho,
  estadoDia,
  faixaHoras,
  fatias,
  linhasSemana,
  minutos,
  movimentos,
  noComercial,
  pct,
  resumoPessoa,
  rotuloDia,
} from '../cevicoAgentes2';

const heatVazio = () => Array.from({ length: 7 }, () => Array(24).fill(0));
const dia = (day, extra = {}) => ({
  day,
  business: true,
  msgs: 0,
  active_min: 0,
  by_hour: Array(24).fill(0),
  ...extra,
});

describe('cevicoAgentes2', () => {
  it('escreve minutos do jeito da tela', () => {
    expect(minutos(null)).toBe('—');
    expect(minutos(6)).toBe('6 min');
    expect(minutos(120)).toBe('2 h');
    expect(minutos(268)).toBe('4 h 28');
  });

  it('calcula porcentagem sem dividir por zero', () => {
    expect(pct(1, 0)).toBeNull();
    expect(pct(59, 100)).toBe(59);
  });

  it('escreve o dia com a semana', () => {
    expect(rotuloDia('2026-11-10')).toBe('ter 10/11');
  });

  it('sabe o horário comercial da clínica (seg a sex, 8h às 17h)', () => {
    expect(noComercial(1, 8)).toBe(true);
    expect(noComercial(1, 16)).toBe(true);
    expect(noComercial(1, 17)).toBe(false);
    expect(noComercial(6, 10)).toBe(false);
  });

  it('resume a pessoa: atividade, começo e fim típicos, horas fortes e fracas', () => {
    const heat = heatVazio();
    heat[1][13] = 29;
    heat[2][13] = 22;
    heat[1][9] = 5;
    heat[3][20] = 7;
    const p = {
      heat,
      days_detail: [
        dia('2026-11-09', {
          msgs: 10,
          active_min: 90,
          first: '09:00',
          last: '17:00',
        }),
        dia('2026-11-10', {
          msgs: 4,
          active_min: 30,
          first: '11:00',
          last: '15:00',
        }),
        dia('2026-11-11'),
      ],
    };
    const r = resumoPessoa(p);
    expect(r.ativo).toBe(120);
    expect(r.porDia).toBe(60);
    expect(r.trabalhados).toBe(2);
    expect(r.comeca).toBe('10:00');
    expect(r.termina).toBe('16:00');
    expect(r.mais[0]).toEqual({ h: 13, n: 51 });
    expect(r.menos.every(x => x.h >= 8 && x.h < 17)).toBe(true);
    expect(r.menos[0].n).toBe(0);
  });

  it('monta o calendário de seg a dom com casas vazias', () => {
    // 01/11/2026 é domingo: 6 casas vazias antes
    const p = { days_detail: [dia('2026-11-01'), dia('2026-11-02')] };
    const semanas = calendario(p);
    expect(semanas[0].slice(0, 6).every(c => c === null)).toBe(true);
    expect(semanas[0][6].day).toBe('2026-11-01');
    expect(semanas[1][0].day).toBe('2026-11-02');
    expect(semanas.every(s => s.length === 7)).toBe(true);
  });

  it('diz o estado de cada dia', () => {
    expect(estadoDia(null)).toBe('vazio');
    expect(estadoDia({ msgs: 3 })).toBe('trabalhou');
    expect(estadoDia({ msgs: 0, today: true })).toBe('hoje');
    expect(estadoDia({ msgs: 0, business: true })).toBe('ausente');
    expect(estadoDia({ msgs: 0, business: false })).toBe('folga');
  });

  it('estica a faixa de horas quando há mensagem fora de 7h–19h', () => {
    const heat = heatVazio();
    heat[2][22] = 1;
    const horas = faixaHoras(heat);
    expect(horas[0]).toBe(7);
    expect(horas.at(-1)).toBe(22);
  });

  it('mostra domingo no mapa da semana só se houve mensagem', () => {
    const heat = heatVazio();
    expect(linhasSemana({ heat }).some(w => w.wday === 0)).toBe(false);
    heat[0][10] = 2;
    expect(linhasSemana({ heat }).some(w => w.wday === 0)).toBe(true);
  });

  it('pinta as fatias pela etapa', () => {
    expect(
      fatias([{ key: 'orcamento', label: 'Envio de Orçamento', n: 5 }])
    ).toEqual([
      {
        key: 'orcamento',
        label: 'Envio de Orçamento',
        value: 5,
        color: corEtapa('orcamento'),
      },
    ]);
    expect(corEtapa('nao-existe')).toBe(corEtapa('outro'));
  });

  it('escolhe o dia pedido ou o último trabalhado, e anda para o lado', () => {
    const p = {
      days_detail: [
        dia('2026-11-09', { msgs: 2 }),
        dia('2026-11-10'),
        dia('2026-11-11'),
      ],
    };
    expect(diaEscolhido(p, '2026-11-10').day).toBe('2026-11-10');
    expect(diaEscolhido(p, '').day).toBe('2026-11-09');
    expect(diaVizinho(p, '2026-11-10', 1).day).toBe('2026-11-11');
    expect(diaVizinho(p, '2026-11-11', 1)).toBeNull();
  });

  it('aponta só fatos que pedem atenção', () => {
    expect(
      alertasPessoa({
        days_absent: 0,
        reply: { n: 10, mediana_min: 6, acima_4h: 0 },
      })
    ).toEqual([]);
    const a = alertasPessoa({
      days_absent: 4,
      reply: { n: 86, mediana_min: 45, acima_4h: 16 },
    });
    expect(a.map(x => x.chave)).toEqual(['ausente', 'lenta', 'espera']);
    expect(a[0].texto).toBe('4 dias úteis sem mensagem');
  });

  it('filtra quem agendou ou marcou cirurgia depois da resposta', () => {
    const p = {
      moves: [
        { display_id: 1, moved: { booked: true } },
        { display_id: 2, moved: { booked: false } },
        { display_id: 3, moved: { booked: false, surgery: true } },
      ],
    };
    expect(movimentos(p).length).toBe(3);
    expect(movimentos(p, 'agendou').map(m => m.display_id)).toEqual([1]);
    expect(movimentos(p, 'cirurgia').map(m => m.display_id)).toEqual([3]);
  });
});
