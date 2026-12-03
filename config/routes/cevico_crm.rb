# rubocop:disable Metrics/BlockLength
# 🔧 ROTAS CEVICO DO CRM (rodada 171 — facilitar as atualizações do Chatwoot)
# Chamado por `draw(:cevico_crm)` dentro de api/v1/accounts/:account_id
# (scope module: :accounts) no config/routes.rb — a posição/aninhamento
# continuam os mesmos; só o texto saiu do arquivo do upstream, que agora
# fica quase intocado no merge. Tudo aqui vira /api/v1/accounts/:id/crm/…
namespace :crm do
  # 🏢 Meus negócios (21/10): lançador do dono — lista + link de entrada por SSO
  resources :negocios, only: [:index], param: :chave do
    member { post :login }
  end
  resources :campaigns, only: [:index, :show, :create, :destroy] do
    member do
      post :send_now
      post :schedule
      post :pause # ⏸ R3 da auditoria (#415): pausar envio / cancelar agendamento
      get :results
    end
    collection do
      post :preview_audience
      get :templates
    end
  end
  # 📣 item 381: plano de reativação em fatias (uma mãe por conta)
  resource :reactivation_plan, only: [:show, :update] do
    post :simulate
    post :activate
    post :pause
    post :run_now
    # 🎛️ item 382: controle do lote
    get :preview_next
    post :send_batch
    get :queue
    get :batches
  end
  # 🧪 item 383: segmentação da base + testes de mensagem
  resources :segments, only: [:index, :show, :create, :update, :destroy] do
    collection do
      get :base
      post :preview
      get :dashboard
    end
    member do
      post :start
      post :pause
      post :tick_now
      get :results
      get :members
      post :escalar
    end
  end
  resources :message_automations, only: [:index, :create, :update, :destroy] do
    member { get :preview_eligible }
  end
  # 🗺️ Mensagens da jornada (item 168): regras + fila de envios
  resources :journey_messages, only: [:index, :create, :update, :destroy] do
    member do
      post :test_send
      post :plan_now
    end
    collection do
      post :preview
      get :settings, action: :settings_show
      get :map
      post :update_settings
    end
  end
  resources :journey_sends, only: [:index] do
    member do
      post :approve
      post :skip
      post :retry
    end
    collection do
      get :queue
      post :approve_all
    end
  end
  resources :followup_bots, only: [:index, :create, :update, :destroy] do
    post :ai_preview, on: :collection # item 315: exemplo da cutucada escrita pela IA
    # 🧠 13/10: follow-up inteligente (config da conta) + resultado por coluna
    get :smart, on: :collection
    put :smart, on: :collection, action: :update_smart
    get :results, on: :collection
    member { post :toggle } # chave de emergência — aberta às atendentes
  end
  resource :traffic_report, only: [:show]
  resource :ads_report, only: [:show], controller: 'ads_reports' do
    post :backfill
  end
  # Central de Criativos (item 172): gancho/corpo/CTA × métricas da Meta
  resources :creatives, only: [:index, :show], param: :ad_id do
    member do
      post :transcribe
      get :timeline
      post :share # item 287: link só de leitura da análise
    end
    collection do
      get :assets
      get :history
      post :sync
      post :load_history
      post :transcribe_videos
      get :sync_status
      get :export
    end
  end
  # 💬 item 298: conversa mais recente do paciente para o popup (Agenda, Espaço do Paciente, botão direito)
  resource :patient_chat, only: [:show], controller: 'patient_chats'
  resource :conversation_summary, only: [:show], controller: 'conversation_summaries' do
    post :analyze
    post :sales_help
    post :move_stage
    post :toggle_followup
    post :toggle_responder
    get :responder
    # 🛑 item 428: IA desligada DE VEZ para o paciente (todas as caixas, nada religa sozinho)
    post :ai_block
  end
  # Radar de Oportunidades: "Atender agora" tira o aviso da fila
  # (se o paciente seguir sem resposta, a próxima auditoria recoloca)
  post 'radar/attend', to: 'radar#attend'
  resources :forms, only: [:index, :create, :update, :destroy] do
    member do
      get :summary
      post :generate_insights
      get :preview_link
    end
  end
  resource :retro_labels, only: [] do
    post :preview
    post :apply
  end
  resource :batch_updates, only: [] do
    post :preview
    post :apply
  end
  resource :external_surgeries, only: [] do
    post :preview
    post :apply
    # 📄 planilha de fechamento (item 132): upload + prévia + aplicar
    post :preview_sheet
    post :apply_sheet
    # 🤖 IA acha "mesma pessoa escrita diferente" nos não-casados (item 154)
    post :ai_match_sheet
    # ↩️ desfazer a última importação (item 133)
    get :import_status
    post :undo_last
  end
  resource :label_replacements, only: [] do
    post :preview
    post :apply
  end
  resource :label_removals, only: [] do
    post :preview
    post :apply
  end
  # 🔁 item 448: voltas indevidas para "Envio de Orçamento" (histórico dos últimos meses)
  resource :stage_bounces, only: [:show] do
    post :apply
    post :undo
  end
  resource :contact_unification, only: [], controller: 'contact_unifications' do
    post :preview
    post :apply
  end
  # 🚪 item 420: PORTAL DE TERCEIROS (a única porta que um terceiro abre) e a
  # parte do administrador (criar, ajustar e encerrar acessos)
  resource :portal, only: [:show], controller: 'portal' do
    get :me
    post :appointments, action: :create
    patch 'appointments/:id', action: :update
  end
  resources :third_parties, only: [:index, :create, :update, :destroy] do
    member { post :invite }
  end
  resource :settings, only: [:show, :update] do
    post :test_n8n
    post :fetch_workflows
    post :update_meta_ads
    post :test_meta_ads
    post :update_ai
    post :test_ai
    # 🕶️ rodada 188: tela Sombra dos respondedores (o que a IA teria dito × o que foi dito)
    get :ai_shadow
    post :ai_shadow_rate
    post :ai_simulate
    # 📋 rodada 195: Agente de Ligação — "Ver quem ligaria hoje" (seleção em sombra, nada é discado)
    post :voice_shadow_run
    post :test_gemini
    get :llm_models # 🧠 22/11: modelos dos 3 fornecedores (Claude, ChatGPT, Gemini)
    post :test_llm # 🧠 22/11: testa um modelo de verdade
    post :test_openai # 🧠 item 399: chave do ChatGPT (motor dos atendentes)
    # 🧪 item 400: teste A/B de motor do atendente (config + placar)
    get :ai_experiment
    post :save_ai_experiment
    # 🧭 23/11: motor por coluna do CRM (um modelo de IA para cada coluna que o atendente lê)
    get :ai_stage_models
    post :save_ai_stage_models
    # 🧑‍🏫 item 414: consultor superior (segunda opinião de um motor mais forte nos gatilhos do sistema)
    get :ai_consultant
    post :save_ai_consultant
    # Estúdio do Copywriter: conteúdo multi-formato (carrossel, reels...)
    post :copywriter_content
    post :update_google_ads
    post :test_google_ads
    # 🎯 item 371: conversões direto no Google Ads (gclid)
    post :prepare_google_ads
    post :test_google_ads_api
    post :test_search_console
    post :update_sheets
    post :test_sheets
    # OftalmoFácil: conexão nativa (endereço + chave)
    post :update_oftalmofacil
    # 🏥 item 157: testar a conexão só-leitura + sincronizar agora
    post :test_oftalmofacil
    post :sync_oftalmofacil
    # 📞 item 167: ligações nativas (config + ligar na Meta + estado)
    post :update_calls
    post :enable_calls_at_meta
    get :calls_meta_status
    # 🤖📞 item 169: agente de ligação (ElevenLabs) — config, teste,
    # sincronizar agente/ferramentas/webhook, contas WhatsApp, vozes, estado
    post :update_voice
    post :test_voice
    post :sync_voice
    get :voice_whatsapp_accounts
    get :voice_voices
    get :voice_state
    post :update_agenda
    get :agenda_ai_preview # item 307: regras e vagas que a IA recebe
    post :update_blocked_days # item 267: qualquer pessoa da equipe fecha/reabre dias
    post :update_agenda_locks # item 366: cadeado de horário e fechar médico (nó agenda.bloqueios)
    post :agenda_backfill
    # Configurações → Domínio (público das páginas/formulários)
    get :public_domain
    post :update_public_domain
    post :update_public_hub
    post :update_public_tracking
    post :check_public_domain
    post :sync_scheduler_stages
    post :sync_agent_stages
    post :sales_insights
    post :radar_scan
    post :run_mentor
    # 🌾 Colheitadeira da Base + 📊 Gestor Autônomo (item 128)
    get :harvest_status
    post :harvest_preview
    post :harvest_approve
    post :harvest_pause
    post :harvest_resume
    post :harvest_skip_lead
    post :harvest_send_now
    post :run_manager
    # 🎓 Auditor de Conversas (item 130)
    post :run_auditor
    get :auditor_summary
    # 🎨 Criativo Perpétuo (item 131)
    post :run_creative
    get :creative_state
    post :creative_review
    get :ai_usage
    # concessão de acessos por atendente (allow-list, admin)
    post :update_agent_grants
    # 🔐 rodada 334: acessos em árvore (ver × editar), papéis, unidades, empresa
    get :access_admin
    post :update_agent_access
    post :update_access_roles
    post :update_company
    # tabela de preços oficial (Espaço do Paciente + prompts da IA)
    post :update_price_table
    # investimento mensal por caixa (ROI/CAC do Dashboard CRM)
    post :update_inbox_investments
    # 📣 item 380: mensagens prontas da Reativação de fim de ano (ler = time; editar = campanhas)
    get :reactivation_messages
    post :update_reactivation_message
  end
  # ✍️ rodada 191: orientações dos atendentes de IA + histórico do Roteiro (só admin)
  resources :agent_guidances, only: %i[index create update destroy], controller: 'agent_guidances' do
    member do
      post :apply
      post :ignore
      post :reopen
    end
  end
  resources :script_versions, only: [:index], controller: 'script_versions' do
    member { post :restore }
  end
  # 🎓 item 389: Motor de Educação (lê as conversas de ontem, sugere aprendizados)
  resource :education_engine, only: [:show, :update], controller: 'education_engines' do
    put :rules
    post :run_now
  end
  # Feedback de bugs do time (vira card 🐞 no board do admin)
  resources :bug_reports, only: [:create], controller: 'bug_reports'
  # Páginas públicas (ambiente Páginas)
  resources :pages, only: [:index, :create, :update, :destroy], controller: 'pages' do
    # agente copywriter escreve a página inteira em seções
    # (item 111: geração roda em segundo plano — start + status)
    collection do
      post :generate
      post :generate_start
      get :generate_status
      post :upload_image
    end
    # estúdio de copy: comentários do time na página
    member do
      post :add_comment
      post :delete_comment
      # item 395: redirecionamento permanente (301) para outra página
      post :set_redirect
      post :undo_redirect
    end
  end
  # Resultados de tráfego das Páginas: origem (Google/SEO/Meta) →
  # visitas → cliques → leads (Protocolo) → agendou → cirurgia
  resource :pages_report, only: [:show], controller: 'pages_reports' do
    # item 329: coleção de insights + sugestões da IA para otimizar a página
    post :save_insight
    post :remove_insight
    post :ai_suggestions
    # 16/10: foto nova do Search Console agora (botão "Atualizar agora")
    post :search_console_refresh
    # 02/11: QUEM SÃO os leads do período (nome, página, origem, caixa, conversa)
    get :leads
  end
  # Análise de Páginas + montador de funis (PÁGINAS PRO, admin)
  resource :pages_dashboard, only: [:show], controller: 'pages_dashboards' do
    # 🌪 Montador de Funis (item 60): fontes de captação
    post :save_funnel_sources
  end
  # Planejamento de conteúdos (workflow kanban de marketing)
  resources :content_items, only: [:index, :create, :update, :destroy] do
    # renovar o ambiente: publicados → coluna oculta (item 95)
    collection { post :archive_published }
  end
  # 🪝 item 397: Banco de Ganchos (gancho → história → oferta)
  scope 'copy_bank', controller: 'copy_bank', as: 'copy_bank' do
    get '/', action: :index
    post :blocks, action: :create_block
    patch 'blocks/:id', action: :update_block
    delete 'blocks/:id', action: :destroy_block
    post 'blocks/:id/use', action: :use_block
    get :drafts, action: :drafts
    post :drafts, action: :create_draft, as: :create_draft
    patch 'drafts/:id', action: :update_draft
    delete 'drafts/:id', action: :destroy_draft
    post :generate_hooks, action: :generate_hooks
    post :generate_copy, action: :generate_copy
  end
  # Ambiente Pessoas: DISC + desenvolvimento pessoal + feedbacks
  resource :people, only: [:show], controller: 'people' do
    post :save_disc
    post :save_goals
    post :save_assessment
    post :save_life
  end
  # Painel de Metas (admin cria; time acompanha)
  resource :goal_plans, only: [:show], controller: 'goal_plans' do
    post :upsert
    post :add_note
    post :delete_note
    post :update_routines
  end
  # Ferramentas de Fechamento (script + mapa de objeções)
  resource :closing_tools, only: [:show], controller: 'closing_tools' do
    post :update_script
    post :generate_map
  end
  # Dashboard Google (Ads + GA4): conversões enviadas + integração
  resource :google_dashboard, only: [:show], controller: 'google_dashboards'
  # Gestão Financeira (receitas, custos, tributos, investimentos) — só admin
  resource :finance, only: [:show], controller: 'finance' do
    post :create_entry
    post :update_entry
    post :delete_entry
    get :compare
    # 🏥 item 157: lucratividade real das cirurgias (OftalmoFácil)
    get :profitability
  end
  # Ferramentas da Academia (item 77): time lê, admin escreve
  resources :team_tools, only: [:index, :create, :update, :destroy], controller: 'team_tools'
  # Estoque (item 68): dashboard/CRUD são área financeira;
  # lookup + pedido são do fluxo clínico (abertos ao time)
  resource :stock, only: [:show], controller: 'stock' do
    post :create_item
    post :update_item
    post :delete_item
    get :lookup
    post :create_order
    post :update_order
    post :delete_order
  end
  # Painel Estratégico (a empresa por pilares) — só admin
  resource :strategy, only: [:show], controller: 'strategy' do
    post :create_pillar
    post :update_pillar
    post :delete_pillar
    post :create_item
    post :update_item
    post :delete_item
    # 🏭 Desenho do Processo (item 59)
    post :save_processes
    # 🧭 Painel do Empresário (quadro de gestão do dono)
    post :save_business_board
  end
  # Central do Paciente: espaço do paciente + anotações do médico
  resources :patients, only: [:show], controller: 'patients' do
    member { post :update_profile }
    # 🔎 item 346: a busca que puxa o paciente (todas as barras de pesquisa)
    collection do
      get :search
      get :phone_owner
    end
    resources :clinical_notes, only: [:index, :create, :update, :destroy], controller: 'clinical_notes'
  end
  # 🔔 item 346: Notificações sobre agendamentos (divergências para conferir)
  resources :appointment_alerts, only: [:index], controller: 'appointment_alerts' do
    collection do
      get :count
      post :merge
      post :not_same
      post :move_task
      post :rename
      post :reviewed
    end
  end
  # 📝 notas dos pacientes (item 211): recados rápidos sobre um paciente,
  # de Tarefas / Meu Painel (a mesma Note do contato)
  resources :patient_notes, only: [:index, :create, :destroy], controller: 'patient_notes'
  resource :home, only: [:show], controller: 'home' do
    # popup de prioridade máxima do Radar (checagem leve) e
    # pausa manual do radar pela atendente (com registro)
    get :radar_ping
    post :toggle_radar
    # cesto de indicadores c/ série + período anterior (item 141)
    get :kpis
    # 🧭 item 337: VISÃO GERAL (as 14 perguntas) — dinheiro e médicos só p/ admin
    get :overview
    # 🧭 item 394: jornada do paciente com linha e base de comparação por etapa
    get :journey
    # 💙 item 438: satisfação do pós-operatório no período (pela data da resposta)
    get :satisfaction
    # 🎂 item 331: aniversário da pessoa logada
    post :birthday
  end
  # 🧭 item 446: origem em todos os indicadores + Meu Painel · Aquisição (campanhas e R$)
  resource :acquisition, only: [], controller: 'acquisition' do
    get :origin
    get :board
    get :detail
  end
  resource :campaigns_dashboard, only: [:show], controller: 'campaigns_dashboards'
  resource :automations_dashboard, only: [:show], controller: 'automations_dashboards'
  resource :doctors_dashboard, only: [:show], controller: 'doctors_dashboards' do
    # 🩺 Ambiente do médico (item 104): perfis de gestão — só admin
    post :save_profiles
  end
  resource :agents_dashboard, only: [:show], controller: 'agents_dashboards'
  # 🎧 item 455: Dashboard dos Agentes 2.0 (monitoramento a fundo de cada atendente, tecnologia da LIFE)
  resource :team_monitor, only: [:show], controller: 'team_monitors'
  # Dashboard dos AGENTES DE IA (item 85, só admin)
  resource :ai_dashboard, only: [:show], controller: 'ai_dashboards'
  # 🆚 Comparativo de caixas de entrada (item 413): a turma de cada caixa lado a lado
  resource :inbox_comparison, only: [:show], controller: 'inbox_comparisons' do
    # 📈 item 418: mini gráficos de linha por caixa, campanha e criativo
    get :lines
    # 📍 item 419: marcos de teste (a caixa comparada com ela mesma)
    get :marks
    post :mark
    post :unmark
  end
  # 🧪 Laboratório de atendimento (item 403, só admin): comparação dos testes A/B dos atendentes
  resource :attendance_lab, only: [:show], controller: 'attendance_labs' do
    post :finish
    post :copy_script
    post :mark          # 📍 24/11: marco do atendimento (antes × depois)
    post :unmark
    post :restore_point # 🔙 24/11: volta ao atendimento de antes de 24/11
  end
  # 💸 Gasto do WhatsApp (item 303, só admin): fatura da Meta + quem gastou
  resource :whatsapp_spend, only: [:show], controller: 'whatsapp_spends' do
    post :rates
    post :sync
  end
  # 📨 item 391 (11/11): criar mensagem modelo e pedir a aprovação à Meta nos números escolhidos (só admin)
  resources :whatsapp_templates, only: [:create]
  # 🚦 Saúde do WhatsApp (16/10): números, modelos, quem não quer receber, silêncio
  resource :whatsapp_health, only: [:show], controller: 'whatsapp_healths' do
    post :settings
    post :unmark
    post :confirm
    post :scan
  end
  # 🖐️ item 320: envio manual do lembrete de confirmação (o lembrete inteiro ou um paciente)
  post 'appointment_reminders/run', to: 'appointment_reminders#run'
  # 🏷️ Fontes de pacientes (item 322, só admin): cadastro + retrato do carimbo + carimbar o passado
  resources :sources, only: [:index, :create, :update] do
    collection do
      post :backfill
      # 🧩 item 344: pré-definição das colunas do funil do Oftalmofácil (prévia × aplicar)
      get :funnel_preset
      post :funnel_preset, action: :apply_funnel_preset
    end
  end
  # 💰 Financeiro & CAC (item 318): CAC de anúncios × total, canais, campanhas
  resource :acquisition_cost, only: [:show], controller: 'acquisition_costs' do
    get :timeline # 📈 custo por fonte ao longo do tempo + faturamento × etapas
  end
  # 📄 Agente de Páginas (item 353): placar, pódio, linha do tempo e fila de recomendações das páginas
  resource :page_agent, only: [:show], controller: 'page_agent' do
    get :timeline
    get :steps
    post :decide
    post :manual
    post :run
  end
  # 🎯 Agente de Campanhas (item 352): leitura Meta+Google, nossa média, recomendações, parâmetros, ficha de subida
  resource :campaign_agent, only: [:show], controller: 'campaign_agent' do
    post :params, action: :update_params
    post :decide
    post :apply
    post :manual
    post :run
    post :brief, action: :plan_brief
    post :launch
    post :remove_brief
  end
  resource :agenda_dashboard, only: [:show], controller: 'agenda_dashboards'
  # 📅 Painel de Agendamentos (item 200): marcadas/remarcadas/canceladas no período
  get 'appointments/feed', to: 'appointments#feed'
  get 'appointments/stage_entries', to: 'appointments#stage_entries'
  # 🔎 item 433: vigia do agendamento ("Quase agendou" na tela de Agendamentos + configuração)
  resource :scheduling_watch, only: [:show, :update], controller: 'scheduling_watches' do
    post :mark
    post :scan
    post :radar_pass # 📡 item 434: "Passar agora" do radar do agendamento
  end
  # 🚦 item 439: Conversas 2.0 — triagem de toda conversa da 1ª fase em uma fila
  resource :triage, only: [:show], controller: 'triages' do
    get :rows
    post :mark
    get :ia, action: :analytics # 🤖 item 439 (retorno de 30/11): a IA no atendimento
  end
  # 🎯 item 402: fila das Indicações cirúrgicas (quem compareceu e espera a resposta do médico)
  # ✉️ item 410: mensagem modelo pré-preenchida depois da decisão (boa notícia / sem indicação)
  resources :surgery_indications, only: [:index, :update] do
    collection do
      get :message_models
      post :request_model
    end
    member do
      get :message
      post :send_message
    end
  end
  # 📊 item 459: Pesquisa de satisfação (NPS) enviada à mão
  resource :satisfaction_survey, only: [:show] do
    get :preview
    post :deliver
  end
  # 🌪️ item 271: funil de aquisição por turma + da porta pra dentro (Gestor)
  get 'funnels/acquisition', to: 'funnels#acquisition'
  get 'funnels/clinic', to: 'funnels#clinic'
  # 🏥 ambiente Oftalmofácil dentro do sistema (item 229): espelho do hub, só leitura
  get 'oftalmofacil/overview', to: 'oftalmofacil#overview'
  get 'oftalmofacil/items', to: 'oftalmofacil#items'
  get 'oftalmofacil/patients', to: 'oftalmofacil#patients'
  get 'oftalmofacil/items/:id', to: 'oftalmofacil#show'
  # ponta 2 e 3 (22/10): casamento dos pacientes + cards em Cirurgia Agendada
  get 'oftalmofacil/matching', to: 'oftalmofacil#matching'
  get 'oftalmofacil/surgery_cards', to: 'oftalmofacil#surgery_cards'
  # 🔎 item 249: conferência de um dia (hub × Agenda) + trazer o que faltou
  get 'oftalmofacil/day_check', to: 'oftalmofacil#day_check'
  post 'oftalmofacil/reconcile_day', to: 'oftalmofacil#reconcile_day'
  # 📞 Ligações nativas de WhatsApp (item 167): lista/atender/recusar/
  # desligar/gravação/transcrição, ligar p/ o paciente e o dashboard
  resources :calls, only: [:index, :show], controller: 'calls' do
    member do
      post :accept
      post :reject
      post :hangup
      post :recording
      post :transcribe
      post :returned
    end
    collection do
      get :dashboard
      get :overview
      get :export
      get :lock # 🔒 item 325: ligação perdida travando a tela de quem responde por ela
      post :initiate
      post :request_permission
      get :permission_status
    end
  end
  # 🤖📞 item 169: campanhas de ligação (a assistente virtual liga p/ o público)
  resources :call_campaigns, only: [:index, :show, :create, :update, :destroy], controller: 'call_campaigns' do
    member do
      post :start
      post :pause
      post :resume
    end
    collection { post :preview_audience }
  end
  # 🗺️ item 170: mapa de fluxos dos agentes/automações (Mermaid + estado ao vivo)
  resources :flows, only: [:index, :show], controller: 'flows', param: :key
  resources :pipelines, only: [:index, :show, :create, :update, :destroy] do
    resources :stages, only: [:index, :create, :update, :destroy] do
      collection { post :reorder }
      # 🧹 auditoria 12/10 (#288): apaga a coluna movendo TODOS os cards (transação)
      member { delete :destroy_moving_to }
      resources :automations, only: [:index, :create, :update, :destroy] do
        member { post :trigger }
      end
    end
    resources :contacts, only: [:index, :create, :update, :destroy] do
      member do
        get  :history
        post :trigger_label_change
        post :detect_value
        post :start_conversation
      end
      collection do
        post :detect_values_bulk
      end
    end
    resource :dashboard, only: [:show] do
      # PRO MAX (item 129): séries diárias p/ o estúdio de análise
      get :pro_series
      # lista de resgate das perdas por motivo (item 145)
      get :loss_contacts
    end
  end
end
# 🔔 Rodada 7 "Fôlego" (#301): o número dourado de Tarefas na barra lateral
# — só a contagem, sem baixar a lista. Fica FORA do namespace :crm, então a
# URL é /api/v1/accounts/:id/tasks/alert_count (controller de Tarefas)
get 'tasks/alert_count', to: 'tasks#alert_count'
# rubocop:enable Metrics/BlockLength
