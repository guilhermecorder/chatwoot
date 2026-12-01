import { frontendURL } from '../../../helper/URLHelper';
import InicioPage from './InicioPage.vue';
import AquisicaoPage from './AquisicaoPage.vue';

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/inicio'),
      name: 'inicio_home',
      meta: { permissions: ['administrator', 'agent'] },
      component: InicioPage,
    },
    // 🧭 item 446: Meu Painel · Aquisição (administrador ou nó inicio.aquisicao)
    {
      path: frontendURL('accounts/:accountId/inicio/aquisicao'),
      name: 'inicio_aquisicao',
      meta: { permissions: ['administrator', 'agent'] },
      component: AquisicaoPage,
    },
  ],
};
