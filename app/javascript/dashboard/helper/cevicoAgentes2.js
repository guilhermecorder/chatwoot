// 🎧 ITEM 455 — DASHBOARD DOS AGENTES 2.0 (02/12/2026). As contas da tela,
// sem Vue, para testar. O servidor (Crm::TeamResponse) manda cada pessoa com
// os dias do período (days_detail), o mapa da semana (heat 7 × 24), a
// resposta ao paciente (reply) e o que andou no funil (moves). Aqui sai o
// resumo de cada pessoa (tempo em atividade, começo e fim típicos, horas
// fortes e fracas), o calendário do mês, o mapa da semana e as cores das
// etapas da Jornada do Paciente.

// cor de cada etapa (chave do servidor: ConversationMap::KEYS)
export const CORES_ETAPA = {
  novo: '#94a3b8',
  orcamento: '#f97316',
  agendamento: '#2563eb',
  confirmada: '#0ea5e9',
  consulta: '#14b8a6',
  indicacao: '#8b5cf6',
  cirurgia_agendada: '#15803d',
  cirurgia: '#16a34a',
  pos: '#65a30d',
  perdido: '#dc2626',
  outro: '#a16207',
  sem: '#cbd5e1',
};
export const corEtapa = chave => CORES_ETAPA[chave] || CORES_ETAPA.outro;

export const SEMANA = [
  { wday: 1, rotulo: 'seg' },
  { wday: 2, rotulo: 'ter' },
  { wday: 3, rotulo: 'qua' },
  { wday: 4, rotulo: 'qui' },
  { wday: 5, rotulo: 'sex' },
  { wday: 6, rotulo: 'sáb' },
  { wday: 0, rotulo: 'dom' },
];
const DIAS_CURTOS = ['dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb'];

// "6 min" · "4 h 28" · "2 h"
export const minutos = m => {
  if (m === null || m === undefined) return '—';
  const v = Math.round(Number(m));
  if (v < 60) return `${v} min`;
  const h = Math.floor(v / 60);
  const resto = v % 60;
  return resto ? `${h} h ${String(resto).padStart(2, '0')}` : `${h} h`;
};

export const pct = (parte, todo) =>
  todo ? Math.round((Number(parte || 0) * 100) / todo) : null;

export const diaDaSemana = iso => {
  const [y, m, d] = String(iso).split('-').map(Number);
  return new Date(y, m - 1, d).getDay();
};
// "ter 10/11"
export const rotuloDia = iso => {
  const [, m, d] = String(iso).split('-');
  return `${DIAS_CURTOS[diaDaSemana(iso)]} ${d}/${m}`;
};

const paraMin = hhmm => {
  const [h, m] = String(hhmm).split(':').map(Number);
  return h * 60 + m;
};
const deMin = total =>
  `${String(Math.floor(total / 60)).padStart(2, '0')}:${String(Math.round(total % 60)).padStart(2, '0')}`;
export const mediana = lista => {
  if (!lista.length) return null;
  const s = [...lista].sort((a, b) => a - b);
  const meio = Math.floor(s.length / 2);
  return s.length % 2 ? s[meio] : (s[meio - 1] + s[meio]) / 2;
};

export const diasTrabalhados = p => (p?.days_detail || []).filter(d => d.msgs);

// horário comercial de um dia da semana (o servidor manda abre/fecha)
export const noComercial = (wday, hora, abre = 8, fecha = 17) =>
  wday >= 1 && wday <= 5 && hora >= abre && hora < fecha;

// números de cima de uma pessoa: tempo em atividade, começo e fim típicos,
// horas em que mais responde (24 h) e menos responde (horário comercial)
export const resumoPessoa = (p, abre = 8, fecha = 17) => {
  const dias = diasTrabalhados(p);
  const ativo = dias.reduce((s, d) => s + (d.active_min || 0), 0);
  const inicios = dias.filter(d => d.first).map(d => paraMin(d.first));
  const fins = dias.filter(d => d.last).map(d => paraMin(d.last));
  const heat = p?.heat || [];
  const porHora = Array.from({ length: 24 }, (_, h) =>
    heat.reduce((s, linha) => s + (linha?.[h] || 0), 0)
  );
  const uteis = h =>
    [1, 2, 3, 4, 5].reduce((s, w) => s + (heat[w]?.[h] || 0), 0);
  const horasComerciais = Array.from(
    { length: fecha - abre },
    (_, i) => abre + i
  );
  const mais = porHora
    .map((n, h) => ({ h, n }))
    .filter(x => x.n)
    .sort((a, b) => b.n - a.n || a.h - b.h)
    .slice(0, 3);
  const menos = horasComerciais
    .map(h => ({ h, n: uteis(h) }))
    .sort((a, b) => a.n - b.n || a.h - b.h)
    .slice(0, 3);
  return {
    ativo,
    porDia: dias.length ? Math.round(ativo / dias.length) : null,
    trabalhados: dias.length,
    comeca: inicios.length ? deMin(mediana(inicios)) : null,
    termina: fins.length ? deMin(mediana(fins)) : null,
    porHora,
    mais,
    menos,
  };
};

// calendário do mês: semanas de seg a dom (null = casa vazia)
export const calendario = p => {
  const lista = p?.days_detail || [];
  if (!lista.length) return [];
  const antes = (diaDaSemana(lista[0].day) + 6) % 7;
  const casas = [...Array(antes).fill(null), ...lista];
  while (casas.length % 7) casas.push(null);
  const semanas = [];
  for (let i = 0; i < casas.length; i += 7) semanas.push(casas.slice(i, i + 7));
  return semanas;
};

// estado de um dia no calendário
export const estadoDia = d => {
  if (!d) return 'vazio';
  if (d.msgs) return 'trabalhou';
  if (d.today) return 'hoje';
  return d.business ? 'ausente' : 'folga';
};

// intensidade 0…1 do dia (para pintar a casa)
export const intensidade = (n, max) =>
  n ? Math.min(1, 0.18 + (0.82 * n) / Math.max(1, max)) : 0;

// faixa de horas dos mapas: 7h–19h, esticando se houver mensagem fora
export const faixaHoras = (linhas, de = 7, ate = 19) => {
  let lo = de;
  let hi = ate;
  (linhas || []).forEach(linha =>
    (linha || []).forEach((n, h) => {
      if (!n) return;
      lo = Math.min(lo, h);
      hi = Math.max(hi, h);
    })
  );
  return Array.from({ length: hi - lo + 1 }, (_, i) => lo + i);
};

// as linhas do mapa da semana (domingo só aparece se houve mensagem)
export const linhasSemana = p =>
  SEMANA.filter(w => w.wday !== 0 || (p?.heat?.[0] || []).some(Boolean));

// fatias do donut a partir de [{ key, label, n }]
export const fatias = lista =>
  (lista || []).map(s => ({
    key: s.key,
    label: s.label,
    value: s.n,
    color: corEtapa(s.key),
  }));

// série de mensagens por dia de cada pessoa (gráfico de linha)
export const seriePorDia = p => ({
  rotulos: (p?.days_detail || []).map(d => d.day.slice(8)),
  valores: (p?.days_detail || []).map(d => d.msgs),
  fimDeSemana: (p?.days_detail || []).map(d => !d.business),
});

// o dia escolhido (ou o último trabalhado) e o vizinho
export const diaEscolhido = (p, chave) => {
  const lista = p?.days_detail || [];
  return (
    lista.find(d => d.day === chave) ||
    diasTrabalhados(p).slice(-1)[0] ||
    lista.slice(-1)[0] ||
    null
  );
};
export const diaVizinho = (p, chave, passo) => {
  const lista = p?.days_detail || [];
  const i = lista.findIndex(d => d.day === chave);
  return i < 0 ? null : lista[i + passo] || null;
};

// a "nota" de disciplina de uma pessoa: o que precisa de atenção (para o
// selo do cartão). Só fatos do período, sem julgamento: dias úteis sem
// nenhuma mensagem, resposta lenta (mediana acima de 30 min) e muitos
// pacientes esperando mais de 4 h.
export const alertasPessoa = p => {
  const lista = [];
  if (p?.days_absent) {
    lista.push({
      chave: 'ausente',
      texto: `${p.days_absent} ${p.days_absent === 1 ? 'dia útil' : 'dias úteis'} sem mensagem`,
    });
  }
  if ((p?.reply?.mediana_min ?? 0) > 30) {
    lista.push({
      chave: 'lenta',
      texto: `responde em ${minutos(p.reply.mediana_min)}`,
    });
  }
  const acima = p?.reply?.acima_4h || 0;
  if (p?.reply?.n && acima / p.reply.n >= 0.1) {
    lista.push({ chave: 'espera', texto: `${acima} esperaram mais de 4 h` });
  }
  return lista;
};

// os que andaram no funil, com filtro (todos | agendou | cirurgia)
export const movimentos = (p, filtro = 'todos') =>
  (p?.moves || []).filter(m => {
    if (filtro === 'agendou') return !!m.moved?.booked;
    if (filtro === 'cirurgia') return !!m.moved?.surgery;
    return true;
  });
