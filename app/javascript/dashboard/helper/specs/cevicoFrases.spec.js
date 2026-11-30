import { FRASES, fraseDoDia, frasesDe } from '../cevicoFrases';

describe('cevicoFrases', () => {
  it('toda frase tem texto, fonte e um dos dois tipos', () => {
    FRASES.forEach(frase => {
      expect(frase.texto).toBeTruthy();
      expect(frase.fonte).toBeTruthy();
      expect(['filosofia', 'biblia']).toContain(frase.tipo);
    });
    expect(frasesDe('filosofia')).toHaveLength(60);
    expect(frasesDe('biblia').length).toBeGreaterThanOrEqual(30);
  });

  it('sem o tipo (estilo Novo) continua só com filosofia, uma por dia', () => {
    const filosofia = frasesDe('filosofia');
    for (let d = 0; d < 120; d += 1) {
      const date = new Date(2026, 0, 1 + d, 10);
      const frase = fraseDoDia(date);
      expect(frase.tipo).toBe('filosofia');
      expect(fraseDoDia(new Date(2026, 0, 1 + d, 22))).toBe(frase);
      expect(fraseDoDia(date, 'filosofia')).toBe(frase);
      expect(filosofia).toContain(frase);
    }
  });

  it('Bíblia traz a referência como fonte', () => {
    const frase = fraseDoDia(new Date(2026, 10, 30), 'biblia');
    expect(frase.tipo).toBe('biblia');
    expect(frase.fonte).toMatch(/\d+:\d+/);
  });

  it('"Mais uma" anda para a próxima e dá a volta na lista', () => {
    const date = new Date(2026, 10, 30);
    const biblia = frasesDe('biblia');
    const hoje = biblia.indexOf(fraseDoDia(date, 'biblia'));
    expect(fraseDoDia(date, 'biblia', 1)).toBe(
      biblia[(hoje + 1) % biblia.length]
    );
    expect(fraseDoDia(date, 'biblia', biblia.length)).toBe(biblia[hoje]);
  });

  it('tipo desconhecido cai na filosofia', () => {
    expect(frasesDe('outro')).toEqual(frasesDe('filosofia'));
  });
});
