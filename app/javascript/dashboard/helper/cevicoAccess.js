// 🔐 rodada 334 — mapas de ACESSO EM ÁRVORE do front (ver × editar).
//
// O servidor monta `access.me = { 'crm': 'edit', 'agenda.lixeira': 'view', … }`
// para quem está logado (já resolvido: herança, papel, padrão, ramo da
// empresa). Aqui ficam só os DOIS mapas que ligam o que a pessoa vê na tela ao
// nó do catálogo (config/cevico/access_catalog.yml):
//   - ROUTE_NODES: nome da rota (vue-router) → nó, ou LISTA de nós ("qualquer
//     um libera" — ex.: Financeiro abre se a pessoa vê lançamentos OU estoque)
//   - MENU_NODES:  `name` do item do menu lateral → nó
// Rota/item que NÃO está aqui é do core do Chatwoot e segue a regra antiga
// (admin, ou a permissão do próprio core).
// (mesma escada do composable useCevicoAccess — repetida aqui para o helper
// não puxar vuex/store no guard de rota nem nos specs)
export const LEVEL_RANK = { none: 0, view: 1, edit: 2 };

// 🧹 item 458 (03/12): nós que mudaram de lugar na árvore (mesma lista de
// Cevico::AccessCatalog::RENAMED_KEYS no servidor). As telas antigas ainda
// perguntam pela chave velha — canEdit('crm.campanhas') — e recebem o nível
// da chave nova.
export const RENAMED_NODES = {
  'crm.campanhas': 'automacoes.campanhas',
  'crm.jornada': 'automacoes.jornada',
};
export const canonicalNode = key => RENAMED_NODES[key] ?? key;

export const ROUTE_NODES = {
  inicio_home: 'inicio',
  inicio_aquisicao: 'inicio.aquisicao', // 🧭 item 446: Meu Painel · Aquisição
  crm_board: 'crm',
  crm_journey: 'automacoes.jornada',
  crm_calls: 'chamadas',
  crm_appointments: 'crm.agendamentos',
  crm_appointment_alerts: 'agenda.notificacoes',
  crm_surgery_indications: 'agenda.indicacoes',
  crm_satisfaction_survey: 'agenda.pesquisa', // 📊 item 459
  crm_oftalmofacil: 'pacientes.oftalmofacil',
  cevico_conversas2: 'conversas', // ✨ item 439: mesmo nó das Conversas
  crm_campaigns: 'automacoes.campanhas',
  crm_campaigns_dashboard: 'relatorios.campanhas',
  crm_forms: 'crm.formularios',
  crm_sources: 'crm.fontes',
  crm_integrations: 'configuracoes.integracoes',
  agenda_board: 'agenda',
  cevico_goals: 'metas',
  cevico_tools: 'metas.ferramentas',
  cevico_finance: [
    'financeiro',
    'financeiro.lancamentos',
    'financeiro.estoque',
    'financeiro.cac',
  ],
  cevico_strategy: 'estrategia',
  cevico_automations: [
    'automacoes',
    'automacoes.robos',
    'automacoes.fluxos',
    'automacoes.agentes_ia',
    'automacoes.regras',
    'automacoes.resultados',
    'automacoes.tratamento',
  ],
  cevico_pages_home: 'marketing.paginas',
  cevico_content_board: 'marketing.paginas',
  cevico_pages_results: 'marketing.resultados',
  cevico_pages_analytics: 'marketing.resultados',
  cevico_funnel_builder: 'marketing.funis',
  cevico_ab_center: 'marketing.funis',
  cevico_copy_bank: 'marketing.criativos', // 🪝 item 397
  cevico_people: 'pessoas',
  tasks_board: 'tarefas',
  academy_home: 'academia',
  cevico_builder: 'inicio',
  patient_space: 'pacientes',
  cevico_business: 'empresario',
  crm_dashboard_reports: 'relatorios.crm',
  inbox_comparison_reports: 'relatorios.crm', // 🆚 item 413
  traffic_funnel_reports: 'relatorios.funil_trafego',
  doctors_reports: 'relatorios.medicos',
  agents_dashboard_reports: 'relatorios.agentes',
  agents2_dashboard_reports: 'relatorios.agentes', // 🎧 item 455
  agenda_dashboard_reports: 'relatorios.agenda',
  calls_dashboard_reports: 'relatorios.ligacoes',
  ads_reports: 'relatorios.anuncios',
  creatives_reports: 'marketing.criativos',
  google_dashboard_reports: 'relatorios.google',
  whatsapp_health_reports: 'relatorios.whatsapp_saude',
  whatsapp_spend_reports: 'relatorios.gasto_whatsapp',
  acquisition_cost_reports: 'financeiro.cac',
  campaign_agent_reports: 'marketing.campanhas',
  paineis_settings_index: 'configuracoes.paineis',
  precos_settings_index: 'configuracoes.precos',
  dominio_settings_index: 'configuracoes.dominio',
  acessos_settings_index: 'configuracoes.acessos',
  empresa_settings_index: 'configuracoes.empresa',
};

export const MENU_NODES = {
  Business: 'empresario',
  Inicio: 'inicio',
  'Inicio Aquisicao': 'inicio.aquisicao', // 🧭 item 446
  CRM: 'crm',
  Conversation: 'conversas',
  'Cevico Conversas2': 'conversas', // ✨ item 439
  'Cevico Calls': 'chamadas',
  Agenda: 'agenda',
  'Cevico Appointments': 'crm.agendamentos',
  'Cevico Appointment Alerts': 'agenda.notificacoes',
  'Cevico Surgery Indications': 'agenda.indicacoes',
  'Cevico Satisfaction Survey': 'agenda.pesquisa', // 📊 item 459
  'Cevico Oftalmofacil': 'pacientes.oftalmofacil',
  Canned: 'respostas',
  Tasks: 'tarefas',
  Goals: 'metas',
  People: 'pessoas',
  Academy: 'academia',
  'Campanha WhatsApp': 'automacoes.campanhas',
  Reativação: 'automacoes.campanhas',
  'Jornada do paciente': 'automacoes.jornada',
  Forms: 'crm.formularios',
  'Creatives Center': 'marketing.criativos',
  // 🧹 item 458: o Construtor (painel montado por pessoa) sai do menu das
  // meninas — fica junto de "Painéis por pessoa", só administrador
  Builder: 'configuracoes.paineis',
  Strategy: 'estrategia',
  Finance: 'financeiro',
  // Conteúdos (pai) e filhos
  'Cevico Pages': 'marketing.paginas',
  'Pages List': 'marketing.paginas',
  'Content Planner': 'marketing.paginas',
  'Pages Results': 'marketing.resultados',
  'Pages Analytics': 'marketing.resultados',
  'Funnel Builder': 'marketing.funis',
  'AB Center': 'marketing.funis',
  'Copy Bank': 'marketing.criativos', // 🪝 item 397
  // Relatórios (filhos) — o pai "Reports" aparece se algum filho aparecer
  'CRM Dashboard': 'relatorios.crm',
  'Campaigns Dashboard': 'relatorios.campanhas',
  'Traffic Funnel': 'relatorios.funil_trafego',
  'Doctors Dashboard': 'relatorios.medicos',
  'Agents Dashboard': 'relatorios.agentes',
  'Agents Dashboard 2': 'relatorios.agentes', // 🎧 item 455
  'Agenda Dashboard': 'relatorios.agenda',
  'Calls Dashboard': 'relatorios.ligacoes',
  'Ads Report': 'relatorios.anuncios',
  'Google Dashboard': 'relatorios.google',
  'WhatsApp Health': 'relatorios.whatsapp_saude',
  'WhatsApp Spend': 'relatorios.gasto_whatsapp',
  'Acquisition Cost': 'financeiro.cac',
  'Campaign Agent': 'marketing.campanhas',
  // relatórios do core do Chatwoot (a API deles só aceita admin)
  'Label Dashboard': 'relatorios.core',
  'Report Overview': 'relatorios.core',
  'Report Conversation': 'relatorios.core',
  'Reports Agent': 'relatorios.core',
  'Reports Label': 'relatorios.core',
  'Reports Inbox': 'relatorios.core',
  'Reports Team': 'relatorios.core',
  'Reports CSAT': 'relatorios.core',
  'Reports SLA': 'relatorios.core',
  'Reports Bot': 'relatorios.core',
  'All Contacts': 'relatorios.core',
  // Automações (filhos)
  'Automations Robos': 'automacoes.robos',
  'Automations Flows': 'automacoes.fluxos',
  'Automations Rules': 'automacoes.regras',
  'Automations AI Agents': 'automacoes.agentes_ia',
  'Automations AI Panel': 'automacoes.agentes_ia',
  'Automations AI Lab': 'automacoes.agentes_ia',
  'Automations Programming': 'automacoes.agentes_ia',
  'Automations Results': 'automacoes.resultados',
  'Automations Treatment': 'automacoes.tratamento',
  // Configurações (filhos CEVICO)
  'Integrations Hub': 'configuracoes.integracoes',
  'Settings Panels': 'configuracoes.paineis',
  'Settings Prices': 'configuracoes.precos',
  'Settings Domain': 'configuracoes.dominio',
  'Settings Access': 'configuracoes.acessos',
  'Settings Company': 'configuracoes.empresa',
};

// abas do ambiente Automações (query `tab`) → nó
export const AUTOMATION_TAB_NODES = {
  robos: 'automacoes.robos',
  fluxos: 'automacoes.fluxos',
  regras: 'automacoes.regras',
  agentes: 'automacoes.agentes_ia',
  painel_ia: 'automacoes.agentes_ia',
  laboratorio: 'automacoes.agentes_ia',
  programacao: 'automacoes.agentes_ia',
  resultados: 'automacoes.resultados',
  tratamento: 'automacoes.tratamento',
};

// nó do item do menu (null = item do core, sem nó)
export const menuNodeFor = name => MENU_NODES[name] ?? null;

// nós que uma rota pede (sempre lista; [] = rota sem nó no mapa)
export const routeNodesFor = routeName => {
  const nodes = ROUTE_NODES[routeName];
  if (!nodes) return [];
  return Array.isArray(nodes) ? nodes : [nodes];
};

// a pessoa pode abrir esta rota?
//   - rota sem nó no mapa → true (segue a regra antiga de quem chama)
//   - settings ainda não carregadas (accessMe vazio): admin passa (fail-open,
//     admin tem tudo), atendente NÃO passa (fail-closed)
//   - carregadas: precisa de pelo menos VER em qualquer nó da lista — vale
//     também para admin (nó que não está em `me` não existe nesta empresa,
//     ex.: cirurgias numa ótica)
export const routeAllowed = (routeName, accessMe, isAdmin = false) => {
  const nodes = routeNodesFor(routeName);
  if (!nodes.length) return true;
  if (!accessMe) return Boolean(isAdmin);
  return nodes.some(
    node => (LEVEL_RANK[accessMe[node]] ?? 0) >= LEVEL_RANK.view
  );
};

// 🚪 item 420 — PORTAL DE TERCEIROS. `userAccount` é a conta da rota dentro do
// perfil (o servidor manda `cevico_third_party` só para quem é terceiro).
//   'stay'  → já está no portal e pode ficar
//   string  → caminho para onde mandar (relativo ao frontendURL)
//   null    → não é assunto do portal: segue a navegação normal
export const PORTAL_ROUTE = 'cevico_portal';
export const portalRedirect = (to, userAccount, isAdmin = false) => {
  const third = userAccount?.cevico_third_party;
  const accountId = userAccount?.id;
  if (third && !isAdmin) {
    return to?.name === PORTAL_ROUTE ? 'stay' : `accounts/${accountId}/portal`;
  }
  if (to?.name !== PORTAL_ROUTE) return null;
  // quem não é terceiro só abre o portal para CONFERIR o de alguém (admin + ?as=)
  return isAdmin && to?.query?.as ? 'stay' : `accounts/${accountId}/dashboard`;
};
