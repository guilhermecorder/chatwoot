import { frontendURL } from '../../../helper/URLHelper';
import CrmBoard from './CrmBoard.vue';
import CrmCampaigns from './CrmCampaigns.vue';
import CrmReativacao from './CrmReativacao.vue';
import CrmSegmentacao from './CrmSegmentacao.vue';
import CrmJourney from './CrmJourney.vue';
import CrmCalls from './CrmCalls.vue';
import CrmAppointments from './CrmAppointments.vue';
import AppointmentAlerts from './AppointmentAlerts.vue';
import SurgeryIndications from './SurgeryIndications.vue';
import SatisfactionSurvey from './SatisfactionSurvey.vue';
import OftalmofacilHub from './OftalmofacilHub.vue';
import CrmCampaignsDashboard from './CrmCampaignsDashboard.vue';
import CrmForms from './CrmForms.vue';
import CrmIntegrationsPage from './CrmIntegrationsPage.vue';
import PatientSources from './PatientSources.vue';
import Conversas2Page from '../conversas2/Conversas2Page.vue';

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/crm'),
      name: 'crm_board',
      meta: { permissions: ['administrator', 'agent'] },
      component: CrmBoard,
    },
    {
      path: frontendURL('accounts/:accountId/crm/jornada'),
      name: 'crm_journey',
      meta: { permissions: ['administrator', 'agent'] },
      component: CrmJourney,
    },
    // 📞 ambiente Chamadas (item 176): ao vivo + indicadores + histórico
    {
      path: frontendURL('accounts/:accountId/crm/chamadas'),
      name: 'crm_calls',
      meta: { permissions: ['administrator', 'agent'] },
      component: CrmCalls,
    },
    // 📅 ambiente Agendamentos (item 200): monitorar cada consulta marcada,
    // remarcada ou cancelada no período, com caixa, etiquetas e atalhos
    {
      path: frontendURL('accounts/:accountId/crm/agendamentos'),
      name: 'crm_appointments',
      meta: { permissions: ['administrator', 'agent'] },
      component: CrmAppointments,
    },
    // 🎯 item 402: Indicações cirúrgicas (fila de quem compareceu)
    {
      path: frontendURL('accounts/:accountId/crm/indicacoes'),
      name: 'crm_surgery_indications',
      meta: { permissions: ['administrator', 'agent'] },
      component: SurgeryIndications,
    },
    // 📊 item 459: Pesquisa de satisfação (NPS enviado à mão)
    {
      path: frontendURL('accounts/:accountId/crm/pesquisa-satisfacao'),
      name: 'crm_satisfaction_survey',
      meta: { permissions: ['administrator', 'agent'] },
      component: SatisfactionSurvey,
    },
    // 🔔 item 346: Notificações sobre agendamentos (divergências para conferir)
    {
      path: frontendURL('accounts/:accountId/crm/notificacoes'),
      name: 'crm_appointment_alerts',
      meta: { permissions: ['administrator', 'agent'] },
      component: AppointmentAlerts,
    },
    // ✨ item 439: Conversas 2.0 — a IA atende e organiza; a atendente só
    // entra no que precisa de gente (o Conversas clássico continua igual)
    {
      path: frontendURL('accounts/:accountId/conversas-2'),
      name: 'cevico_conversas2',
      meta: { permissions: ['administrator', 'agent'] },
      component: Conversas2Page,
    },
    // 🏥 item 229: ambiente Oftalmofácil (espelho do hub) dentro do sistema
    {
      path: frontendURL('accounts/:accountId/crm/oftalmofacil'),
      name: 'crm_oftalmofacil',
      meta: { permissions: ['administrator', 'agent'] },
      component: OftalmofacilHub,
    },
    {
      path: frontendURL('accounts/:accountId/crm/campaigns'),
      name: 'crm_campaigns',
      meta: { permissions: ['administrator', 'agent'] },
      component: CrmCampaigns,
    },
    // 📣 item 380/381: Reativação com casa própria (mensagens + plano em fatias)
    {
      path: frontendURL('accounts/:accountId/crm/reativacao'),
      name: 'crm_reativacao',
      meta: { permissions: ['administrator', 'agent'] },
      component: CrmReativacao,
    },
    // 🧪 item 383: Segmentação da base + testes de mensagem
    {
      path: frontendURL('accounts/:accountId/crm/segmentacao'),
      name: 'crm_segmentacao',
      meta: { permissions: ['administrator', 'agent'] },
      component: CrmSegmentacao,
    },
    {
      path: frontendURL('accounts/:accountId/crm/campaigns/dashboard'),
      name: 'crm_campaigns_dashboard',
      meta: { permissions: ['administrator', 'agent'] },
      component: CrmCampaignsDashboard,
    },
    {
      path: frontendURL('accounts/:accountId/crm/forms'),
      name: 'crm_forms',
      meta: { permissions: ['administrator'] },
      component: CrmForms,
    },
    // 🏷️ item 322: Fontes de pacientes (cadastro + carimbo de origem) — só admin
    {
      path: frontendURL('accounts/:accountId/crm/fontes'),
      name: 'crm_sources',
      meta: { permissions: ['administrator'] },
      component: PatientSources,
    },
    {
      path: frontendURL('accounts/:accountId/crm/integrations'),
      name: 'crm_integrations',
      meta: { permissions: ['administrator', 'agent'] },
      component: CrmIntegrationsPage,
    },
  ],
};
