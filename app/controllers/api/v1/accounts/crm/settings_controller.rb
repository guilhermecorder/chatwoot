class Api::V1::Accounts::Crm::SettingsController < Api::V1::Accounts::BaseController
  include Crm::AccessControl
  # 🤖📞 item 169: ações do Agente de Ligação (ElevenLabs) vivem no concern
  include Crm::VoiceAgentSettings
  include Crm::ResolvesPeriod # item 321: régua padrão no gasto da IA

  # 🍎🍊 paletas do Meu Painel (rodada 162): iMac G3 + frutas da Apple; e os
  # blocos da tela que aceitam paleta própria — só chaves conhecidas entram
  # ♿ item 423 (26/11, daltonismo do Dr. Henrique): as 6 cores do círculo +
  # as antigas (escolha já salva continua valendo; a tela leva para a cor nova
  # mais parecida) e as 3 MISTURAS (modo 'mix')
  PALETTE_KEYS = %w[amarelo azul vermelho verde laranja roxo
                    bondi blueberry strawberry lime tangerine grape graphite
                    limao melancia uva kiwi coco pessego cereja abacate mirtilo].freeze
  PALETTE_MIX_KEYS = %w[primarias secundarias todas].freeze
  # escopos de paleta dos Relatórios/Dashboards (rodada 163) — além dos painéis
  REPORT_PALETTE_SCOPES = %w[report:crm report:campanhas report:funil report:medicos report:agentes
                             report:agenda report:meta report:google report:whatsapp report:etiquetas
                             report:criativos crm:chamadas crm:jornada crm:paginas crm:formularios crm:tarefas
                             crm:agendamentos crm:oftalmofacil report:paginas].freeze
  # 🎨 item 387 (04/11, "está tudo travado no strawberry"): a lista acima
  # parou no tempo — 13 telas novas (Segmentação, Tráfego, Fluxos, Gasto do
  # WhatsApp, Acessos…) tinham a escolha "para todo mundo" jogada fora em
  # silêncio e voltavam para a cor do dia. Agora vale QUALQUER tela com nome
  # seguro ("report:segmentacao", "crm:sources", "automations") e '*' = TODAS
  # as telas (padrão da clínica para quem não escolheu nada).
  PALETTE_SCOPE_PATTERN = /\A(?:\*|[a-z0-9_]{1,30}(?::[A-Za-z0-9_-]{1,40})?)\z/
  PALETTE_SCOPES_PER_REQUEST = 60 # "tirar a cor própria de todas as telas" manda várias de uma vez

  # integração/config sensível = admin (ou área concedida). A leitura (show)
  # continua aberta à equipe, mas desde a Rodada 2 da auditoria (12/10) o JSON
  # é montado POR PAPEL: quem não tem a área "settings" recebe só o que as
  # telas do dia a dia usam (ver team_settings_json).
  # 🧹 item 214: como as atendentes veem os cartões de Conversas
  LIST_CLEAN_MODES = %w[full no_stage clean].freeze
  # item 239: "quantos indicadores eu quiser" no Meu Painel (antes: 40 no total)
  KPI_LAYOUT_MAX = 200
  # Rodada 2 (achado #338): chaves que o rascunho de um agente nunca guarda
  DRAFT_SECRET_KEYS = %w[page_access_token api_key gemini_api_key openai_api_key access_token api_secret].freeze
  # Rodada 2 (achados #295/#337): o que sai (ou fica) no GET settings da equipe sem a área "settings"
  TEAM_HIDDEN_KEYS = %i[agent_permissions price_table scheduler_log team_roles
                        appointment_reminders_state nps_survey_state
                        n8n_base_url n8n_workflows n8n_workflows_fetched_at n8n_api_key_configured].freeze
  TEAM_AI_KEYS = %i[configured gemini_key_set live_enabled opportunity_alerts_count opportunity_last_run_at].freeze
  TEAM_AGENT_KEYS = %i[enabled stage_ids inbox_ids inbox_id mode live_days hours_start hours_end
                       no_card after_booking_stage_id handoff_inbox_id].freeze
  TEAM_OFTALMOFACIL_HIDDEN = %i[base_url key_set db_host db_port db_name db_user db_password_set last_error].freeze
  TEAM_VOICE_KEYS = %i[enabled configured permission_template handoff_inbox_id whatsapp_number persona_name].freeze

  ADMIN_SETTINGS_ACTIONS = %i[
    update test_n8n fetch_workflows update_meta_ads test_meta_ads update_ai test_ai test_gemini test_openai llm_models test_llm
    ai_experiment save_ai_experiment
    update_google_ads test_google_ads test_search_console update_sheets test_sheets
    prepare_google_ads test_google_ads_api
    update_oftalmofacil test_oftalmofacil sync_oftalmofacil
    update_calls enable_calls_at_meta calls_meta_status
    update_voice test_voice sync_voice voice_whatsapp_accounts voice_voices voice_state
    update_public_domain check_public_domain sync_scheduler_stages sync_agent_stages
    sales_insights radar_scan run_mentor copywriter_content
    update_inbox_investments
    harvest_status harvest_preview harvest_approve harvest_pause harvest_resume
    harvest_skip_lead harvest_send_now run_manager run_auditor auditor_summary
    run_creative creative_state creative_review
    ai_usage
  ].freeze
  before_action -> { require_capability(:settings) }, only: ADMIN_SETTINGS_ACTIONS
  # 🔐 rodada 334: nós mais finos da árvore para o que não é "integração"
  before_action -> { require_access('agenda.configuracao', :edit) }, only: %i[update_agenda agenda_backfill agenda_ai_preview]
  # item 366: fechar/reabrir dia, horário e médico = nó "Fechar e reabrir dias"
  before_action -> { require_access('agenda.bloqueios', :edit) }, only: %i[update_blocked_days update_agenda_locks]
  before_action -> { require_access('configuracoes.precos', :edit) }, only: [:update_price_table]
  # 📣 item 380: editar as mensagens prontas da Reativação = quem cria/dispara campanhas
  before_action -> { require_access('automacoes.campanhas', :edit) }, only: [:update_reactivation_message]
  # Rodada 2: ler o domínio público = nó "Domínio público" da árvore (só admin)
  before_action -> { require_access('configuracoes.dominio', :view) }, only: [:public_domain]
  # conceder acesso NUNCA é delegável (evita escalada de privilégio): só admin
  before_action :require_administrator!, only: %i[update_agent_grants update_agent_access update_access_roles access_admin update_company]

  # 🔐 Rodada 2 (achados #295/#337): a MESMA rota serve admin e equipe, mas
  # quem não tem a área "settings" recebe o JSON enxuto — sem Roteiro, prompts,
  # concessões dos colegas, preços, registros com nome de paciente nem dados
  # da conexão do hub. A filtragem é no servidor; a tela não precisa mudar.
  def show
    full = settings_json(crm_settings)
    render json: crm_can?(:settings) ? full : team_settings_json(full)
  end

  # POST update_agent_grants — admin configura os acessos de UM atendente.
  # body: { user_id:, grants: ["reports",...], menu: ["crm","tasks",...] }
  # - grants: áreas administrativas CONCEDIDAS (allow-list, vale na API)
  # - menu: itens do dia a dia visíveis no menu dela(e) (só visual)
  # Mescla por usuário no servidor — nunca sobrescreve os demais.
  def update_agent_grants
    user_id = params[:user_id].to_s
    return render json: { error: 'Informe o atendente.' }, status: :unprocessable_entity if user_id.blank?

    perms = crm_settings.agent_permissions || {}

    if params.key?(:grants)
      valid = Array(params[:grants]).map(&:to_s) & Crm::AccessControl::CAPABILITIES
      grants = perms['grants'] || {}
      valid.empty? ? grants.delete(user_id) : grants[user_id] = valid
      perms['grants'] = grants
    end

    if params.key?(:menu)
      valid_menu = Array(params[:menu]).map(&:to_s) & Crm::AccessControl::DAY_MENU_ITEMS
      menu = perms['menu'] || {}
      # padrão (sem registro) = DAY_MENU_DEFAULT; gravar lista própria só
      # quando for diferente do padrão mantém o banco enxuto
      if valid_menu.sort == Crm::AccessControl::DAY_MENU_DEFAULT.sort
        menu.delete(user_id)
      else
        menu[user_id] = valid_menu
      end
      perms['menu'] = menu
    end

    # quais RELATÓRIOS o atendente vê (item 62): lista vazia/ausente = todos
    if params.key?(:report_keys)
      keys = Array(params[:report_keys]).map(&:to_s).first(40)
      report_keys = perms['report_keys'] || {}
      keys.empty? ? report_keys.delete(user_id) : report_keys[user_id] = keys
      perms['report_keys'] = report_keys
    end

    crm_settings.update!(agent_permissions: perms)
    render json: { grants: perms['grants'] || {}, menu: perms['menu'] || {},
                   report_keys: perms['report_keys'] || {} }
  end

  # ── 🔐 rodada 334: ACESSOS EM ÁRVORE (ver × editar, papéis, unidades) ──
  # GET access_admin — tudo que a tela Acessos precisa (admin): catálogo,
  # papéis, cada pessoa com marcação própria + nível efetivo + unidades.
  def access_admin
    render json: Cevico::Access.admin_payload(Current.account)
  end

  # POST update_agent_access — a marcação de UMA pessoa.
  # body: { user_id:, tree: { 'crm' => 'edit', 'relatorios.medicos' => 'none' },
  #         role_id: 'r_ab12' | nil, units: ['paulista'], reset: true }
  # Só chaves do catálogo e níveis none|view|edit entram; o que não vier
  # na marcação herda do pai/papel/padrão. `reset` apaga a marcação própria.
  def update_agent_access # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/PerceivedComplexity
    user_id = params[:user_id].to_s
    return render json: { error: 'Informe a pessoa.' }, status: :unprocessable_entity if user_id.blank?
    unless Current.account.account_users.exists?(user_id: user_id)
      return render json: { error: 'Essa pessoa não é desta empresa.' }, status: :unprocessable_entity
    end

    perms = (crm_settings.agent_permissions || {}).dup
    tree_all = (perms['tree'] || {}).dup
    if ActiveModel::Type::Boolean.new.cast(params[:reset])
      tree_all.delete(user_id)
    elsif params.key?(:tree)
      tree_all[user_id] = sanitize_access_tree(params[:tree])
    end
    perms['tree'] = tree_all

    if params.key?(:role_id)
      by_user = (perms['role_by_user'] || {}).dup
      role_id = params[:role_id].to_s
      if role_id.present? && Array(perms['roles']).any? { |r| r['id'].to_s == role_id }
        by_user[user_id] = role_id
      else
        by_user.delete(user_id)
      end
      perms['role_by_user'] = by_user
    end

    if params.key?(:units)
      units_all = (perms['units'] || {}).dup
      list = Array(params[:units]).map(&:to_s) & cevico_company.unit_keys
      list.empty? ? units_all.delete(user_id) : units_all[user_id] = list
      perms['units'] = units_all
    end

    crm_settings.update!(agent_permissions: perms)
    render json: Cevico::Access.admin_payload(Current.account)
  end

  # POST update_access_roles — a lista inteira de papéis da empresa.
  # body: { roles: [{ id?, name, hint, tree: {...}, units: [] }] }
  # Papel apagado some das pessoas que o usavam (elas voltam ao padrão).
  def update_access_roles # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    perms = (crm_settings.agent_permissions || {}).dup
    roles = Array(params[:roles]).first(30).filter_map do |raw|
      raw = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
      name = raw['name'].to_s.strip[0, 60]
      next if name.blank?

      {
        'id' => raw['id'].to_s.match?(/\Ar_[a-z0-9]{4,12}\z/) ? raw['id'].to_s : "r_#{SecureRandom.alphanumeric(6).downcase}",
        'name' => name,
        'hint' => raw['hint'].to_s.strip[0, 200],
        'tree' => sanitize_access_tree(raw['tree']),
        'units' => Array(raw['units']).map(&:to_s) & cevico_company.unit_keys
      }
    end
    ids = roles.pluck('id')
    perms['roles'] = roles
    perms['role_by_user'] = (perms['role_by_user'] || {}).select { |_uid, rid| ids.include?(rid.to_s) }
    crm_settings.update!(agent_permissions: perms)
    render json: Cevico::Access.admin_payload(Current.account)
  end

  # POST update_company — Identidade da empresa (nome, ramo, vocabulário,
  # unidades, assistente, módulos, domínio/hub/rastreio próprios)
  def update_company
    company = Cevico::Company.save!(Current.account, params.fetch(:company, {}).permit!.to_h)
    render json: { company: company.to_h, access: Cevico::Access.for(Current.account, Current.user, account_user: Current.account_user).to_h }
  end

  def update
    # bloqueios de acesso por agente: só administradores podem alterar
    if params.key?(:agent_permissions) && !Current.account_user.administrator?
      return render json: { error: 'Apenas administradores podem alterar acessos.' }, status: :forbidden
    end

    crm_settings.update!(settings_params)
    render json: settings_json(crm_settings)
  end

  # POST update_price_table — Tabela de preços oficial (Configurações →
  # Tabela de preços). Alimenta o Espaço do Paciente e os prompts da IA.
  def update_price_table
    # 🔢 Rodada 5 (#401): procedimento sem preço (vazio/R$ 0) NÃO é gravado —
    # virava "R$ 0" no prompt da IA e no Espaço do Paciente. Promoção R$ 0 ou
    # maior que o preço vira "sem promoção"; a unidade é campo próprio.
    rows = Array(params[:items]).first(60).select { |raw| raw.respond_to?(:permit) }.map do |raw|
      Cevico::PriceList.sanitize_row(raw.permit(:group, :name, :price, :promo_price, :unit))
    end
    # linha com nome mas sem preço, sem unidade ou com grupo × unidade em
    # contradição: recusa a tabela inteira e diz o que corrigir
    problems = rows.filter_map(&:last)
    if problems.any?
      return render json: { error: "Corrija antes de salvar — #{problems.join('; ')}." },
                    status: :unprocessable_entity
    end

    items = rows.filter_map(&:first)

    # Rodada 4 (#413): grava só esta chave, sob trava — nunca a coluna inteira
    price_table = { 'items' => items, 'updated_at' => Time.current.iso8601 }
    Cevico::SettingMerge.merge!(crm_settings, :agenda_config) { |cfg| cfg.merge('price_table' => price_table) }
    render json: { price_table: price_table }
  end

  # POST update_inbox_investments — investimento em anúncios por caixa de
  # entrada (Dashboard CRM → Resultados por caixa). Dois modos por caixa:
  # manual (R$/mês, proporcional aos dias do período) ou meta_auto (gasto
  # REAL do período puxado da conta de anúncios do Meta já integrada).
  # body: { investments: { "12" => { mode: 'manual', monthly: 1500 },
  #                        "15" => { mode: 'meta_auto' } } }
  def update_inbox_investments
    investments = sanitized_investments
    # Rodada 4 (#413): mexe só nas chaves recebidas, sob trava e em cima da foto fresca
    cfg = Cevico::SettingMerge.merge!(crm_settings, :agenda_config) do |fresh|
      fresh['inbox_investments'] = investments
      apply_capture_inboxes(fresh)
      fresh
    end
    render json: { inbox_investments: investments, capture_inbox_ids: cfg['capture_inbox_ids'] }
  end

  # 📣 item 380 (03/11): mensagens prontas da Reativação de fim de ano
  # (config/cevico/reativacao_fim_de_ano.yml) já com as edições da conta por
  # cima — leitura livre para o time; a tela mostra, copia e (quem edita
  # campanhas) altera cada mensagem.
  def reactivation_messages
    render json: Cevico::ReactivationMessages.payload(Current.account)
  end

  # POST update_reactivation_message — params: id, texto, titulo (opcional);
  # reset=1 apaga a edição e volta ao original do YAML
  def update_reactivation_message
    id = params[:id].to_s
    return render json: { error: 'Mensagem não encontrada.' }, status: :not_found unless Cevico::ReactivationMessages.find_message(id)

    error = reactivation_apply!(id)
    return render json: { error: error }, status: :unprocessable_entity if error

    render json: { message: Cevico::ReactivationMessages.message_payload(Current.account, id) }
  end

  # grava (ou restaura) e devolve a mensagem de erro — nil quando deu certo
  def reactivation_apply!(id)
    if ActiveModel::Type::Boolean.new.cast(params[:reset])
      Cevico::ReactivationMessages.reset!(crm_settings, id: id)
      return nil
    end

    texto = params[:texto].to_s.strip
    max = Cevico::ReactivationMessages::TEXT_MAX
    return "A mensagem precisa ter de 1 a #{max} caracteres." unless texto.length.between?(1, max)

    titulo = params[:titulo].to_s.strip.first(Cevico::ReactivationMessages::TITLE_MAX)
    Cevico::ReactivationMessages.save!(crm_settings, id: id, texto: texto, titulo: titulo, user: Current.user)
    nil
  end

  def sanitized_investments
    valid_ids = Current.account.inboxes.pluck(:id).map(&:to_s)
    investments = {}
    (params[:investments] || {}).each do |inbox_id, raw|
      next unless valid_ids.include?(inbox_id.to_s)

      entry = sanitize_investment(raw)
      investments[inbox_id.to_s] = entry if entry
    end
    investments
  end

  # portas de entrada (caixas de captação): a régua da atribuição por
  # caixa — Dashboard, Meu Painel e automações usam a mesma lista
  def apply_capture_inboxes(cfg)
    return unless params.key?(:capture_inbox_ids)

    cfg['capture_inbox_ids'] = Array(params[:capture_inbox_ids]).map(&:to_i) & Current.account.inboxes.pluck(:id)
  end

  # aceita o formato novo {mode, monthly} e o legado (número puro = manual)
  def sanitize_investment(raw)
    if raw.respond_to?(:dig) # hash / ActionController::Parameters
      mode = %w[meta_auto google_auto].include?(raw[:mode].to_s) ? raw[:mode].to_s : 'manual'
      return { 'mode' => mode } unless mode == 'manual'

      monthly = raw[:monthly].to_f.round(2)
      monthly.positive? ? { 'mode' => 'manual', 'monthly' => monthly } : nil
    else
      value = raw.to_f.round(2)
      value.positive? ? { 'mode' => 'manual', 'monthly' => value } : nil
    end
  end

  def test_n8n
    s = crm_settings
    unless s.n8n_configured?
      render json: { success: false, message: 'URL e API Key não configurados.' }
      return
    end

    response = HTTParty.get(
      "#{s.n8n_base_url_clean}/api/v1/workflows?limit=1",
      headers: { 'X-N8N-API-KEY' => s.n8n_api_key, 'Accept' => 'application/json' },
      timeout: 10
    )

    if response.success?
      render json: { success: true, message: 'Conexão bem-sucedida com o n8n! ✓' }
    else
      render json: { success: false, message: "n8n respondeu com status #{response.code}. Verifique a URL e a API Key." }
    end
  rescue StandardError => e
    render json: { success: false, message: "Erro de conexão: #{e.message}" }
  end

  def fetch_workflows
    s = crm_settings
    unless s.n8n_configured?
      render json: { success: false, message: 'Configure a URL e a API Key primeiro.' }
      return
    end

    response = HTTParty.get(
      "#{s.n8n_base_url_clean}/api/v1/workflows?limit=100&active=true",
      headers: { 'X-N8N-API-KEY' => s.n8n_api_key, 'Accept' => 'application/json' },
      timeout: 15
    )

    unless response.success?
      render json: { success: false, message: "Erro ao buscar workflows: status #{response.code}" }
      return
    end

    raw_workflows = response.parsed_response['data'] || []

    workflows = raw_workflows.map do |w|
      # Tenta extrair o caminho do webhook do nó Webhook, se existir
      webhook_path = extract_webhook_path(w)
      {
        id: w['id'].to_s,
        name: w['name'],
        active: w['active'],
        webhook_url: webhook_path ? "#{s.n8n_base_url_clean}/webhook/#{webhook_path}" : nil
      }
    end

    s.update!(n8n_workflows: workflows, n8n_workflows_fetched_at: Time.current)
    render json: { success: true, workflows: workflows, count: workflows.size }
  rescue StandardError => e
    render json: { success: false, message: "Erro: #{e.message}" }
  end

  # ── Meta Ads ────────────────────────────────────────────────────────────────

  # parâmetros bom/atenção/ruim da Central de Criativos (item 172)
  def apply_creative_targets(cfg)
    cfg['creative_targets'] = Crm::CreativeTargets.sanitize(params[:creative_targets]) if params.key?(:creative_targets)
  end

  def update_meta_ads
    cfg = crm_settings.meta_ads_config || {}
    cfg['pixel_id']          = params[:pixel_id]          if params[:pixel_id].present?
    cfg['access_token']      = params[:access_token]      if params[:access_token].present?
    cfg['ad_account_id']     = params[:ad_account_id]     if params.key?(:ad_account_id)
    cfg['test_event_code']   = params[:test_event_code]   # pode ser blank
    # etapas do CRM que contam como conversão no relatório de anúncios
    cfg['conversion_stage_ids'] = Array(params[:conversion_stage_ids]).map(&:to_i) if params.key?(:conversion_stage_ids)
    apply_creative_targets(cfg)
    crm_settings.update!(meta_ads_config: cfg)
    render json: meta_ads_json(crm_settings)
  end

  # 📣 item 345 (14/10): testa o site E cada caixa do WhatsApp (conjunto da
  # conta), sempre com código de teste — resposta em lista, um por destino
  def test_meta_ads
    render json: Crm::MetaAdsTestService.new(account: Current.account).call
  end

  # ── 🌾 Colheitadeira da Base (item 128) ──────────────────────────────────────
  # A tela opera a colheita por aqui; o cron faz o mesmo caminho sozinho.

  def harvest_status
    render json: Crm::HarvestService.new(account: Current.account).results
  end

  def harvest_preview
    return render_harvest_busy if Crm::HarvestJob.busy?

    Crm::HarvestJob.perform_later(Current.account.id, 'preview')
    render json: { enqueued: true }
  end

  def harvest_approve
    render json: Crm::HarvestService.new(account: Current.account).approve!(Current.user)
  end

  def harvest_pause
    render json: Crm::HarvestService.new(account: Current.account).pause!
  end

  def harvest_resume
    render json: Crm::HarvestService.new(account: Current.account).resume!
  end

  def harvest_skip_lead
    render json: Crm::HarvestService.new(account: Current.account).skip_lead!(params[:contact_id])
  end

  def harvest_send_now
    return render_harvest_busy if Crm::HarvestJob.busy?

    Crm::HarvestJob.perform_later(Current.account.id, 'batch')
    render json: { enqueued: true }
  end

  # achado #44: com uma rodada em andamento o pedido é recusado AQUI, com aviso
  # na tela (409), em vez de a tela dizer "disparado" e nada sair
  def render_harvest_busy
    render json: { error: Crm::HarvestJob::BUSY_MESSAGE }, status: :conflict
  end

  # ── 📊 Gestor Autônomo (item 128): rodar agora ───────────────────────────────
  def run_manager
    Crm::AutoManagerJob.perform_later(Current.account.id)
    render json: { enqueued: true }
  end

  # ── 🎓 Auditor de Conversas (item 130) ───────────────────────────────────────
  def run_auditor
    Crm::ConversationAuditorJob.perform_later(Current.account.id)
    render json: { enqueued: true }
  end

  # ranking dos atendentes + falhas mais comuns do time (últimos N dias)
  # item 321: ?preset=… (régua padrão) vence o ?days= antigo
  def auditor_summary
    auditor = Crm::ConversationAuditorService.new(account: Current.account)
    if (range = standard_period_range)
      return render json: auditor.summary(from: range.first.to_date, to: range.last.to_date)
    end

    days = params[:days].to_i.clamp(1, 30)
    days = 7 if days.zero?
    render json: auditor.summary(days: days)
  end

  # ── 🎨 Criativo Perpétuo (item 131) ──────────────────────────────────────────
  def run_creative
    Crm::CreativeJob.perform_later(Current.account.id)
    render json: { enqueued: true }
  end

  def creative_state
    render json: Crm::CreativeService.new(account: Current.account).state
  end

  # body: { winner_index:, variation_index:, status: 'approved'|'rejected' }
  def creative_review
    result = Crm::CreativeService.new(account: Current.account)
                                 .review!(params[:winner_index], params[:variation_index], params[:status].to_s, Current.user)
    render json: result, status: result[:error] ? :unprocessable_entity : :ok
  end

  # ── Google Ads ───────────────────────────────────────────────────────────────

  def update_google_ads
    cfg = crm_settings.google_ads_config || {}
    cfg['measurement_id']  = params[:measurement_id]  if params[:measurement_id].present?
    cfg['api_secret']      = params[:api_secret]      if params[:api_secret].present?
    cfg['client_id']       = params[:client_id]       if params[:client_id].present?
    # Google Ads API: developer token (Central de API) + ID da conta
    cfg['developer_token'] = params[:developer_token] if params[:developer_token].present?
    cfg['customer_id']     = params[:customer_id]     if params.key?(:customer_id)
    # 🧭 item 385: regras de origem das visitas (utm/site → Google Ads, Meta, SEO…)
    cfg['traffic_source_rules'] = Cevico::TrafficSource.sanitize_rules(params[:traffic_source_rules]) if params.key?(:traffic_source_rules)
    apply_google_cost_config(cfg)
    apply_google_ads_api_config(cfg)
    crm_settings.update!(google_ads_config: cfg)
    render json: google_ads_json(crm_settings)
  end

  # 🎯 item 371: conversões DIRETO no Google Ads (gclid). Acesso por OAuth
  # (client id + secret + refresh token, write-only) ou pela conta de serviço
  # representando um e-mail do Workspace; chave conversions_via liga/desliga.
  def apply_google_ads_api_config(cfg)
    cfg['login_customer_id'] = params[:login_customer_id].to_s.gsub(/\D/, '') if params.key?(:login_customer_id)
    cfg['ads_impersonate_email'] = params[:ads_impersonate_email].to_s.strip[0, 120] if params.key?(:ads_impersonate_email)
    cfg['conversions_via'] = params[:conversions_via].to_s == 'ads_api' ? 'ads_api' : 'ga4' if params.key?(:conversions_via)
    apply_google_oauth_config(cfg)
  end

  # segredos do OAuth: só trocam quando vêm preenchidos (write-only)
  def apply_google_oauth_config(cfg)
    %w[oauth_client_id oauth_client_secret oauth_refresh_token].each { |k| cfg[k] = params[k].to_s.strip if params[k].present? }
  end

  # cria/confere no Google Ads as ações de conversão por etapa + variáveis
  def prepare_google_ads
    result = Crm::GoogleAdsSetupService.new(Current.account).call
    render json: result.merge(google_ads: google_ads_json(crm_settings.reload))
  end

  # envio de TESTE (validateOnly): o Google confere a conversão e não grava
  def test_google_ads_api
    result = Crm::GoogleAdsClickConversionService.new(
      account: Current.account, event_name: 'agendou_consulta', contact: nil, value: 1.0, procedure: 'teste',
      order_id: "teste_#{Time.current.to_i}", validate_only: true
    ).call
    render json: result
  end

  # Custo automático via API de dados do GA4 (sem developer token):
  # property id + JSON da conta de serviço (write-only, nunca volta)
  def apply_google_cost_config(cfg)
    cfg['ga4_property_id'] = params[:ga4_property_id].to_s.gsub(/\D/, '') if params.key?(:ga4_property_id)
    cfg['service_account_json'] = params[:service_account_json] if params[:service_account_json].present?
    # 🔎 16/10: propriedade do Search Console (mesma conta de serviço)
    cfg['search_console_site'] = params[:search_console_site].to_s.strip if params.key?(:search_console_site)
  end

  # ── IA (análise de conversas — Anthropic) ──────────────────────────────────

  def update_ai
    return render json: { error: 'Apenas administradores podem configurar a IA.' }, status: :forbidden unless Current.account_user.administrator?

    # Rodada 4 (#413): `cfg` aqui é só a FOTO para VALIDAR o que chegou; a
    # gravação acontece mais abaixo, sob trava, em cima da foto fresca do banco
    # e só nas chaves recebidas (Cevico::SettingMerge).
    cfg = crm_settings.ai_config || {}
    permitted = nil
    # agentes internos: ligar/pausar, prompt, modelo e esforço por agente
    # (o Radar de Oportunidades ainda tem as vigias: coluna + painel do
    # atendente + janela de tempo, além dos minutos de espera).
    # MERGE por agente: dá para mandar só { opportunity: { enabled: true } }
    # (o interruptor da tela) sem apagar prompt/modelo/vigias já salvos.
    # "draft" = RASCUNHO (botão Salvar): fica guardado mas os services só
    # leem os campos publicados — Publicar copia o rascunho pros campos
    # de verdade e manda draft: {} para limpar.
    if params[:agents].present?
      agent_fields = [:enabled, :prompt, :model, :effort, { draft: {} }]
      permitted = params.require(:agents)
                        .permit(conversation: agent_fields,
                                form: agent_fields,
                                scheduler: agent_fields,
                                closing: agent_fields,
                                nps: agent_fields,
                                sales: agent_fields,
                                copywriter: agent_fields + [:references],
                                # Construtor PRO (23/07): referências de estilo + teto de resposta
                                pagebuilder: agent_fields + [:references, :max_tokens],
                                instagram: agent_fields + [{ inbox_ids: [] }],
                                mentor: agent_fields,
                                comments: agent_fields + [:page_access_token, :fb_page_id, :ig_user_id],
                                opportunity: agent_fields + [:wait_minutes, :lookback_hours, :response_goal_minutes,
                                                             { stage_ids: [],
                                                               watchers: %i[stage_id user_id lookback_hours] }],
                                # 📡 item 427: Radar da Jornada (Agendamento de Consulta → Consulta Pós Op)
                                # (vigia com "passa para": backup_user_id depois de backup_after_minutes sem resposta)
                                journey_radar: agent_fields + [:wait_minutes,
                                                               { watchers: %i[stage_id user_id lookback_hours
                                                                              backup_user_id backup_after_minutes] }],
                                # 🌾 Colheitadeira (item 128): tamanho/frio/teto/dia + caixa e modelo
                                harvest: agent_fields + [:monthly_size, :cold_days, :daily_cap, :day_of_month,
                                                         :inbox_id, :require_approval, :message_preview, :mode,
                                                         { stage_ids: [], template_params: {} }],
                                # 📊 Gestor Autônomo (item 128): limiar de desvio
                                manager: agent_fields + [:drop_pct],
                                # 🎓 Auditor de Conversas (item 130): teto diário
                                auditor: agent_fields + [:daily_cap],
                                # 🤖📞 Agente de Ligação (item 169 → 195): interruptor, bloco da
                                # etapa (prompt), modo sombra/ao vivo + janela, colunas vigiadas,
                                # horas sem resposta / dias olhados / tentativas / teto diário e a
                                # caixa do WhatsApp p/ continuar por escrito. Chave/voz/número
                                # continuam em ai_config['voice'] (tela de Integrações).
                                voice: agent_fields + [:mode, :silence_hours, :lookback_days, :max_attempts, :daily_cap,
                                                       :hours_start, :hours_end, :handoff_inbox_id,
                                                       { stage_ids: [], live_days: [] }],
                                # 🎨 Criativo Perpétuo (item 131)
                                creative: agent_fields + [:winners_count, :variations_count],
                                # 🗣️ Atendente de Agendamento (rodada 188): modo sombra/ao vivo,
                                # caixas, colunas (+ sem card), coluna pós-agendamento, teto da
                                # sombra, janela de horas. O "prompt" dele é o bloco da etapa;
                                # o Roteiro compartilhado chega em params[:script].
                                # (193) live_days = dias da semana 0..6 em que fica ao vivo; vazio = todos
                                # (200) reply_delay_seconds = segundos entre a mensagem do paciente e a resposta (3–30; padrão 6)
                                # 🔁 (343) task_assignee_id = quem recebe as tarefas (id ou 'retorno_team')
                                atendente_agendamento: agent_fields + [:mode, :no_card, :after_booking_stage_id,
                                                                       :shadow_daily_cap, :hours_start, :hours_end, :reply_delay_seconds,
                                                                       :task_assignee_id,
                                                                       { inbox_ids: [], stage_ids: [], live_days: [] }],
                                # 🗣️ Atendente Pós-agendamento (agente B): suporte a quem já marcou
                                atendente_pos: agent_fields + [:mode, :shadow_daily_cap, :hours_start, :hours_end, :reply_delay_seconds,
                                                               :task_assignee_id,
                                                               { inbox_ids: [], stage_ids: [], live_days: [] }],
                                # 🩺 Atendente de Pós-operatório (item 251): + quem recebe as tarefas
                                # (task_assignee_id) e a janela de "cirurgia recente" pela Agenda (dias)
                                atendente_pos_op: agent_fields + [:mode, :shadow_daily_cap, :hours_start, :hours_end, :reply_delay_seconds,
                                                                  :task_assignee_id, :recent_surgery_days,
                                                                  { inbox_ids: [], stage_ids: [], live_days: [] }])
                        .to_h
      # 🟢 Ao vivo (193): exige pelo menos uma caixa marcada — sem caixa o agente
      # não escuta ninguém e o admin acha que está atendendo. Dias fora de 0..6 caem.
      live_error = responder_live_error(cfg['agents'] || {}, permitted)
      return render json: { error: live_error }, status: :unprocessable_entity if live_error

      # 🧠 22/11: qualquer modelo (Claude, ChatGPT, Gemini) — só exige a chave daquele fornecedor
      openai_error = llm_model_error(cfg, permitted)
      return render json: { error: openai_error }, status: :unprocessable_entity if openai_error

      # 🎙️ (195) Agente de Ligação ao vivo: exige colunas vigiadas + ElevenLabs configurada
      voice_error = voice_live_error(cfg, permitted)
      return render json: { error: voice_error }, status: :unprocessable_entity if voice_error

      # uma coluna pertence a UM agente: quem fala é decidido pela coluna
      conflict = responder_stage_conflict(cfg['agents'] || {}, permitted)
      if conflict
        return render json: { error: "A coluna \"#{conflict}\" já pertence a outro atendente. Cada coluna tem um dono só." },
                      status: :unprocessable_entity
      end
      # Rodada 2 (achado #338): token/chave NUNCA ficam no rascunho — só entram
      # ao Publicar (campo de verdade, que a tela nunca recebe de volta). A
      # limpeza é feita no que CHEGOU, antes do merge: o bloco do merge só roda
      # para agente que já existia, e o primeiro rascunho de um agente nunca
      # salvo entraria inteiro.
      permitted.each_value { |agent| agent['draft'] = agent['draft'].except(*DRAFT_SECRET_KEYS) if agent['draft'].is_a?(Hash) }
    end
    # 📜 Roteiro CEVICO (fonte única dos respondedores): seção em branco = padrão
    script_in = nil
    if params[:script].present?
      keys = Crm::CevicoScript::SECTIONS.pluck('key')
      script_in = params.require(:script).permit(*keys).to_h.transform_values { |v| v.to_s.strip }
      # 🕘 rodada 191: foto do Roteiro atual antes de sobrescrever ("Histórico" no card)
      Crm::ScriptVersion.snapshot!(Current.account, kind: 'script', note: 'antes de editar na tela', by: Current.user)
    end
    # 🧪 (22/09) Roteiro v2 PARALELO: as seções do Roteiro + os Passos dos dois atendentes
    # (chaves stage_*), tudo num card só; em branco = padrão do v2. Só o 🧪 Testar
    # agente lê isto — nada de sombra ou ao vivo muda ao salvar aqui.
    script_v2_in = nil
    if params[:script_v2].present?
      keys = Crm::CevicoScript::SECTIONS.pluck('key') + Crm::CevicoScript::STAGE_SECTIONS.pluck('key')
      script_v2_in = params.require(:script_v2).permit(*keys).to_h.transform_values { |v| v.to_s.strip }
    end
    # Rodada 4 (#413): grava sob trava, relendo a foto FRESCA do banco e mexendo
    # só nas chaves recebidas — o estado dos jobs (harvest_state da Colheitadeira,
    # alertas do Radar, voice_state…) e o que outro admin salvou no meio-tempo
    # ficam como estão (fecha o achado #44 sem o remendo do with_lock de antes)
    Cevico::SettingMerge.merge!(crm_settings, :ai_config) do |fresh|
      fresh['api_key'] = params[:api_key] if params[:api_key].present?
      # Gemini (Google): reservada para geração de IMAGENS das Páginas
      fresh['gemini_api_key'] = params[:gemini_api_key] if params[:gemini_api_key].present?
      # 🧠 item 399: ChatGPT (OpenAI) como motor dos atendentes do WhatsApp
      fresh[Crm::LlmEngines::OPENAI_KEY] = params[:openai_api_key].to_s.strip if params[:openai_api_key].present?
      fresh['model']  = params[:model]  if params.key?(:model) && (params[:model].blank? || Crm::LlmCatalog.valid_id?(params[:model]))
      fresh['effort'] = params[:effort] if params.key?(:effort)
      # 🔁 23/11 (atendimento sem buraco): prazos de religar a IA, resgate e motor reserva
      apply_responder_settings!(fresh)
      if permitted
        fresh['agents'] = (fresh['agents'] || {}).merge(permitted) do |_key, old_agent, new_agent|
          merged = (old_agent || {}).merge(new_agent || {})
          # draft vazio = limpar o rascunho (acontece no Publicar)
          merged.delete('draft') if merged['draft'].blank?
          merged
        end
        # 🤖📞 item 169: o interruptor do card "Agente de Ligação" (e a caixa do
        # WhatsApp, 195) espelha em ai_config['voice'], que é o que a assistente lê
        mirror_voice_agent!(fresh, permitted['voice']) if permitted.key?('voice')
      end
      fresh['script'] = (fresh['script'] || {}).merge(script_in, 'updated_at' => Time.current.iso8601) if script_in
      if script_v2_in
        incoming = script_v2_in.dup
        Crm::CevicoScript::STAGE_SECTIONS.each do |sec|
          next unless incoming.key?(sec['key'])

          fresh['agents'] ||= {}
          fresh['agents'][sec['agent']] = (fresh['agents'][sec['agent']] || {}).merge('prompt_v2' => incoming.delete(sec['key']))
        end
        fresh['script_v2'] = (fresh['script_v2'] || {}).merge(incoming).merge('updated_at' => Time.current.iso8601)
      end
      fresh
    end
    # 🎙️ (195) publicou o Agente de Ligação com a ElevenLabs configurada? o prompt
    # novo (Roteiro + regras de voz + etapa) sobe para lá; falha vira aviso, não erro
    sync = voice_sync_after_publish(params[:agents])
    render json: ai_json(crm_settings).merge(sync ? { voice_sync: sync } : {})
  end

  # 🕶️ TELA SOMBRA (rodada 188): o que o Atendente interno TERIA respondido
  # (nota interna de atividade) lado a lado com o que o N8N/equipe respondeu
  # de verdade logo depois, na mesma conversa. Só admin.
  def ai_shadow
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    agent_key = params[:agent].presence || 'atendente_agendamento'
    limit = params[:limit].to_i.clamp(1, 200)
    limit = 60 if limit.zero?
    notes = Current.account.messages
                   .where(message_type: :activity, private: true)
                   .where("additional_attributes ? 'cevico_ia_shadow'")
                   .where("additional_attributes -> 'cevico_ia_shadow' ->> 'agent' = ?", agent_key)
                   .includes(conversation: :contact)
                   .reorder(created_at: :desc)
                   .limit(limit)
    items = notes.map { |note| shadow_item(note) }
    render json: { agent: agent_key, items: items, summary: shadow_summary(items) }
  end

  # 🧪 SIMULADOR (rodada 188): conversa com o agente como paciente, com a IA
  # de verdade, numa caixa interna sem canal de envio. Sem conversation_id
  # (ou reset) abre conversa nova; com text, manda a fala e devolve os balões.
  def ai_simulate # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/MethodLength
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    agent_key = params[:agent].presence || 'atendente_agendamento'
    return render json: { error: 'Agente inválido.' }, status: :unprocessable_entity unless Crm::AiAgentConfig::RESPONDER_AGENTS.include?(agent_key)

    # 🎙️ (195) objective = "Motivo da ligação" do Agente de Ligação (opcional; só ele usa)
    # 🧪 (22/09) script_version = 'v1' (Roteiro atual) ou 'v2' (paralelo) — só vale
    # ao abrir a conversa; depois a conversa segue presa à versão em que nasceu
    sim = Crm::AgentSimulator.new(account: Current.account, agent_key: agent_key, objective: params[:objective],
                                  script_version: params[:script_version])
    conversation = Current.account.conversations.find_by(id: params[:conversation_id]) if params[:conversation_id].present?
    conversation = nil if conversation && !Crm::AgentSimulator.simulated?(conversation)
    conversation ||= sim.start!
    sim.objective!(conversation) if params[:objective].present?
    error = nil
    pending = false
    if params[:text].present?
      # 🧠 item 399: `model` = motor escolhido na tela do teste para esta fala (não muda o agente)
      # 🧑‍🏫 item 414: `consultant` = consultor superior só deste teste ({ model, mode })
      # ⏱️ item 414: `async` = a resposta roda em segundo plano e a tela busca o resultado
      # (a chamada da tela morre em 15 s; sem `async` segue como sempre, na hora)
      # (sem ninguém ouvindo a fila do teste, também responde na hora)
      if ActiveModel::Type::Boolean.new.cast(params[:async]) && Crm::AgentSimulator.background_ready?
        pending = sim.say_later!(conversation, params[:text], model: params[:model], consultant: simulate_consultant)[:pending]
      else
        error = sim.say!(conversation, params[:text], model: params[:model], consultant: simulate_consultant)[:error]
      end
    elsif params[:conversation_id].present?
      # a tela perguntando se a fala em segundo plano já tem resposta
      state = Crm::AgentSimulator.status(conversation)
      pending = state[:pending]
      error = state[:error]
    end
    render json: { agent: agent_key, conversation_id: conversation.id, display_id: conversation.display_id,
                   script_version: Crm::AgentSimulator.script_version(conversation),
                   turns: sim.transcript(conversation), error: error, pending: pending }
  end

  # 📋 (195) "Ver quem ligaria hoje": roda a seleção de leads não responsivos
  # AGORA, em sombra (nada é discado), grava a lista em voice_state.shadow e a
  # devolve para a tela. Só admin.
  def voice_shadow_run
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    cfg = (crm_settings.ai_config || {}).dig('agents', 'voice') || {}
    settings = Crm::VoiceAgent::Settings.new(Current.account, crm_settings: crm_settings)
    items = Crm::VoiceAgent::UnresponsiveLeadsJob.shadow!(Current.account, cfg, log: false)
    render json: { date: Time.current.in_time_zone('America/Sao_Paulo').to_date.to_s, at: Time.current.iso8601, count: items.size,
                   items: items, ready: settings.configured?,
                   live_now: Crm::VoiceAgent::UnresponsiveLeadsJob.live_now?(Current.account, cfg, settings: settings) }
  end

  # 👍/👎 do admin numa nota de sombra (alimenta o ajuste do Roteiro)
  def ai_shadow_rate # rubocop:disable Metrics/AbcSize
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    note = Current.account.messages.where(message_type: :activity).find(params[:message_id])
    rating = %w[good bad].include?(params[:rating].to_s) ? params[:rating].to_s : nil
    # Rodada 4 da auditoria: gravado pelo Cevico::AttributeMerge (relê na trava)
    Cevico::AttributeMerge.merge!(note) do |attrs|
      shadow = (attrs['cevico_ia_shadow'] || {}).merge('rating' => rating)
      shadow['rating_note'] = params[:note].to_s.strip.first(300) if params.key?(:note)
      attrs.merge('cevico_ia_shadow' => shadow)
    end
    # ✍️ rodada 191: 👎 vira orientação pendente (1 por nota) para o admin corrigir o Roteiro
    Crm::AgentGuidance.from_shadow_note!(note, by: Current.user) if rating == 'bad'
    render json: shadow_item(note.reload)
  end

  # testa a conexão com a Claude de verdade (mini-chamada à API)
  def test_ai
    cfg = crm_settings.ai_config || {}
    return render json: { success: false, message: 'Configure a chave da API primeiro.' } if cfg['api_key'].blank?

    model = cfg['model'].presence
    model = Crm::ConversationInsightService::DEFAULT_MODEL unless Crm::LlmCatalog.anthropic?(model)
    client = Anthropic::Client.new(api_key: cfg['api_key'], timeout: 30)
    client.messages.create(
      model: model,
      max_tokens: 16,
      messages: [{ role: 'user', content: 'Responda apenas: ok' }]
    )
    render json: { success: true, message: "Claude conectada! Modelo #{model} respondendo. ✓" }
  rescue Anthropic::Errors::AuthenticationError
    render json: { success: false, message: 'Chave da API inválida.' }
  rescue Anthropic::Errors::NotFoundError
    render json: { success: false, message: "Modelo #{cfg['model']} indisponível para esta chave." }
  rescue StandardError => e
    render json: { success: false, message: "Erro de conexão: #{e.message}" }
  end

  # 🧠 22/11: lista de modelos dos 3 fornecedores (recomendados + o que cada chave enxerga)
  def llm_models
    render json: { providers: Crm::LlmCatalog.catalog(Current.account, ai_config: crm_settings.ai_config || {}, fetch: true,
                                                                       refresh: params[:refresh].present?),
                   pricing_date: Crm::LlmCatalog::PRICING_TABLE_DATE }
  end

  # 🧠 22/11: testa UM modelo de verdade (mini-chamada pela tomada universal)
  OPENAI_PING_MODELS = %w[gpt-6-luna gpt-6.1-terra].freeze

  # { modelo => motivo } dos modelos que a OpenAI recusou numa resposta de verdade
  def openai_real_check(models)
    cfg = crm_settings.ai_config || {}
    models.each_with_object({}) do |model, refused|
      Crm::LlmGateway.client(model: model, ai_config: cfg, timeout: 30, max_retries: 0)
                     .messages.create(model: Crm::LlmCatalog.api_id(model), max_tokens: 16,
                                      messages: [{ role: 'user', content: 'Responda apenas com a palavra: ok' }])
    rescue StandardError => e
      refused[model] = e.message.to_s.truncate(200)
    end
  end

  def openai_refused_message(refused, key)
    lines = refused.map { |model, reason| "#{Crm::LlmEngines::OPENAI_MODELS.dig(model, :label) || model}: #{reason}" }.join(' · ')
    "A chave é válida, mas a OpenAI recusou responder. #{lines} Confira em platform.openai.com → API keys se a chave de final " \
      "#{key.to_s.last(4)} é da organização que tem o saldo (a coluna \"Last used\" dela precisa mostrar hoje)."
  end

  def test_llm
    cfg = crm_settings.ai_config || {}
    chosen = params[:model].to_s.strip
    error = llm_choice_error(cfg, chosen)
    return render json: { success: false, message: error } if error
    if Crm::LlmCatalog.key_for(cfg, chosen).blank?
      return render json: { success: false, message: 'Configure a chave da API em CRM → Integrações → Claude.' }
    end

    started = Time.current
    reply = Crm::LlmGateway.client(model: chosen, ai_config: cfg, timeout: 45, max_retries: 0)
                           .messages.create(model: Crm::LlmCatalog.api_id(chosen), max_tokens: 64,
                                            messages: [{ role: 'user', content: 'Responda apenas com a palavra: ok' }])
    text = reply.content.find { |block| block.type == :text }&.text.to_s.strip
    seconds = (Time.current - started).round(1)
    render json: { success: true, message: "#{Crm::LlmCatalog.label(chosen)} respondeu em #{seconds}s: \"#{text.truncate(40)}\" ✓" }
  rescue Anthropic::Errors::AuthenticationError
    render json: { success: false, message: 'Chave da Anthropic inválida.' }
  rescue Anthropic::Errors::NotFoundError
    render json: { success: false, message: "Modelo #{chosen} indisponível para esta chave." }
  rescue StandardError => e
    render json: { success: false, message: e.message.to_s.truncate(220) }
  end

  # 🧠 item 399: testa a chave da OpenAI de verdade — lista os modelos que ela
  # enxerga e avisa se algum dos oferecidos na tela não está liberado para ela
  def test_openai
    key = (crm_settings.ai_config || {})[Crm::LlmEngines::OPENAI_KEY]
    return render json: { success: false, message: 'Configure a chave da OpenAI primeiro.' } if key.blank?

    available = Crm::LlmEngines::OpenaiResponses.model_ids(key)
    catalog = Crm::LlmEngines::OPENAI_MODELS
    missing = catalog.keys - available
    # 24/11: listar os modelos funciona até com a conta SEM SALDO, e o botão dava
    # verde com a chave errada (de outra organização da OpenAI). Agora pede uma
    # resposta de verdade ao Luna e ao Terra e diz o que a OpenAI devolveu.
    refused = openai_real_check(OPENAI_PING_MODELS & available)
    if refused.any?
      render json: { success: false, message: openai_refused_message(refused, key) }
    elsif missing.empty?
      render json: { success: true, message: "ChatGPT conectado e respondendo de verdade (Luna e Terra testados). Chave final #{key.to_s.last(4)}. ✓" }
    elsif missing.size == catalog.size
      render json: { success: false, message: 'Chave válida, mas nenhum dos modelos do sistema está liberado para ela.' }
    else
      names = missing.map { |id| catalog[id][:label] }.join(', ')
      render json: { success: true, message: "ChatGPT conectado! Chave válida. Sem acesso a: #{names}." }
    end
  rescue Crm::LlmEngines::OpenaiResponses::Error => e
    render json: { success: false, message: e.message }
  rescue StandardError => e
    render json: { success: false, message: "Erro de conexão: #{e.message}" }
  end

  # 🧭 23/11: MOTOR POR COLUNA do atendente (Crm::StageEngine) — devolve as
  # colunas que o agente lê, o modelo escolhido em cada uma e o gasto por
  # modelo dos últimos 7 dias. Salva na hora (não passa pelo rascunho/publicar).
  def ai_stage_models
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    key = experiment_agent_key
    return render json: { error: 'O motor por coluna só existe nos atendentes do WhatsApp.' }, status: :unprocessable_entity if key.nil?

    render json: stage_models_json(key)
  end

  def save_ai_stage_models # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    key = experiment_agent_key
    return render json: { error: 'O motor por coluna só existe nos atendentes do WhatsApp.' }, status: :unprocessable_entity if key.nil?

    cfg = crm_settings.ai_config || {}
    agent = cfg.dig('agents', key) || {}
    changes = engine_changes(agent)
    error = engine_chosen_models(changes).uniq.filter_map { |chosen| llm_choice_error(cfg, chosen) }.first
    return render json: { error: error }, status: :unprocessable_entity if error

    Cevico::SettingMerge.merge!(crm_settings, :ai_config) do |fresh|
      fresh['agents'] ||= {}
      fresh['agents'][key] = (fresh['agents'][key] || {}).merge(changes)
      fresh
    end
    render json: stage_models_json(key)
  end

  # 🧑‍🏫 item 414: CONSULTOR SUPERIOR do atendente (Crm::ConsultantConfig) —
  # devolve a config, o contador (hoje e 7 dias) e as últimas consultas (o que
  # o principal ia fazer × o que saiu). Salva na hora (não passa pelo rascunho).
  def ai_consultant
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    key = experiment_agent_key
    return render json: { error: 'O consultor superior só existe nos atendentes do WhatsApp.' }, status: :unprocessable_entity if key.nil?

    render json: consultant_json(key)
  end

  def save_ai_consultant # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    key = experiment_agent_key
    return render json: { error: 'O consultor superior só existe nos atendentes do WhatsApp.' }, status: :unprocessable_entity if key.nil?

    cfg = crm_settings.ai_config || {}
    current = cfg.dig('agents', key, Crm::ConsultantConfig::CONFIG_KEY)
    clean = Crm::ConsultantConfig.sanitize(params[:consultor] || {}, current.is_a?(Hash) ? current : {})
    # só caixas em que este agente lê (vazio = em todas elas)
    clean['inbox_ids'] &= Array(cfg.dig('agents', key, 'inbox_ids')).map(&:to_i)
    error = consultant_error(cfg, clean)
    return render json: { error: error }, status: :unprocessable_entity if error

    Cevico::SettingMerge.merge!(crm_settings, :ai_config) do |fresh|
      fresh['agents'] ||= {}
      fresh['agents'][key] = (fresh['agents'][key] || {}).merge(Crm::ConsultantConfig::CONFIG_KEY => clean)
      fresh
    end
    render json: consultant_json(key)
  end

  # 🧪 itens 400/403: TESTE A/B do atendente (Crm::EngineExperiment) —
  # devolve a config (variante B: prompt + motor; modo de cada caixa) e o placar
  def ai_experiment
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    key = experiment_agent_key
    return render json: { error: 'O teste A/B só existe nos atendentes do WhatsApp.' }, status: :unprocessable_entity if key.nil?

    render json: experiment_json(key)
  end

  # liga/desliga o teste, troca a variante B (Roteiro e/ou modelo), o modo de
  # cada caixa e zera o placar (reset). Mudar o que a B é também começa um teste
  # novo: o placar antigo comparava outra coisa — e vai para o histórico.
  def save_ai_experiment # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/MethodLength
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    key = experiment_agent_key
    return render json: { error: 'O teste A/B só existe nos atendentes do WhatsApp.' }, status: :unprocessable_entity if key.nil?

    agent = (crm_settings.ai_config || {}).dig('agents', key) || {}
    current = agent[Crm::EngineExperiment::CONFIG_KEY] || {}
    enabled = ActiveModel::Type::Boolean.new.cast(params[:enabled]) == true
    model_b = experiment_model_b_param(key, agent, current)
    script_b = params.key?(:script_b) ? Crm::CevicoScript.normalize_version(params[:script_b]) : Crm::EngineExperiment.script_b(current)
    inboxes = experiment_inboxes(agent)
    stages_b = model_b.present? ? experiment_stages_b(agent, current) : []
    error = experiment_error(enabled, model_b, script_b, inboxes)
    return render json: { error: error }, status: :unprocessable_entity if error

    changed = current['model_b'].to_s != model_b || Crm::EngineExperiment.script_b(current) != script_b ||
              Crm::EngineExperiment.stages_b(current).sort != stages_b.sort
    restart = ActiveModel::Type::Boolean.new.cast(params[:reset]) == true || current['started_at'].blank? || current['ended_at'].present? || changed
    fresh_test = {
      'enabled' => enabled, 'model_b' => model_b.presence, 'script_b' => script_b, 'inboxes' => inboxes,
      'stages_b' => stages_b.presence,
      'name' => (params.key?(:name) ? params[:name].to_s.strip.first(120) : current['name']).presence,
      'started_at' => restart ? experiment_new_id(agent) : current['started_at'],
      'updated_by' => Current.user&.name
    }.compact
    fresh_test['digests'] = restart ? Crm::EngineExperiment.digests(Current.account, key, fresh_test) : current['digests']
    archived = restart ? experiment_archive(key, agent, current) : nil
    Cevico::SettingMerge.merge!(crm_settings, :ai_config) do |fresh|
      fresh['agents'] ||= {}
      fresh['agents'][key] = (fresh['agents'][key] || {}).merge(Crm::EngineExperiment::CONFIG_KEY => fresh_test.compact)
      fresh['agents'][key][Crm::EngineExperiment::HISTORY_KEY] = Crm::EngineExperiment.push_history(fresh['agents'][key], archived) if archived
      fresh
    end
    render json: experiment_json(key)
  end

  # testa a chave do Gemini (Google) de verdade — lista os modelos da conta
  def test_gemini
    cfg = crm_settings.ai_config || {}
    key = cfg['gemini_api_key']
    return render json: { success: false, message: 'Configure a chave do Gemini primeiro.' } if key.blank?

    response = HTTParty.get(
      'https://generativelanguage.googleapis.com/v1beta/models',
      query: { key: key, pageSize: 1 },
      timeout: 20
    )
    if response.code == 200
      render json: { success: true, message: 'Gemini conectado! Chave válida. ✓' }
    elsif [401, 403].include?(response.code)
      render json: { success: false, message: 'Chave do Gemini inválida ou sem permissão.' }
    else
      render json: { success: false, message: "Gemini respondeu com erro #{response.code}." }
    end
  rescue StandardError => e
    render json: { success: false, message: "Erro de conexão: #{e.message}" }
  end

  # Estúdio do Copywriter: gera conteúdo multi-formato (carrossel, roteiro
  # de reels, post, anúncio) — o resultado é copiado pela equipe, nada é
  # publicado sozinho
  def copywriter_content
    unless Current.account_user.administrator?
      return render json: { error: 'Apenas administradores usam o Estúdio por enquanto.' }, status: :forbidden
    end

    form = params[:form_id].present? ? Current.account.crm_forms.find_by(id: params[:form_id]) : nil
    result = Crm::CopywriterService.new(
      account: Current.account,
      briefing: params[:briefing].to_s,
      modality: params[:modality].to_s,
      structure: params[:structure].presence || 'auto',
      form: form
    ).call
    return render json: { error: result[:error] }, status: :unprocessable_entity if result[:error]

    render json: result
  end

  def test_google_ads
    result = GoogleAdsConversionsService.new(
      account: Current.account,
      event_name: 'test_event'
    ).call
    # se o custo automático estiver configurado, testa também a leitura do
    # gasto dos últimos 7 dias pela API de dados do GA4
    cost_service = Crm::GoogleAdCostService.new(account: Current.account, since_date: 7.days.ago.to_date)
    result[:cost_test] = cost_service.call if cost_service.configured?
    render json: result
  end

  # 🔎 16/10: testa o Search Console (1 pergunta pequena, nada gravado) e,
  # se respondeu, já pede a primeira foto dos 28 dias
  def test_search_console
    result = Cevico::SearchConsole.new(Current.account).test
    Crm::SearchConsoleSyncJob.perform_later(Current.account.id) if result[:success]
    render json: result
  end

  # ── Google Sheets (planilha de cirurgias → Dashboard) ──────────────────────

  # ── OftalmoFácil: conexão nativa (endereço + chave da API) ─────────────────
  # A chave nunca volta na resposta (só o selo key_set); o fluxo de dados
  # liga em cima desta conexão quando a documentação da API for plugada.
  # Item 157: a conexão de verdade é o BANCO do OftalmoFácil (usuário
  # só-leitura): host/porta/banco/usuário/senha + o nome do fornecedor
  # (CATARATA_SP = CEVICO) + o de-para de médicos (CRM → nome) + liga/desliga.
  def update_oftalmofacil
    # Rodada 4 (#413): mexe só em agenda_config['oftalmofacil'], sob trava e em
    # cima da foto fresca — o cursor/last_run que o sync grava não é apagado
    Cevico::SettingMerge.merge_key!(crm_settings, :agenda_config, 'oftalmofacil') { |of| apply_oftalmofacil_params(of) }
    Crm::PartnerGuard.forget!(Current.account) # item 322: funil/caixas dos parceiros mudaram → cerca e mapa das fontes releem
    render json: { oftalmofacil: oftalmofacil_json(crm_settings) }
  end

  # aplica em `of` (a chave 'oftalmofacil' FRESCA, dentro da trava) só o que veio nos params
  def apply_oftalmofacil_params(of) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/MethodLength
    of['base_url'] = params[:base_url].to_s.strip if params.key?(:base_url)
    of['api_key'] = params[:api_key].to_s.strip if params[:api_key].to_s.strip.present?
    %w[db_host db_name db_user provider_name].each do |k|
      of[k] = params[k].to_s.strip[0, 200] if params.key?(k)
    end
    of['db_port'] = params[:db_port].to_i.clamp(1, 65_535) if params.key?(:db_port) && params[:db_port].to_i.positive?
    of['db_password'] = params[:db_password].to_s if params[:db_password].to_s.present? # write-only
    of['enabled'] = ActiveModel::Type::Boolean.new.cast(params[:enabled]) == true if params.key?(:enabled)
    if params.key?(:doctors)
      raw = params[:doctors].respond_to?(:to_unsafe_h) ? params[:doctors].to_unsafe_h : {}
      of['doctors'] = raw.to_h { |crm, name| [crm.to_s.gsub(/\D/, '')[0, 12], name.to_s.strip[0, 80]] }
                         .reject { |crm, name| crm.blank? || name.blank? }
    end
    # 🏥 item 228: hub de parceiros + Agenda unificada
    %w[partners_enabled agenda_enabled].each do |k|
      of[k] = ActiveModel::Type::Boolean.new.cast(params[k]) == true if params.key?(k)
    end
    %w[partner_pipeline_id own_pipeline_id].each do |k|
      next unless params.key?(k)

      id = params[k].to_i
      of[k] = id.positive? && Current.account.crm_pipelines.exists?(id: id) ? id : nil
    end
    # 🚧 item 231: caixa(s) por onde a equipe fala com os pacientes dos parceiros
    of['partner_inbox_ids'] = Array(params[:partner_inbox_ids]).map(&:to_i) & Current.account.inboxes.pluck(:id) if params.key?(:partner_inbox_ids)
    if params.key?(:agenda_from)
      of['agenda_from'] = begin
        Date.parse(params[:agenda_from].to_s).iso8601
      rescue ArgumentError, TypeError
        nil
      end
    end
    if params.key?(:clinics)
      raw = params[:clinics].respond_to?(:to_unsafe_h) ? params[:clinics].to_unsafe_h : {}
      of['clinics'] = raw.to_h { |name, unit| [name.to_s.strip[0, 120], unit.to_s.strip[0, 40]] }
                         .reject { |name, unit| name.blank? || unit.blank? }
    end
    of['updated_at'] = Time.current.iso8601
    of
  end

  # testa a conexão só-leitura e conta as cirurgias do fornecedor lá
  def test_oftalmofacil
    of = (crm_settings.agenda_config || {})['oftalmofacil'] || {}
    return render json: { ok: false, error: 'Preencha host, banco, usuário, senha e fornecedor.' } unless Crm::OftalmofacilSyncService.configured?(of)

    render json: Crm::OftalmofacilSyncService.new(account: Current.account, config: of).probe
  end

  # "Sincronizar agora": roda em segundo plano (full = recarrega tudo desde o
  # início, silencioso; senão incremental a partir do cursor)
  def sync_oftalmofacil
    of = (crm_settings.agenda_config || {})['oftalmofacil'] || {}
    return render json: { ok: false, error: 'Conexão não configurada.' } unless Crm::OftalmofacilSyncService.configured?(of)
    # Rodada 2 (achado #193): desligada pelo admin = o botão também não roda
    # (antes só o cron respeitava a chave; o botão criava paciente/card/consulta
    # e disparava automação mesmo com a integração desligada)
    return render json: { ok: false, error: Crm::OftalmofacilSyncJob::OFF_MESSAGE } unless of['enabled'] == true
    # Rodada 4 (achado #172): com uma rodada em andamento o pedido é recusado
    # AQUI, com aviso na tela (409), em vez de "iniciada" e nada acontecer
    # (o job só pularia a conta e escreveria no log)
    if Crm::OftalmofacilSyncJob.busy?(Current.account.id)
      return render json: { ok: false, error: Crm::OftalmofacilSyncJob::BUSY_MESSAGE }, status: :conflict
    end

    Crm::OftalmofacilSyncJob.perform_later(Current.account.id, full: params[:full] == true)
    render json: { ok: true, queued: true }
  end

  # ── 📞 Ligações nativas de WhatsApp (item 167) ─────────────────────────────
  # liga/desliga, caixa, quem atende, horário, gravar/transcrever e a
  # mensagem de permissão — tudo em agenda_config['calls'] (padrões em
  # Crm::Calls::Settings)
  def update_calls
    # Rodada 4 (#413): mexe só em agenda_config['calls'], sob trava e em cima da foto fresca
    Cevico::SettingMerge.merge_key!(crm_settings, :agenda_config, 'calls') do |calls|
      apply_call_flags(calls)
      apply_call_targets(calls)
      apply_call_texts(calls)
      # 🔒 item 325: trava da ligação + responsável por coluna do CRM
      calls.merge!(Crm::Calls::CallbackLock.sanitize(Current.account, params)) if params.key?(:lock)
      calls['updated_at'] = Time.current.iso8601
      calls
    end
    render json: { calls: calls_json(crm_settings) }
  end

  # horário (HH:MM–HH:MM) e a mensagem do pedido de permissão
  def apply_call_texts(calls)
    calls['hours'] = sanitize_call_hours(params[:hours]) if params.key?(:hours)
    calls['permission_message'] = params[:permission_message].to_s.strip[0, 1024] if params.key?(:permission_message)
  end

  # ligado / só no horário / gravar / transcrever
  def apply_call_flags(calls)
    %w[enabled business_hours_only record transcribe].each do |flag|
      calls[flag] = ActiveModel::Type::Boolean.new.cast(params[flag]) == true if params.key?(flag)
    end
  end

  # caixas (só da conta) e quem atende em cada uma (só gente da conta;
  # vazio = todos da caixa). `inboxes` = formato novo (várias caixas);
  # inbox_id/ring_* soltos = formato antigo (1 caixa), ainda aceito.
  def apply_call_targets(calls)
    calls['inbox_id'] = Current.account.inboxes.find_by(id: params[:inbox_id])&.id if params.key?(:inbox_id)
    apply_call_ring(calls)
    return unless params.key?(:inboxes)

    calls['inboxes'] = sanitize_call_inboxes(calls)
    first = calls['inboxes'].first || {}
    calls.merge!('inbox_id' => first['inbox_id'], 'ring_user_ids' => first['ring_user_ids'] || [],
                 'ring_first_user_ids' => first['ring_first_user_ids'] || [],
                 'ring_cascade_seconds' => first['ring_cascade_seconds'])
  end

  # só caixas WhatsApp (API oficial) da conta, sem repetir; o estado da Meta
  # já visto em cada caixa é preservado
  def sanitize_call_inboxes(calls)
    known = Array(calls['inboxes']).index_by { |c| c['inbox_id'].to_i }
    entries = Array(params[:inboxes]).filter_map { |raw| sanitize_call_inbox(raw, known) }
    entries.uniq { |c| c['inbox_id'] }
  end

  def sanitize_call_inbox(raw, known)
    h = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
    inbox = calls_inbox_from(h['inbox_id'])
    return nil unless inbox

    Crm::Calls::Settings.normalize_inbox(
      h.merge('inbox_id' => inbox.id, 'ring_user_ids' => account_user_ids(h['ring_user_ids']),
              'ring_first_user_ids' => account_user_ids(h['ring_first_user_ids']),
              'meta' => known.dig(inbox.id, 'meta') || {})
    )
  end

  # quem atende, quem toca primeiro (só gente da conta) e a espera da cascata
  def apply_call_ring(calls)
    %w[ring_user_ids ring_first_user_ids].each do |key|
      calls[key] = account_user_ids(params[key]) if params.key?(key)
    end
    return unless params.key?(:ring_cascade_seconds)

    range = Crm::Calls::Settings::CASCADE_RANGE
    calls['ring_cascade_seconds'] = params[:ring_cascade_seconds].to_i.clamp(range.min, range.max)
  end

  def account_user_ids(raw)
    Array(raw).map(&:to_i) & Current.account.users.pluck(:id)
  end

  # "HH:MM" válidos e início < fim; senão volta ao padrão 08:00–19:00
  def sanitize_call_hours(raw)
    h = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : (raw || {}).to_h
    start_at = h['start'].to_s.strip
    end_at = h['end'].to_s.strip
    valid = [start_at, end_at].all? { |v| v.match?(/\A([01]\d|2[0-3]):[0-5]\d\z/) } && start_at < end_at
    valid ? { 'start' => start_at, 'end' => end_at } : Crm::Calls::Settings::DEFAULT_HOURS.dup
  end

  CALLS_META_TIP = 'A Meta exige limite de 2.000 mensagens/dia ou mais neste número.'.freeze

  # "Ativar ligações": liga o recurso no número (POST /settings) e confirma
  # com um GET. O erro da Meta volta cru (message/code) para o Henrique, mais
  # a dica que mais pega: o número precisa do limite de 2.000 msgs/dia.
  def enable_calls_at_meta
    inbox = calls_inbox_from(params[:inbox_id])
    return render json: { ok: false, error: 'Escolha primeiro a caixa do WhatsApp (API oficial) que vai receber as ligações.' } unless inbox

    client = Crm::Calls::MetaClient.new(inbox.channel)
    client.update_settings(status: 'ENABLED', call_icon_visibility: 'DEFAULT', callback_permission_status: 'ENABLED')
    render json: { ok: true, inbox_id: inbox.id, meta: store_calls_meta(inbox, client.settings['calling'] || {}) }
  rescue Crm::Calls::MetaError => e
    render json: { ok: false, inbox_id: inbox.id, error: "A Meta não ligou as chamadas neste número. #{CALLS_META_TIP}",
                   message: e.message, code: e.code, meta: store_calls_meta(inbox, {}, error: e.message) }
  end

  # GET calls_meta_status: estado do recurso na Meta + saúde do número (limite/qualidade)
  def calls_meta_status
    inbox = calls_inbox_from(params[:inbox_id])
    return render json: { ok: false, error: 'Nenhuma caixa configurada para ligações.' } unless inbox

    calling = Crm::Calls::MetaClient.new(inbox.channel).settings['calling'] || {}
    render json: { ok: true, inbox_id: inbox.id, meta: store_calls_meta(inbox, calling), health: calls_health(inbox) }
  rescue Crm::Calls::MetaError => e
    render json: { ok: false, inbox_id: inbox.id, error: "A Meta não respondeu: #{e.message}", message: e.message, code: e.code,
                   meta: store_calls_meta(inbox, {}, error: e.message), health: calls_health(inbox) }
  end

  # caixa das ligações: a enviada (se for da conta) ou a configurada; só WhatsApp API oficial
  def calls_inbox_from(inbox_id)
    inbox = if inbox_id.present?
              Current.account.inboxes.find_by(id: inbox_id)
            else
              Crm::Calls::Settings.new(Current.account, crm_settings: crm_settings).inbox
            end
    return nil unless inbox&.channel.is_a?(Channel::Whatsapp) && inbox.channel.provider == 'whatsapp_cloud'

    inbox
  end

  # guarda o último estado visto na Meta NA CAIXA (agenda_config.calls.inboxes[].meta;
  # erro não apaga o estado anterior). A primeira caixa também espelha em calls.meta.
  def store_calls_meta(inbox, calling, error: nil)
    meta = nil
    # Rodada 4 (#413): mexe só em agenda_config['calls'], sob trava e em cima da foto fresca
    Cevico::SettingMerge.merge_key!(crm_settings, :agenda_config, 'calls') do |calls|
      entries = calls_entries_with(inbox, calls)
      entry = entries.find { |c| c['inbox_id'] == inbox.id }
      entry['meta'] = (entry['meta'] || {}).merge(calls_meta_seen(calling), 'checked_at' => Time.current.iso8601, 'error' => error)
      calls['inboxes'] = entries
      calls['meta'] = entries.first['meta']
      meta = entry['meta']
      calls
    end
    meta
  end

  # as caixas configuradas (lidas do `calls` FRESCO de dentro da trava, não da
  # foto da requisição), garantindo uma entrada para esta caixa
  def calls_entries_with(inbox, calls)
    carrier = CrmSetting.new(agenda_config: { 'calls' => calls }) # só para o Settings ler ESTE calls
    entries = Crm::Calls::Settings.new(Current.account, crm_settings: carrier).inboxes
    entries << Crm::Calls::Settings.normalize_inbox('inbox_id' => inbox.id) if entries.none? { |c| c['inbox_id'] == inbox.id }
    entries
  end

  def calls_meta_seen(calling)
    { 'calling_status' => calling['status'], 'callback_permission_status' => calling['callback_permission_status'],
      'call_icon_visibility' => calling['call_icon_visibility'] }.compact
  end

  def calls_health(inbox)
    health = inbox&.channel.try(:phone_number_health) || {}
    { messaging_limit_tier: health['messaging_limit_tier'], quality_rating: health['quality_rating'] }
  end

  def update_sheets
    cfg = crm_settings.sheets_config || {}
    if params.key?(:sheet_url)
      cfg['sheet_url'] = params[:sheet_url].to_s.strip
      # link novo = cache antigo não vale mais
      cfg.delete('cache_rows')
      cfg.delete('cache_headers')
      cfg.delete('fetched_at')
    end
    crm_settings.update!(sheets_config: cfg)
    render json: sheets_json(crm_settings)
  end

  # ── Agenda: janelas de avaliação dos médicos ────────────────────────────────

  # 🗂️ item 307: o que a IA está recebendo AGORA sobre a agenda — as regras
  # (faixas reservadas + texto da clínica) e as vagas que ela pode oferecer.
  # É a prova, na tela de Configurações da Agenda, de que a mudança pegou.
  def agenda_ai_preview
    render json: {
      rules: Crm::AgendaSlots.rules_text(Current.account),
      slots: Crm::AgendaSlots.free_slots_text(Current.account, days: 14, per_window: 3)
    }
  end

  # item 267 (28/09, "as meninas devem poder fechar as agendas de médicos"):
  # fechar/reabrir um dia (inteiro, uma unidade ou um médico) é da EQUIPE,
  # não só do admin — por isso fica fora de ADMIN_SETTINGS_ACTIONS
  # 📅 item 375 (28/10): a ABERTURA PONTUAL (um dia/turno a mais numa data só)
  # entra pela mesma porta — abrir e fechar dias é da equipe, com o mesmo nó.
  def update_blocked_days
    # Rodada 4 (#413): grava só a chave enviada, sob trava — nunca a coluna inteira
    keys = {}
    keys['blocked_days'] = sanitize_blocked_days(params[:blocked_days]) if params.key?(:blocked_days)
    keys['open_days'] = sanitize_open_days(params[:open_days]) if params.key?(:open_days)
    Cevico::SettingMerge.merge!(Current.account, :agenda_config) { |cfg| cfg.merge(keys) } if keys.any?
    render json: { agenda_blocked_days: keys['blocked_days'], agenda_open_days: keys['open_days'] }.compact
  end

  # item 366 (23/10, "as meninas precisam poder fazer isso ou aquilo na
  # agenda"): o cadeado de UM horário e o "fechar médico" da engrenagem
  # gravavam pelo update_agenda, que exige "Horários e regras" — o botão
  # aparecia para a equipe e o salvar dava erro. Porta própria, com o mesmo
  # nó do fechar dia; faixas, valores e modelos seguem no update_agenda.
  def update_agenda_locks
    keys = {}
    keys['blocked'] = sanitize_blocked_slots(params[:blocked]) if params.key?(:blocked)
    keys['closed_doctors'] = Array(params[:closed_doctors]).map { |d| d.to_s[0, 80] }.compact_blank.uniq if params.key?(:closed_doctors)
    Cevico::SettingMerge.merge!(Current.account, :agenda_config) { |cfg| cfg.merge(keys) } if keys.any?
    render json: { agenda_blocked: keys['blocked'], agenda_closed_doctors: keys['closed_doctors'] }.compact
  end

  def update_agenda
    # cadeado (rodada 171): quem NÃO é admin não muda quem lê o prontuário —
    # a área "settings" concedida não basta para se incluir entre os médicos
    # (checado ANTES de qualquer gravação)
    if params.key?(:clinical_access) && !Current.account_user.administrator?
      return render json: { error: 'Só administradores mudam o acesso às anotações clínicas.' }, status: :forbidden
    end

    # Rodada 4 (#351): o corpo abaixo monta `cfg` a partir de uma FOTO só para
    # saber o que esta requisição mexeu; no fim, save_agenda_keys! grava sob
    # trava SÓ essas chaves, em cima da foto fresca do banco. Assim um arrasto
    # no Modo edição não apaga o recorde, o aniversário ou o estado do lembrete
    # que um job gravou no mesmo hash enquanto a tela pensava.
    before = (crm_settings.agenda_config || {}).deep_dup
    cfg = before.deep_dup
    if params.key?(:windows)
      # item 307: `only` = tipos que a faixa aceita (vazio = todos)
      cfg['windows'] = Array(params[:windows]).map do |w|
        win = w.permit(:dow, :unit, :doctor, :turno, :start, :end, :block, :from, :until, :solo, :own_pace, only: []).to_h
        only = Array(win.delete('only')).map(&:to_s) & Crm::AgendaSlots::RESERVABLE
        win = only.any? ? win.merge('only' => only) : win
        window_validity(win)
      end
    end
    # 🗂️ item 307: regras da agenda escritas pela clínica — entram no prompt dos
    # agentes num bloco próprio (Agenda → Configurações → Regras para a IA)
    cfg['ai_rules'] = params[:ai_rules].to_s.strip[0, 2000] if params.key?(:ai_rules)
    # ⏱️ item 367: teto de avaliações por hora em cada unidade (1–20; fora disso volta ao padrão 4)
    if params.key?(:hourly_evaluations)
      n = params[:hourly_evaluations].to_i
      cfg['hourly_evaluations'] = Crm::AgendaSlots::HOURLY_RANGE.cover?(n) ? n : Crm::AgendaSlots::HOURLY_DEFAULT
    end
    # 🩺 Agendamento Eficiente 1.0: avaliações a cada 15 min (1–3) e o que a tela faz acima do limite
    if params.key?(:quarter_evaluations)
      n = params[:quarter_evaluations].to_i
      cfg['quarter_evaluations'] = Crm::AgendaSlots::QUARTER_RANGE.cover?(n) ? n : Crm::AgendaSlots::QUARTER_DEFAULT
    end
    # 🗂️ agendas independentes (28/11): de quantos em quantos minutos é cada grade do médico
    %w[evaluation_block followup_block].each do |key|
      next unless params.key?(key)

      n = params[key].to_i
      if Crm::AgendaSlots::STEP_RANGE.cover?(n)
        cfg[key] = n
      else
        cfg.delete(key)
      end
    end
    if params.key?(:evaluation_screen_mode)
      cfg['evaluation_screen_mode'] = Crm::AgendaSlots.screen_mode_from('evaluation_screen_mode' => params[:evaluation_screen_mode])
    end
    # ⚖️ item 422: régua de carga (liga/desliga, alvo, teto, limite do encaixe, espaçamento, dias)
    if params.key?(:load_balance)
      raw = params.require(:load_balance).permit(:enabled, :target, :ceiling, :insist, :spacing, :balance_days).to_h
      cfg['load_balance'] = Crm::AgendaSlots.balance_from('load_balance' => raw)
    end
    # horários fechados com o cadeado (almoço, ausência do médico...)
    if params.key?(:blocked)
      cfg['blocked'] = Array(params[:blocked]).map do |b|
        b.permit(:date, :time, :unit, :doctor, :lane).to_h
      end
    end
    # dias fechados (feriado, congresso, folga...): string = dia INTEIRO;
    # item 267: {date, unit} ou {date, doctor} = só aquela unidade / aquele médico
    cfg['blocked_days'] = sanitize_blocked_days(params[:blocked_days]) if params.key?(:blocked_days)
    # médicos com a agenda FECHADA (item 76): janelas deles somem de toda
    # parte (agenda, ocupação, saúde) até reabrir
    cfg['closed_doctors'] = Array(params[:closed_doctors]).map(&:to_s) if params.key?(:closed_doctors)
    # locais de cirurgia (clínicas parceiras — IOP etc.) do trilho de cirurgias
    if params.key?(:surgery_locations)
      cfg['surgery_locations'] = Array(params[:surgery_locations]).map do |l|
        l.permit(:key, :label).to_h
      end.select { |l| l['label'].present? }
    end
    # 💰 item 324: valores pré-configurados por tipo de atendimento (só admin)
    if params.key?(:appointment_prices) && Current.account_user.administrator?
      cfg[Crm::AppointmentPrice::KEY] = Crm::AppointmentPrice.sanitize(params[:appointment_prices])
    end
    # 🔬 janela de EXAMES (unidade + dia + horário + bloco) — 23/09
    if params.key?(:exam_windows)
      cfg['exam_windows'] = Array(params[:exam_windows]).map do |w|
        w.permit(:dow, :unit, :start, :end, :block).to_h
      end
    end
    # janelas da SALA CIRÚRGICA (clínica parceira + dia + horário + bloco)
    if params.key?(:surgery_windows)
      cfg['surgery_windows'] = Array(params[:surgery_windows]).map do |w|
        w.permit(:dow, :location, :start, :end, :block).to_h
      end
    end
    # 🏷️ item 200: o que acontece quando uma consulta é marcada/remarcada/
    # cancelada (etiquetas + coluna do card) — tela Agendamentos → Ajustes, só admin
    if params.key?(:booking) && Current.account_user.administrator?
      raw = params[:booking].respond_to?(:permit) ? params[:booking] : ActionController::Parameters.new(params[:booking].to_h)
      booking = raw.permit(:stage_id, :cancel_stage_id, :budget_stage_id, :labels_enabled, labels: %i[created rescheduled canceled]).to_h
      valid_stage_ids = Crm::Stage.joins(:pipeline).where(crm_pipelines: { account_id: Current.account.id }).pluck(:id)
      cfg['booking'] = {
        'labels_enabled' => ActiveModel::Type::Boolean.new.cast(booking['labels_enabled']) != false,
        'labels' => (booking['labels'] || {}).to_h.transform_values { |v| v.to_s.strip.downcase.gsub(/[^\p{L}\p{N}_-]/, '')[0, 40] }.compact_blank,
        'stage_id' => (valid_stage_ids.include?(booking['stage_id'].to_i) ? booking['stage_id'].to_i : nil),
        'cancel_stage_id' => (valid_stage_ids.include?(booking['cancel_stage_id'].to_i) ? booking['cancel_stage_id'].to_i : nil),
        # 💰 item 236: coluna de "Envio de Orçamento" (o card anda sozinho quando a clínica manda um valor)
        'budget_stage_id' => (valid_stage_ids.include?(booking['budget_stage_id'].to_i) ? booking['budget_stage_id'].to_i : nil)
      }
    end
    # tema visual dos ambientes (Santorini, Flor del Mar...) — escolha do admin
    cfg['theme'] = params[:theme].to_s if params.key?(:theme)
    # 🧑‍🤝‍🧑 PAINÉIS POR PESSOA (rodada 160): variantes de um painel-base com
    # layout próprio (blocos/cards/cores) — [{id, name, base, user_ids}]. Só
    # admin. Quem está em user_ids fica atribuído à variante; variante
    # removida leva junto as atribuições e os layouts dela.
    if params.key?(:panel_variants) && Current.account_user.administrator?
      before = Array(cfg['panel_variants'])
      before_keys = before.map { |v| "variant:#{v['id']}" }
      valid_users = Current.account.users.pluck(:id)
      variants = Array(params[:panel_variants]).first(20).filter_map do |raw|
        v = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
        base = v['base'].to_s
        name = v['name'].to_s.strip[0, 40]
        next unless %w[agendamento conducao cirurgia medico gestor].include?(base)
        next if name.blank?

        {
          'id' => v['id'].to_s.downcase.gsub(/[^a-z0-9_]/, '')[0, 24].presence || "v#{SecureRandom.hex(4)}",
          'name' => name,
          'base' => base,
          'user_ids' => Array(v['user_ids']).map(&:to_i).select { |u| valid_users.include?(u) }.uniq.first(50)
        }
      end
      cfg['panel_variants'] = variants.uniq { |v| v['id'] }
      assignments = (cfg['panel_assignments'] || {}).dup
      removed = before_keys - cfg['panel_variants'].map { |v| "variant:#{v['id']}" }
      assignments = assignments.reject { |_, k| removed.include?(k.to_s) }
      # Rodada 4: os layouts são mesclados painel a painel na gravação — a
      # variante removida vira "null" (apaga só o layout dela, não os outros)
      PANEL_LAYOUT_KEYS.each { |key| cfg[key] = removed.index_with { nil } } if removed.any?
      # a lista de pessoas da variante É a atribuição: entra quem está nela,
      # sai quem saiu dela (e apontava pra ela)
      cfg['panel_variants'].each do |v|
        key = "variant:#{v['id']}"
        was = before.find { |b| b['id'] == v['id'] }
        Array(was&.dig('user_ids')).map(&:to_s).each do |uid|
          assignments.delete(uid) if assignments[uid] == key && v['user_ids'].exclude?(uid.to_i)
        end
        v['user_ids'].each { |uid| assignments[uid.to_s] = key }
      end
      cfg['panel_assignments'] = assignments
    end
    # qual versão do Meu Painel cada agente vê ({user_id => panel_key})
    if params.key?(:panel_assignments)
      cfg['panel_assignments'] = params.require(:panel_assignments)
                                       .permit!.to_h.transform_values(&:to_s)
    end
    # qual LOGIN o Atendimento IA usa pra responder (Configurações → Painéis)
    # — alimenta o bloco "Meu desempenho" (a pessoa se compara com o robô)
    if params.key?(:ai_user_id)
      uid = params[:ai_user_id].presence&.to_i
      cfg['ai_user_id'] = uid && Current.account.users.exists?(id: uid) ? uid : nil
    end
    # LAYOUT da fileira de indicadores por painel (item 142): ordem dos cards
    # (arrasto magnético) + cards ocultos + COR escolhida por card (item 143)
    # — {painel => {order: [], hidden: [], colors: {id => grad}}}
    # Rodada 4 (#351): a tela manda SÓ o painel que editou e o servidor mescla
    # painel a painel (save_agenda_keys!); painel enviado como null = apagar
    if params.key?(:kpi_layout)
      raw = params.require(:kpi_layout).permit!.to_h
      cfg['kpi_layout'] = raw.slice(*layout_panel_keys(cfg)).transform_values do |v|
        next nil if v.nil?

        h = v.to_h
        # item 239: sem teto prático de cards (200), card GRANDE (2×2, resumo) e
        # ESPAÇOS vazios ("gap:…") que entram na ordem como um card qualquer
        {
          'order' => Array(h['order']).map { |x| x.to_s[0, 40] }.reject(&:blank?).first(KPI_LAYOUT_MAX),
          'hidden' => Array(h['hidden']).map { |x| x.to_s[0, 40] }.reject(&:blank?).first(KPI_LAYOUT_MAX),
          'colors' => sanitize_kpi_colors(h['colors']),
          'sizes' => (h['sizes'] || {}).to_h.to_a.first(KPI_LAYOUT_MAX).each_with_object({}) do |(k, size), acc|
            acc[k.to_s[0, 40]] = 'lg' if size.to_s == 'lg' && k.present?
          end,
          'spacers' => Array(h['spacers']).map(&:to_s).grep(/\Agap:[a-z0-9]{1,20}\z/).uniq.first(60),
          # item 276: cards por linha (3 · 4 · 6); ausente = 4
          'cols' => h['cols'].to_i.between?(2, 12) ? h['cols'].to_i : nil, # 2–12 (fase quadrados); 12 = livre
          # item 276: grade já em quadrados (senão é a antiga de 12 colunas e o painel converte)
          'grid_units' => ActiveModel::Type::Boolean.new.cast(h['grid_units']) ? true : nil,
          # item 277: grade LIVRE de 12 colunas (a do Painel do empresário)
          'grid_free' => ActiveModel::Type::Boolean.new.cast(h['grid_free']) ? true : nil,
          # item 275: divisórias com título ({"div:abc" => "Início da jornada"})
          'dividers' => (h['dividers'] || {}).to_h.to_a.first(30).each_with_object({}) do |(k, label), acc|
            acc[k.to_s] = label.to_s.strip[0, 60] if k.to_s.match?(/\Adiv:[a-z0-9]{1,20}\z/) && label.to_s.strip.present?
          end,
          # item 248: modelo aplicado (para "restaurar o modelo") + julgamento pela média histórica
          'preset' => h['preset'].to_s[/\A[a-z0-9_-]{1,40}\z/],
          'judge' => ActiveModel::Type::Boolean.new.cast(h['judge']) || false,
          # item 266: linha de tendência nos gráficos do painel
          'trend' => ActiveModel::Type::Boolean.new.cast(h['trend']) || false,
          # item 266b: grade do ímã dos cards ({id,x,y,w,h}); ausente → o painel monta pela ordem
          'grid' => sanitize_tile_grid(h['grid'], min_w: 1),
          # item 269: paleta automática dos indicadores (família + nível); ausente = ligada
          'auto_palette' => h.key?('auto_palette') ? ActiveModel::Type::Boolean.new.cast(h['auto_palette']) == true : nil
        }.compact
      end
    end
    # ORDEM DOS BLOCOS do Meu Painel (item 143): arrasto magnético em TODOS
    # os blocos — duas áreas (acima e abaixo do seletor de painel), pode
    # cruzar entre elas — {painel => {top: [ids], main: [ids]}}
    # (Rodada 4: também só o painel editado; null = apagar — "restaurar o padrão")
    if params.key?(:block_layout)
      raw = params.require(:block_layout).permit!.to_h
      cfg['block_layout'] = raw.slice(*layout_panel_keys(cfg)).transform_values do |v|
        next nil if v.nil?

        h = v.to_h
        {
          'top' => Array(h['top']).map { |x| x.to_s[0, 40] }.reject(&:blank?).first(20),
          'main' => Array(h['main']).map { |x| x.to_s[0, 40] }.reject(&:blank?).first(20),
          # item 248: blocos em MEIA largura (lado a lado) — divide o painel na horizontal
          'half' => Array(h['half']).map { |x| x.to_s[0, 40] }.reject(&:blank?).first(20),
          # item 266: grade do ímã por área ({id,x,y,w} em colunas/linhas) + trava
          'grid_top' => sanitize_block_grid(h['grid_top']),
          'grid_main' => sanitize_block_grid(h['grid_main']),
          'locked' => ActiveModel::Type::Boolean.new.cast(h['locked']) || false
        }.compact
      end
    end
    # 🍎🍊 PALETAS do Meu Painel por painel (rodada 162): modo do painel (cor
    # do dia / paleta fixa / salada de frutas) + paleta por bloco —
    # {painel => {mode, key, blocks: {bloco => paleta}}}; entrada vazia some
    if params.key?(:panel_palettes)
      raw = params.require(:panel_palettes).permit!.to_h
      # (Rodada 4: só o painel editado; entrada vazia ou null = apaga a daquele painel)
      known = layout_panel_keys(cfg) + REPORT_PALETTE_SCOPES
      cfg['panel_palettes'] = raw.select { |scope, _v| known.include?(scope) || scope.to_s.match?(PALETTE_SCOPE_PATTERN) }
                                 .first(PALETTE_SCOPES_PER_REQUEST).to_h.transform_values do |v|
        v.nil? ? nil : sanitize_panel_palette(v)
      end
    end
    # CARDS DE INDICADOR criados pelo admin no "+" do Meu Painel (item 141):
    # indicador pronto OU fórmula sobre o cesto de indicadores, com cor,
    # formato e painel de destino. Sanitizado campo a campo.
    # Lista inteira = tela de antes da Rodada 4. A tela nova manda só o que
    # mudou em `custom_kpis_patch` (mesclado pelo id na gravação — ver
    # save_agenda_keys!).
    if params.key?(:custom_kpis)
      cfg['custom_kpis'] = Array(params[:custom_kpis]).first(KPI_LAYOUT_MAX).filter_map { |kpi_raw| sanitize_custom_kpi(kpi_raw) }
    end
    # TEMA por painel do Meu Painel ({painel => tema}) — opção do admin
    # (item 140): cada ambiente com sua família de cores
    if params.key?(:panel_themes)
      raw = params.require(:panel_themes).permit!.to_h
      cfg['panel_themes'] = raw.slice('agendamento', 'conducao', 'cirurgia', 'medico', 'gestor')
                               .transform_values { |v| v.to_s[/\A[a-z_]{1,30}\z/] }.compact
    end
    # MÉTRICAS do "Meu desempenho" por pessoa ({user_id => [chaves]}) —
    # o admin propõe o painel individual de cada função (item 139)
    if params.key?(:performance_metrics)
      raw = params.require(:performance_metrics).permit!.to_h
      valid_ids = Current.account.users.pluck(:id).map(&:to_s)
      cfg['performance_metrics'] = raw.slice(*valid_ids).transform_values do |keys|
        Array(keys).map(&:to_s) & Crm::AgentPerformance::METRIC_KEYS
      end.reject { |_, v| v.empty? }
    end
    # RESPONSÁVEL por painel ({painel => user_id}) — o nome aparece na
    # pílula do Meu Painel ("Cirurgias · Elizangela"). Configurações → Painéis.
    if params.key?(:panel_owners)
      raw = params.require(:panel_owners).permit!.to_h
      cfg['panel_owners'] = raw.slice('agendamento', 'conducao', 'cirurgia')
                               .transform_values { |v| v.presence&.to_i }.compact
    end
    # 🧹 LISTA LIMPA (item 214): atendentes veem os cartões de Conversas sem a
    # coluna do CRM e sem etiquetas (elas não querem); admins veem tudo.
    cfg['list_clean_for_agents'] = ActiveModel::Type::Boolean.new.cast(params[:list_clean_for_agents]) == true if params.key?(:list_clean_for_agents)
    # modos (pedido 23/09 noite): full = tudo · no_stage = só sem a coluna · clean = sem coluna e etiquetas
    if params.key?(:list_clean_mode) && LIST_CLEAN_MODES.include?(params[:list_clean_mode].to_s)
      cfg['list_clean_mode'] = params[:list_clean_mode].to_s
    end
    # 🎨 COR DE CADA PESSOA (item 212): {user_id => '#hex'} escolhida pelo
    # admin em Configurações → Painéis; vale na lista de Conversas (crachá +
    # pílula), no painel da conversa e no filtro "quem cuida". Sem entrada =
    # cor automática (ordem de entrada na equipe).
    if params.key?(:person_colors)
      raw = params.require(:person_colors).permit!.to_h
      valid_ids = Current.account.users.pluck(:id).map(&:to_s)
      cfg['person_colors'] = raw.slice(*valid_ids).transform_values { |v| v.to_s.strip.downcase }
                                .select { |_, v| v.match?(/\A#[0-9a-f]{6}\z/) }
    end
    # METAS por painel ({painel => {indicador => meta mensal}}): os cards
    # do Meu Painel mudam de cor conforme o desempenho contra a meta
    if params.key?(:panel_goals)
      cfg['panel_goals'] = params.require(:panel_goals).permit!.to_h
                                 .transform_values { |g| g.to_h.transform_values(&:to_f) }
    end
    # conferência do dia: RESPONSÁVEIS (consultas/cirurgias) + prazo — se
    # passar do horário sem conferir, nasce a tarefa "Concluir a conferência"
    if params.key?(:attendance_owners)
      cfg['attendance_owners'] = params.require(:attendance_owners)
                                       .permit(:consulta_user_id, :cirurgia_user_id, :deadline)
                                       .to_h
                                       .transform_values(&:presence)
    end
    # 🔁 item 343 (13/10): EQUIPE DOS RETORNOS — retorno não tem dono
    # individual; as pessoas daqui veem todos e quem pegar primeiro assume.
    # Decisão de gestão: só o administrador escolhe.
    if params.key?(:retorno_team_user_ids) && Current.account_user.administrator?
      ids = Array(params[:retorno_team_user_ids]).map(&:to_i).select(&:positive?).uniq
      cfg[Crm::TaskOwner::RETORNO_TEAM_KEY] = Current.account.users.where(id: ids).pluck(:id)
    end
    # 27/09: PAPEL E RESPONSABILIDADES de cada pessoa — o Mentor do Time julga
    # cada um pelo próprio papel (fechamento de cirurgia ≠ linha de frente)
    cfg['team_roles'] = sanitize_team_roles(params[:team_roles]) if params.key?(:team_roles) && Current.account_user.administrator?
    # conferência do dia → CRM: para onde vai o card em cada caso
    if params.key?(:attendance_stages)
      cfg['attendance_stages'] = params.require(:attendance_stages)
                                       .permit(:attended_stage_id, :missed_stage_id, :indicated_stage_id,
                                               :not_indicated_stage_id, :awaiting_exam_stage_id,
                                               :surgery_done_stage_id, :surgery_missed_stage_id)
                                       .to_h.transform_values { |v| v.presence&.to_i }
    end
    # Central do Paciente: quem são os MÉDICOS no sistema (editam anotações
    # clínicas) e se a equipe pode visualizar as anotações (LGPD: fechado
    # por padrão)
    if params.key?(:clinical_access) # (cadeado de admin checado no topo do método)
      access = params.require(:clinical_access).permit(:team_view, doctor_user_ids: []).to_h
      cfg['clinical_access'] = {
        'doctor_user_ids' => Array(access['doctor_user_ids']).map(&:to_i),
        'team_view' => ActiveModel::Type::Boolean.new.cast(access['team_view']) == true
      }
    end
    # PAINÉIS DO CONSTRUTOR salvos por CONTA (06/08): cada um vira uma pílula
    # no Meu Painel e pode ser atribuído ao time — só admin mexe
    if params.key?(:custom_panels) && Current.account_user.administrator?
      cfg['custom_panels'] = Array(params[:custom_panels]).first(24).map do |p|
        panel = p.permit(:id, :name, :palette, widgets: [:key, :size]).to_h
        {
          'id' => panel['id'].to_s.downcase.gsub(/[^a-z0-9\-]/, '')[0, 40],
          'name' => panel['name'].to_s[0, 60],
          'palette' => panel['palette'].to_s[0, 20],
          'widgets' => Array(panel['widgets']).first(40).map do |w|
            { 'key' => w['key'].to_s[0, 40], 'size' => %w[sm md lg].include?(w['size']) ? w['size'] : 'sm' }
          end
        }
      end.select { |p| p['id'].present? && p['name'].present? && p['widgets'].any? }
    end
    # painel PRINCIPAL da conta: o padrão do Meu Painel para quem não tem
    # painel atribuído ('' volta ao padrão de fábrica) — só admin
    cfg['main_panel'] = params[:main_panel].to_s[0, 60].presence if params.key?(:main_panel) && Current.account_user.administrator?
    # 📌 PRO MAX (item 129): histórico de AÇÕES DA EMPRESA (LP nova no ar,
    # campanha X, deploy…) — marcadores na linha do tempo do estúdio, para
    # entender o que cada ação gerou. Lista inteira substituída a cada save.
    if params.key?(:company_actions) && Current.account_user.administrator?
      cfg['company_actions'] = Array(params[:company_actions]).first(200).filter_map do |raw|
        a = raw.permit(:id, :date, :title, :category, :notes).to_h
        date = begin
          Date.iso8601(a['date'].to_s).iso8601
        rescue StandardError
          nil
        end
        title = a['title'].to_s.strip[0, 80]
        next if date.blank? || title.blank?

        {
          'id' => a['id'].presence || SecureRandom.hex(4),
          'date' => date,
          'title' => title,
          'category' => %w[campanha pagina sistema whatsapp outro].include?(a['category']) ? a['category'] : 'outro',
          'notes' => a['notes'].to_s[0, 240].presence
        }.compact
      end.sort_by { |a| a['date'] }
    end
    # 🕐 HORÁRIO DE ENVIO dos robôs de follow-up (item 147): janela em que as
    # cutucadas podem sair — padrão 08h–20h SP; 0–24 = a qualquer hora do dia
    # (aproveita a janela de 24h do WhatsApp em vez de empilhar pro dia
    # seguinte). Etapa que vence fora da janela espera ela reabrir. Só admin.
    if params.key?(:followup_hours) && Current.account_user.administrator?
      raw = params.require(:followup_hours).permit(:start, :end).to_h
      h_start = raw['start'].to_i.clamp(0, 23)
      h_end = raw['end'].to_i.clamp(1, 24)
      cfg['followup_hours'] = { 'start' => h_start, 'end' => h_end } if h_start < h_end
    end
    # 🚦 RITMO DE ENVIO por número (item 345): até N cutucadas a cada M min
    # por caixa — evita a rajada das 08:00 que parece spam para a Meta.
    # Inválido → padrão 5 a cada 5; per_window 0 = sem limite. Só admin.
    if params.key?(:followup_pace) && Current.account_user.administrator?
      cfg['followup_pace'] = Crm::FollowupBotJob.pace_config(params.require(:followup_pace).permit(:per_window, :minutes).to_h)
    end
    # 🏷️ ETIQUETAS QUE ENCERRAM O FOLLOW-UP (rodada 158): contato ou conversa
    # com uma delas não recebe cutucada de NENHUM robô (além das fixas
    # nao_perturbe / perda_* do job). Ex.: att_encerrado. Só admin.
    if params.key?(:followup_stop_labels) && Current.account_user.administrator?
      cfg['followup_stop_labels'] = Array(params[:followup_stop_labels])
                                    .map { |l| l.to_s.strip.downcase }.reject(&:blank?).uniq.first(30)
    end
    # 📅 LEMBRETES DO DIA DA CONSULTA (item 156): D-1 véspera c/ confirmação
    # + D-0 no dia (ex.: 07h) — cada régua com hora, caixa e mensagem modelo
    if params.key?(:appointment_reminders) && Current.account_user.administrator?
      cfg['appointment_reminders'] = sanitize_appointment_reminders(params[:appointment_reminders])
    end
    # item 256: pesquisa de satisfação pós-cirurgia (NPS)
    cfg[Crm::NpsSurvey::CONFIG_KEY] = sanitize_nps_survey(params[:nps_survey]) if params.key?(:nps_survey) && Current.account_user.administrator?
    # item 253: interruptor geral do agente "Confirmação de consulta" (Agentes de IA)
    if params.key?(:appointment_confirmation) && Current.account_user.administrator?
      cfg[Crm::AppointmentReminderSendJob::MASTER_KEY] = appointment_confirmation_cfg(cfg[Crm::AppointmentReminderSendJob::MASTER_KEY])
    end
    cfg = save_agenda_keys!(before, cfg, custom_kpis_patch)
    render json: {
      agenda_windows: cfg['windows'] || [],
      agenda_blocked: cfg['blocked'] || [],
      agenda_blocked_days: cfg['blocked_days'] || [],
      agenda_open_days: cfg['open_days'] || [], # item 375
      agenda_closed_doctors: cfg['closed_doctors'] || [],
      agenda_ai_rules: cfg['ai_rules'].to_s,
      attendance_stages: cfg['attendance_stages'] || {},
      attendance_owners: cfg['attendance_owners'] || {},
      retorno_team_user_ids: Array(cfg[Crm::TaskOwner::RETORNO_TEAM_KEY]), # 🔁 item 343
      team_roles: cfg['team_roles'] || {},
      surgery_locations: cfg['surgery_locations'] || [],
      surgery_windows: cfg['surgery_windows'] || [],
      exam_windows: cfg['exam_windows'] || [],
      appointment_prices: Crm::AppointmentPrice::DEFAULTS.merge(cfg[Crm::AppointmentPrice::KEY] || {}), # 💰 item 324
      agenda_theme: cfg['theme'],
      panel_assignments: cfg['panel_assignments'] || {},
      panel_owners: panel_owners_json(cfg),
      ai_user_id: cfg['ai_user_id'],
      panel_themes: cfg['panel_themes'] || {},
      custom_kpis: cfg['custom_kpis'] || [],
      kpi_layout: cfg['kpi_layout'] || {},
      block_layout: cfg['block_layout'] || {},
      panel_palettes: cfg['panel_palettes'] || {},
      person_colors: cfg['person_colors'] || {},
      list_clean_for_agents: cfg['list_clean_for_agents'] == true,
      list_clean_mode: list_clean_mode(cfg),
      performance_metrics: cfg['performance_metrics'] || {},
      clinical_access: cfg['clinical_access'] || {},
      followup_hours: cfg['followup_hours'] || { 'start' => 8, 'end' => 20 },
      followup_pace: Crm::FollowupBotJob.pace_config(cfg['followup_pace']), # 🚦 item 345
      followup_stop_labels: cfg['followup_stop_labels'] || [],
      appointment_reminders: cfg['appointment_reminders'] || {},
      appointment_reminders_state: cfg[Crm::AppointmentReminderSendJob::STATE_KEY] || {},
      panel_variants: cfg['panel_variants'] || []
    }
  end

  # chaves de painel que aceitam layout (fileira/blocos): os 5 fixos + as
  # variantes por pessoa existentes (rodada 160)
  def layout_panel_keys(cfg)
    %w[agendamento conducao cirurgia medico gestor] +
      Array(cfg['panel_variants']).map { |v| "variant:#{v['id']}" }
  end

  # chaves do agenda_config guardadas POR PAINEL (fileira de indicadores,
  # blocos e paletas do Meu Painel)
  PANEL_LAYOUT_KEYS = %w[kpi_layout block_layout panel_palettes].freeze

  # Rodada 4 (#351): grava sob trava (Cevico::SettingMerge) SÓ as chaves que o
  # update_agenda mexeu nesta requisição, em cima da foto fresca do banco. As
  # chaves por painel são mescladas PAINEL A PAINEL: a tela manda só o painel
  # editado; painel enviado como null é apagado. Assim dois administradores em
  # painéis diferentes (ou duas abas) não apagam o trabalho um do outro, e as
  # chaves dos jobs (recorde, aniversários, estado dos lembretes…) nunca são
  # tocadas por quem só arrastou um card. Devolve a coluna gravada.
  # item 253 + 🔁 343: o interruptor geral da Confirmação de consulta e quem
  # recebe as tarefas dela (id ou 'retorno_team') — mexe só no que chegou
  def appointment_confirmation_cfg(current)
    conf = (current.is_a?(Hash) ? current : {}).dup
    incoming = params.require(:appointment_confirmation)
    if incoming.key?(:enabled)
      conf['enabled'] = ActiveModel::Type::Boolean.new.cast(incoming[:enabled]) == true
      conf['updated_at'] = Time.current.iso8601
    end
    conf['task_assignee_id'] = incoming[:task_assignee_id].to_s.presence if incoming.key?(:task_assignee_id)
    conf
  end

  def save_agenda_keys!(before, cfg, kpis_patch = nil)
    changed = cfg.reject { |key, value| before.key?(key) && before[key] == value }
    Cevico::SettingMerge.merge!(crm_settings, :agenda_config) do |fresh|
      changed.each do |key, value|
        fresh[key] = PANEL_LAYOUT_KEYS.include?(key) ? merge_panels(fresh[key], value) : value
      end
      fresh['custom_kpis'] = apply_custom_kpis_patch(fresh['custom_kpis'], kpis_patch) if kpis_patch
      fresh
    end
  end

  # um card de indicador do "+" do Meu Painel (item 141), sanitizado campo a
  # campo; nil = descartado (sem nome ou fórmula com caractere estranho)
  def sanitize_custom_kpi(raw) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    k = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
    expr = k['expr'].to_s.strip[0, 200]
    return if expr.blank? || expr !~ %r{\A[a-z0-9_+\-*/().\s]+\z}i
    return if k['label'].to_s.strip.blank?

    {
      'id' => k['id'].to_s[/\A[a-z0-9_-]{1,40}\z/i] || SecureRandom.hex(4),
      'label' => k['label'].to_s.strip[0, 60],
      'expr' => expr,
      'format' => %w[number percent currency].include?(k['format'].to_s) ? k['format'].to_s : 'number',
      'color' => k['color'].to_s[0, 120],
      'icon' => k['icon'].to_s[/\Ai-lucide-[a-z0-9-]{1,40}\z/] || 'i-lucide-sparkles',
      # item 241: ícone escolhido À MÃO no construtor (senão o nome decide)
      'icon_manual' => ActiveModel::Type::Boolean.new.cast(k['icon_manual']) || false,
      'panel' => %w[all agendamento conducao cirurgia medico gestor].include?(k['panel'].to_s) ? k['panel'].to_s : 'all',
      'note' => k['note'].to_s.strip[0, 200],
      # 🔒 auditoria R2 (#350): marca "só Financeiro" dos modelos prontos —
      # o Meu Painel esconde o card de quem não pode ver dinheiro
      'finance' => ActiveModel::Type::Boolean.new.cast(k['finance']) || false
    }
  end

  # 🔒 Rodada 4 (#351): o que a tela mudou nos cards de indicador —
  # { upsert: [cards criados/editados], remove: [ids], remove_prefix: 'painel_p_' }
  # (o "modelo pronto" troca todos os cards dele de uma vez). nil = não veio.
  def custom_kpis_patch
    raw = params[:custom_kpis_patch]
    return unless raw.is_a?(ActionController::Parameters)

    {
      'upsert' => Array(raw[:upsert]).first(KPI_LAYOUT_MAX).filter_map { |k| sanitize_custom_kpi(k) },
      'remove' => Array(raw[:remove]).filter_map { |id| id.to_s[/\A[a-z0-9_-]{1,40}\z/i] },
      'remove_prefix' => raw[:remove_prefix].to_s[/\A[a-z0-9_:-]{1,40}\z/i]
    }
  end

  # aplica o patch em cima da lista FRESCA do banco, pelo id: dois admins
  # criando/apagando cards ao mesmo tempo não apagam o card um do outro
  def apply_custom_kpis_patch(saved, patch)
    list = Array(saved).select { |k| k.is_a?(Hash) }.reject { |k| patch['remove'].include?(k['id'].to_s) }
    list = list.reject { |k| k['id'].to_s.start_with?(patch['remove_prefix']) } if patch['remove_prefix']
    patch['upsert'].each do |kpi|
      i = list.index { |k| k['id'] == kpi['id'] }
      i ? list[i] = kpi : list << kpi
    end
    list.first(KPI_LAYOUT_MAX)
  end

  def merge_panels(saved, incoming)
    base = saved.is_a?(Hash) ? saved.dup : {}
    (incoming || {}).each do |panel, layout|
      if layout.nil?
        base.delete(panel)
      else
        base[panel] = layout
      end
    end
    base
  end

  # cada régua (d1/d0) do lembrete: liga/desliga, hora cheia, caixa do
  # WhatsApp e a mensagem modelo (mesmo formato das Campanhas); lixo cai fora
  # item 253 (26/09): QUANTOS lembretes quiser (chaves d0..d7 = dias antes). O que
  # não vem na lista é apagado. Cada um tem modo sombra/ao vivo, modelo POR
  # UNIDADE (units.paulista / units.tatuape) + geral, valor padrão, modalidades
  # atendidas e a ponte de fim de semana (sexta → segunda, só para 1–2 dias antes)
  def sanitize_appointment_reminders(raw)
    return {} unless raw.is_a?(ActionController::Parameters)

    (Crm::AppointmentReminderSendJob::REGUAS & raw.keys).index_with do |regua|
      r = raw[regua].is_a?(ActionController::Parameters) ? raw[regua] : ActionController::Parameters.new
      {
        'enabled' => ActiveModel::Type::Boolean.new.cast(r[:enabled]) == true,
        'hour' => r[:hour].to_i.clamp(0, 23),
        'inbox_id' => r[:inbox_id].to_i,
        # item 310: caixas que TAMBÉM enviam — o lembrete sai pela caixa em que o
        # paciente já conversa; a `inbox_id` fica como padrão (paciente sem conversa)
        'inbox_ids' => (Array(r[:inbox_ids]).map(&:to_i) & (Current.account.inboxes.pluck(:id) - [r[:inbox_id].to_i])).presence,
        # item 312: colunas do CRM que recebem (vazio = todas)
        'stage_ids' => (Array(r[:stage_ids]).map(&:to_i) & reminder_stage_ids).presence,
        'template_params' => reminder_template_params(r[:template_params]),
        'message_preview' => r[:message_preview].to_s[0, 2000].presence
      }.merge(sanitize_reminder_extras(r)).compact
    end
  end

  # item 256: pesquisa de satisfação — tipos de cirurgia (palavras + dias depois),
  # modo, hora, caixa, modelo da Meta, links e intervalo mínimo entre pesquisas
  def sanitize_nps_survey(raw) # rubocop:disable Metrics/AbcSize, Metrics/MethodLength, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return {} unless raw.is_a?(ActionController::Parameters)

    rules = Array(raw[:rules]).first(10).filter_map do |r|
      next unless r.is_a?(ActionController::Parameters)

      label = r[:label].to_s.strip.first(40)
      next if label.blank?

      { 'key' => (r[:key].to_s.presence || label).parameterize(separator: '_').first(30), 'label' => label,
        'days_after' => r[:days_after].to_i.clamp(1, 365), 'enabled' => ActiveModel::Type::Boolean.new.cast(r[:enabled]) != false,
        'keywords' => Array(r[:keywords]).map { |w| w.to_s.strip.downcase.first(30) }.compact_blank.uniq.first(30) }
    end
    {
      'enabled' => ActiveModel::Type::Boolean.new.cast(raw[:enabled]) == true,
      'mode' => raw[:mode].to_s == 'live' ? 'live' : 'shadow',
      'hour' => raw[:hour].to_i.clamp(0, 23),
      'inbox_id' => raw[:inbox_id].to_i,
      'template_params' => reminder_template_params(raw[:template_params]),
      'message_preview' => raw[:message_preview].to_s[0, 2000].presence,
      'google_review_url' => safe_url(raw[:google_review_url]),
      'complaint_form_url' => safe_url(raw[:complaint_form_url]),
      'min_interval_days' => raw[:min_interval_days].to_i.positive? ? raw[:min_interval_days].to_i.clamp(7, 365) : 60,
      'rules' => rules.presence,
      'updated_at' => Time.current.iso8601
    }.merge(sanitize_nps_extras(raw)).compact
  end

  # 27/09 (NPS v1.1 do N8N): recuperação de atrasados, lembrete para quem não
  # respondeu (modelo da Meta) e agradecimento com o link do Google (sem IA)
  def sanitize_nps_extras(raw) # rubocop:disable Metrics/AbcSize
    rem = raw[:reminder].is_a?(ActionController::Parameters) ? raw[:reminder] : nil
    reminder = if rem
                 { 'enabled' => ActiveModel::Type::Boolean.new.cast(rem[:enabled]) == true,
                   'hours' => rem[:hours].to_i.positive? ? rem[:hours].to_i.clamp(1, 72) : Crm::NpsSurvey::DEFAULT_REMINDER_HOURS,
                   'inbox_id' => rem[:inbox_id].to_i.positive? ? rem[:inbox_id].to_i : nil,
                   'template_params' => reminder_template_params(rem[:template_params]),
                   'message_preview' => rem[:message_preview].to_s[0, 2000].presence }.compact
               end
    {
      'catch_up_days' => raw.key?(:catch_up_days) ? raw[:catch_up_days].to_i.clamp(0, 30) : nil,
      'reminder' => reminder,
      'thanks_enabled' => raw.key?(:thanks_enabled) ? ActiveModel::Type::Boolean.new.cast(raw[:thanks_enabled]) == true : nil,
      'thanks_text' => raw[:thanks_text].to_s[0, 1500].presence,
      'thanks_bands' => (Array(raw[:thanks_bands]).map(&:to_s) & Crm::NpsSurvey::BANDS.keys).presence
    }
  end

  def safe_url(value)
    url = value.to_s.strip.first(300)
    url.match?(%r{\Ahttps?://\S+\z}) ? url : nil
  end

  def reminder_template_params(value)
    return nil unless value.is_a?(ActionController::Parameters)

    value.permit(:name, :namespace, :language, :category, processed_params: {}).to_h.presence
  end

  def reminder_stage_ids
    @reminder_stage_ids ||= Crm::Stage.joins(:pipeline).where(crm_pipelines: { account_id: Current.account.id }).pluck(:id)
  end

  def sanitize_reminder_extras(r) # rubocop:disable Naming/MethodParameterName, Metrics/AbcSize, Metrics/CyclomaticComplexity
    units = {}
    if r[:units].is_a?(ActionController::Parameters)
      Crm::AgendaSlots::UNIT_LABELS.each_key do |unit|
        u = r[:units][unit]
        next unless u.is_a?(ActionController::Parameters)

        tp = reminder_template_params(u[:template_params])
        units[unit] = { 'template_params' => tp, 'message_preview' => u[:message_preview].to_s[0, 2000].presence }.compact if tp
      end
    end
    {
      'mode' => r[:mode].to_s == 'live' ? 'live' : 'shadow',
      'default_value' => r[:default_value].to_s.strip[0, 20].presence,
      'weekend_bridge' => ActiveModel::Type::Boolean.new.cast(r[:weekend_bridge]) == true,
      'modalities' => Array(r[:modalities]).map(&:to_s).select { |m| %w[avaliacao retorno teleconsulta exames pos_op].include?(m) }.presence,
      'units' => units.presence,
      'variants' => reminder_variants(r[:variants]).presence, # 🎯 item 327
      'by_inbox' => sanitize_reminder_by_inbox(r[:by_inbox], r[:inbox_ids]),
      'partner' => sanitize_reminder_partner(r[:partner]),
      'followup' => sanitize_reminder_followup(r[:followup])
    }
  end

  # item 314: modelos ESCOLHIDOS para cada caixa de "também envia por" —
  # unidade (Paulista/Tatuapé), geral e o do reforço. Só caixas marcadas.
  def sanitize_reminder_by_inbox(raw, inbox_ids)
    return nil unless raw.is_a?(ActionController::Parameters)

    allowed = Array(inbox_ids).map(&:to_i) & Current.account.inboxes.pluck(:id)
    allowed.index_with { |inbox_id| reminder_inbox_config(raw[inbox_id.to_s]) }.compact.transform_keys(&:to_s).presence
  end

  def reminder_inbox_config(cfg)
    return nil unless cfg.is_a?(ActionController::Parameters)

    {
      'template_params' => reminder_template_params(cfg[:template_params]),
      'message_preview' => cfg[:message_preview].to_s[0, 2000].presence,
      'units' => reminder_units(cfg[:units]).presence,
      'variants' => reminder_variants(cfg[:variants]).presence, # 🎯 item 327
      'followup' => reminder_slot(cfg[:followup])
    }.compact.presence
  end

  # 🎯 item 327: MODELOS PERSONALIZADOS de um bloco — por tipo de atendimento,
  # por médico, ou os dois. Sem tipo nem médico, ou sem nenhum modelo, não entra.
  def reminder_variants(raw) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    Array(raw).first(Crm::ReminderModels::MAX_VARIANTS).filter_map do |v|
      next unless v.is_a?(ActionController::Parameters)

      variant = {
        'id' => v[:id].to_s.gsub(/[^a-z0-9_-]/i, '')[0, 24].presence || SecureRandom.hex(4),
        'modality' => (Crm::ReminderModels::MODALITIES.include?(v[:modality].to_s) ? v[:modality].to_s : nil),
        'doctor' => v[:doctor].to_s.strip[0, 80].presence,
        'template_params' => reminder_template_params(v[:template_params]),
        'message_preview' => v[:message_preview].to_s[0, 2000].presence,
        'units' => reminder_units(v[:units]).presence,
        'followup' => reminder_slot(v[:followup])
      }.compact
      next if variant['modality'].nil? && variant['doctor'].nil?
      next unless Crm::ReminderModels.any?(variant) || variant['followup']

      variant
    end
  end

  # { 'template_params', 'message_preview' } de um bloco de modelo, ou nil
  def reminder_slot(raw)
    tp = raw.is_a?(ActionController::Parameters) ? reminder_template_params(raw[:template_params]) : nil
    tp && { 'template_params' => tp, 'message_preview' => raw[:message_preview].to_s[0, 2000].presence }.compact
  end

  def reminder_units(raw)
    return {} unless raw.is_a?(ActionController::Parameters)

    Crm::AgendaSlots::UNIT_LABELS.keys.index_with { |unit| reminder_slot(raw[unit]) }.compact
  end

  # 🔁 item 288: reforço para quem não respondeu ao lembrete — liga/desliga,
  # horas de espera (padrão 6), até 2 reforços, o modelo da Meta e o modelo
  # próprio dos pacientes do Oftalmofácil. Sem o bloco = desligado.
  def sanitize_reminder_followup(raw) # rubocop:disable Metrics/AbcSize
    return nil unless raw.is_a?(ActionController::Parameters)

    fu = Crm::AppointmentReminderFollowup
    partner = raw[:partner].is_a?(ActionController::Parameters) ? raw[:partner] : ActionController::Parameters.new
    partner_tp = reminder_template_params(partner[:template_params])
    {
      'enabled' => ActiveModel::Type::Boolean.new.cast(raw[:enabled]) == true,
      'hours' => raw[:hours].to_i.positive? ? raw[:hours].to_i.clamp(fu::HOURS_RANGE.min, fu::HOURS_RANGE.max) : fu::DEFAULT_HOURS,
      'max' => raw[:max].to_i.clamp(1, fu::MAX_FOLLOWUPS),
      'template_params' => reminder_template_params(raw[:template_params]),
      'message_preview' => raw[:message_preview].to_s[0, 2000].presence,
      'partner' => partner_tp && { 'template_params' => partner_tp, 'message_preview' => partner[:message_preview].to_s[0, 2000].presence }.compact
    }.compact
  end

  # pacientes do Oftalmofácil (26/09): a caixa escolhida e o modelo dela — só
  # por aqui a cerca dos parceiros libera o lembrete (ver AppointmentReminderSendJob)
  def sanitize_team_roles(raw)
    return {} unless raw.is_a?(ActionController::Parameters)

    ids = Current.account.users.pluck(:id).map(&:to_s)
    raw.to_unsafe_h.slice(*ids).to_h do |uid, r|
      r = r.is_a?(Hash) ? r : {}
      [uid, { 'papel' => r['papel'].to_s.strip[0, 60], 'responsabilidades' => r['responsabilidades'].to_s.strip[0, 1200],
              'updated_at' => Time.current.iso8601 }]
    end.reject { |_, v| v['papel'].blank? && v['responsabilidades'].blank? }
  end

  def sanitize_reminder_partner(raw)
    return nil unless raw.is_a?(ActionController::Parameters)

    {
      'enabled' => ActiveModel::Type::Boolean.new.cast(raw[:enabled]) == true,
      'inbox_id' => raw[:inbox_id].to_i.positive? ? raw[:inbox_id].to_i : nil,
      'template_params' => reminder_template_params(raw[:template_params]),
      'message_preview' => raw[:message_preview].to_s[0, 2000].presence,
      'units' => reminder_units(raw[:units]).presence # 📍 item 392: o modelo de cada unidade
    }.compact
  end

  # Colunas onde o Secretário da Agenda atua: a tela manda a lista de
  # colunas e aqui as automações (card entrou → anotar na Agenda) são
  # criadas/removidas de acordo. Só mexe nas automações com o nome-marcador —
  # automações criadas à mão no Modo Programação ficam intactas.
  SCHEDULER_MARKER = 'Secretário da Agenda (automático)'.freeze
  # rodada 148: automação IRMÃ por coluna — o card entra ANTES da confirmação
  # e a leitura única perdia o horário combinado depois; a irmã escuta as
  # MENSAGENS do paciente na coluna e relê a conversa (1 min de espera junta
  # mensagens picadas; freio de 3 min por paciente; o Applier ainda corta
  # leituras quase simultâneas)
  SCHEDULER_MSG_MARKER = 'Secretário da Agenda (mensagens)'.freeze

  def sync_scheduler_stages
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    wanted = Array(params[:stage_ids]).map(&:to_i).reject(&:zero?).uniq
    managed = Crm::Automation.joins(stage: :pipeline)
                             .where(crm_pipelines: { account_id: Current.account.id })
                             .where(action_type: 'schedule_appointment', name: SCHEDULER_MARKER)

    managed.where.not(stage_id: wanted).destroy_all
    existing_ids = managed.pluck(:stage_id)
    (wanted - existing_ids).each do |stage_id|
      stage = Crm::Stage.joins(:pipeline)
                        .where(crm_pipelines: { account_id: Current.account.id })
                        .find_by(id: stage_id)
      next if stage.blank?

      Crm::Automation.create!(stage_id: stage.id, name: SCHEDULER_MARKER,
                              trigger_type: 'card_entered', action_type: 'schedule_appointment',
                              action_config: {}, active: true)
    end
    sync_scheduler_message_automations(wanted)

    render json: { scheduler_stage_ids: managed.reload.pluck(:stage_id) }
  end

  # mantém as automações-irmãs "Mensagem criada" espelhando as colunas de
  # atuação do Secretário (criadas/removidas junto; as manuais ficam)
  def sync_scheduler_message_automations(wanted)
    managed = Crm::Automation.joins(stage: :pipeline)
                             .where(crm_pipelines: { account_id: Current.account.id })
                             .where(action_type: 'schedule_appointment', name: SCHEDULER_MSG_MARKER)
    managed.where.not(stage_id: wanted).destroy_all
    existing_ids = managed.pluck(:stage_id)
    (wanted - existing_ids).each do |stage_id|
      stage = Crm::Stage.joins(:pipeline)
                        .where(crm_pipelines: { account_id: Current.account.id })
                        .find_by(id: stage_id)
      next if stage.blank?

      Crm::Automation.create!(stage_id: stage.id, name: SCHEDULER_MSG_MARKER,
                              trigger_type: 'message_created', action_type: 'schedule_appointment',
                              delay_minutes: 1,
                              action_config: { 'message_direction' => 'incoming', 'throttle_minutes' => 3 },
                              active: true)
    end
  end

  # Insights comerciais do Consultor Comercial: analisa as conversas que
  # geraram fechamento e grava o relatório p/ a gestão (job assíncrono).
  def sales_insights
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    Crm::SalesInsightsJob.perform_later(Current.account.id)
    render json: { success: true, message: 'Análise iniciada! Os insights aparecem aqui em 1-2 minutos.' }
  end

  # Colunas de atuação de QUALQUER agente de coluna (Analista, Monitor de
  # Fechamento, NPS...): a tela manda agent + stage_ids e as automações
  # marcadas são criadas/removidas — as manuais do Modo Programação ficam.
  AGENT_STAGE_ACTIONS = {
    'conversation' => 'ai_analyze',
    'scheduler' => 'schedule_appointment',
    'closing' => 'closing_extract',
    'nps' => 'nps_score'
  }.freeze

  def agent_marker(agent)
    agent == 'scheduler' ? SCHEDULER_MARKER : "Agente de IA: #{agent} (automático)"
  end

  def sync_agent_stages
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    agent = params[:agent].to_s
    action = AGENT_STAGE_ACTIONS[agent]
    return render json: { error: 'Agente desconhecido.' }, status: :unprocessable_entity if action.blank?

    marker = agent_marker(agent)
    wanted = Array(params[:stage_ids]).map(&:to_i).reject(&:zero?).uniq
    managed = Crm::Automation.joins(stage: :pipeline)
                             .where(crm_pipelines: { account_id: Current.account.id })
                             .where(action_type: action, name: marker)

    managed.where.not(stage_id: wanted).destroy_all
    existing_ids = managed.pluck(:stage_id)
    (wanted - existing_ids).each do |stage_id|
      stage = Crm::Stage.joins(:pipeline)
                        .where(crm_pipelines: { account_id: Current.account.id })
                        .find_by(id: stage_id)
      next if stage.blank?

      Crm::Automation.create!(stage_id: stage.id, name: marker,
                              trigger_type: 'card_entered', action_type: action,
                              action_config: {}, active: true)
    end
    # Secretário: as irmãs "Mensagem criada" acompanham as colunas (rodada 148)
    sync_scheduler_message_automations(wanted) if agent == 'scheduler'

    render json: { agent: agent, stage_ids: managed.reload.pluck(:stage_id) }
  end

  # Preencher a Agenda com o histórico: varre conversas com confirmação de
  # agendamento e registra as consultas (Agente de Agendamento). Admin-only.
  def agenda_backfill
    return render json: { error: 'Apenas administradores.' }, status: :forbidden unless Current.account_user.administrator?

    Crm::AgendaBackfillJob.perform_later(Current.account.id, {
                                           'since_days' => params[:since_days].to_i,
                                           'limit' => params[:limit].to_i
                                         })
    render json: { success: true, message: 'Preenchimento da agenda iniciado! As consultas aparecem na Agenda conforme as conversas são lidas.' }
  end

  # Radar PONTUAL: varredura única (coluna/etiqueta/período/atendente),
  # roda uma vez e não fica ativa
  def radar_scan
    overrides = {
      stage_ids: Array(params[:stage_ids]).map(&:to_i).reject(&:zero?),
      label: params[:label].presence,
      since_hours: params[:since_hours].to_i,
      user_id: params[:user_id].presence&.to_i
    }
    Crm::OpportunityRadarJob.perform_later(Current.account.id, overrides)
    render json: { success: true, message: 'Radar pontual iniciado! Os avisos aparecem no Meu Painel em alguns minutos.' }
  end

  # Mentor do Time pontual (admin): gera o feedback dos últimos 7 dias agora,
  # sem esperar a segunda-feira — bom para testar e para a primeira rodada.
  def run_mentor
    return render json: { error: 'Só administradores rodam o Mentor.' }, status: :forbidden unless Current.account_user.administrator?

    Crm::WeeklyMentorJob.perform_later(Current.account.id)
    render json: { success: true, message: 'Mentor do Time iniciado! Os feedbacks aparecem no Meu Painel em alguns minutos.' }
  end

  # ── Relatório de uso/custo dos agentes de IA ────────────────────────────────

  # ?date=AAAA-MM-DD (23/09): análise de UM dia — totais e quebra por agente
  # daquele dia (fuso da clínica), além dos períodos de sempre
  # ?preset=… (item 321, 03/10): a régua padrão do sistema (hoje, ontem, 7 dias,
  # semana passada, mês, mês passado, 90 dias, ano, personalizado) → `period`
  def ai_usage
    scope = Crm::AiUsage.where(account: Current.account)
    render json: {
      period: usage_period(scope),
      by_agent: usage_breakdown(scope, :agent_key),
      by_model: usage_breakdown(scope, :model),
      periods: {
        today: usage_totals(scope.where(created_at: ActiveSupport::TimeZone['America/Sao_Paulo'].now.all_day)), # dia da clínica, não UTC
        last7: usage_totals(scope.where(created_at: 7.days.ago..Time.current)),
        last30: usage_totals(scope.where(created_at: 30.days.ago..Time.current)),
        all: usage_totals(scope)
      },
      day: usage_day(scope, params[:date])
    }
  end

  def usage_period(scope)
    range = standard_period_range
    return nil if range.nil?

    in_range = scope.where(created_at: range.first..range.last)
    {
      preset: params[:preset], from: range.first.to_date.iso8601, to: range.last.to_date.iso8601,
      totals: usage_totals(in_range),
      by_agent: usage_breakdown(in_range, :agent_key, period: false),
      by_model: usage_breakdown(in_range, :model, period: false)
    }
  end

  def usage_day(scope, raw)
    return nil if raw.blank?

    tz = ActiveSupport::TimeZone['America/Sao_Paulo']
    day = tz.parse(raw.to_s)
    return nil if day.nil?

    day_scope = scope.where(created_at: day.all_day)
    {
      date: day.to_date.iso8601,
      totals: usage_totals(day_scope),
      by_agent: usage_breakdown(day_scope, :agent_key, period: false),
      by_model: usage_breakdown(day_scope, :model, period: false)
    }
  rescue ArgumentError
    nil
  end

  # ── Configurações → Domínio (público das páginas/formulários) ──────────────

  def public_domain
    render json: public_domain_json
  end

  def update_public_domain
    return render json: { error: 'Apenas administradores podem alterar o domínio.' }, status: :forbidden unless Current.account_user.administrator?

    value = Cevico::PublicSite.normalize(params[:host].to_s)
    if params[:host].to_s.present? && value.blank?
      return render json: { error: 'Endereço inválido. Use só o domínio, ex.: sistema.cevico.com.br' }, status: :unprocessable_entity
    end
    if value.present? && !value.match?(/\A[a-z0-9]([a-z0-9.-]*[a-z0-9])?\z/i)
      return render json: { error: 'Endereço inválido. Use só o domínio, sem https:// e sem barras.' }, status: :unprocessable_entity
    end

    Cevico::PublicSite.save_host!(params[:host].to_s)
    render json: public_domain_json
  end

  # HUB (porta de entrada): WhatsApp do atendimento + frase + texto do botão
  def update_public_hub
    return render json: { error: 'Apenas administradores podem alterar o hub.' }, status: :forbidden unless Current.account_user.administrator?

    Cevico::PublicSite.save_hub!(params.permit(:whatsapp, :whatsapp_google, :whatsapp_meta, :roteamento, :tagline, :cta_text).to_h)
    render json: public_domain_json
  end

  # 📊 Rastreamento central (item 117): Pixel da Meta + GA4 — preenche uma
  # vez e toda página publicada (e o hub) sai carimbada, com o nome da
  # página dentro dos eventos
  def update_public_tracking
    return render json: { error: 'Apenas administradores podem alterar isso.' }, status: :forbidden unless Current.account_user.administrator?

    error = tracking_params_error
    return render json: { error: error }, status: :unprocessable_entity if error

    Cevico::PublicSite.save_tracking!('meta_pixel_id' => params[:meta_pixel_id].to_s,
                                      'ga4_id' => params[:ga4_id].to_s,
                                      'gtm_id' => params[:gtm_id].to_s,
                                      'clarity_id' => params[:clarity_id].to_s)
    render json: public_domain_json
  end

  # verifica DNS + resposta HTTPS do domínio (antes/depois de salvar)
  def check_public_domain
    host = Cevico::PublicSite.normalize(params[:host].presence.to_s) || Cevico::PublicSite.host
    return render json: { error: 'Nenhum domínio para verificar.' }, status: :unprocessable_entity if host.blank?

    render json: domain_check_result(host)
  end

  # baixa a planilha agora e devolve uma prévia das primeiras linhas
  def test_sheets
    result = Crm::SheetsSurgeryService.new(account: Current.account).fetch!
    if result[:success]
      render json: result.merge(preview: result[:rows].first(5), rows: nil, count: result[:rows].size)
    else
      render json: result
    end
  end

  private

  # {painel => user_id} vira {painel => {user_id, name}} — o front mostra o
  # 1º nome na pílula do Meu Painel sem depender da lista de agentes
  # modo salvo; sem modo, o booleano antigo ligado vale como "clean"
  def list_clean_mode(cfg)
    mode = cfg['list_clean_mode'].to_s
    return mode if LIST_CLEAN_MODES.include?(mode)

    cfg['list_clean_for_agents'] == true ? 'clean' : 'full'
  end

  def panel_owners_json(cfg)
    owners = cfg['panel_owners'] || {}
    return {} if owners.blank?

    users = Current.account.users.where(id: owners.values).index_by(&:id)
    owners.each_with_object({}) do |(panel, uid), out|
      user = users[uid.to_i]
      next unless user

      out[panel] = { user_id: user.id, name: user.available_name }
    end
  end

  # validação amigável dos IDs do card 📊 Rastreamento
  def tracking_params_error
    ga4 = params[:ga4_id].to_s.strip.upcase
    return 'ID do GA4 inválido — é o código que começa com G-, ex.: G-AB12CD34EF' if ga4.present? && !ga4.match?(/\AG-[A-Z0-9]{4,16}\z/)

    pixel = params[:meta_pixel_id].to_s.strip
    return 'ID do Pixel inválido — é só o número que a Meta mostra, ex.: 1234567890123456' if pixel.present? && pixel.gsub(/\D/, '').blank?

    gtm = params[:gtm_id].to_s.strip.upcase
    return 'ID do Tag Manager inválido — é o código que começa com GTM-, ex.: GTM-MWDV8T35' if gtm.present? && !gtm.match?(/\AGTM-[A-Z0-9]{4,12}\z/)

    clarity = params[:clarity_id].to_s.strip
    if clarity.present? && !clarity.match?(/\A[a-z0-9]{6,20}\z/i)
      return 'ID do Clarity inválido — são as letras e números do projeto, ex.: abc1de2fgh'
    end

    nil
  end

  def public_domain_json
    db_value = InstallationConfig.find_by(name: 'CEVICO_PUBLIC_HOST')&.value.presence
    {
      host: Cevico::PublicSite.host,
      dedicated: Cevico::PublicSite.dedicated_host?,
      app_host: Cevico::PublicSite.app_host,
      from_env: db_value.blank? && ENV['CEVICO_PUBLIC_HOST'].present?,
      example_page_url: Cevico::PublicSite.configured? ? Cevico::PublicSite.page_url('preoperatorio') : nil,
      example_form_url: "#{Cevico::PublicSite.base_url}/forms/…",
      hub: Cevico::PublicSite.hub_config,
      hub_whatsapp_url: Cevico::PublicSite.hub_whatsapp_url,
      tracking: Cevico::PublicSite.tracking_config
    }
  end

  def domain_check_result(host)
    result = { host: host }
    begin
      require 'resolv'
      result[:dns_ip] = Resolv.getaddress(host)
      result[:dns_ok] = true
    rescue StandardError
      result[:dns_ok] = false
    end
    result.merge!(domain_http_check(host)) if result[:dns_ok]
    result
  end

  def domain_http_check(host)
    res = HTTParty.get("https://#{host}/health", timeout: 6)
    { http_ok: res.code == 200, http_code: res.code }
  rescue StandardError => e
    { http_ok: false, http_error: e.class.name.demodulize }
  end

  def usage_breakdown(scope, column, period: true)
    last30 = period ? scope.where(created_at: 30.days.ago..Time.current) : scope
    last30.group(column)
          .pluck(column, Arel.sql('COUNT(*)'), Arel.sql('SUM(input_tokens)'), Arel.sql('SUM(output_tokens)'), Arel.sql('SUM(cost_usd)'),
                 Arel.sql('SUM(cache_read_tokens)'))
          .map do |key, calls, input, output, cost, cached|
            { key: key, calls: calls, input_tokens: input.to_i, output_tokens: output.to_i, cost_usd: cost.to_f.round(4),
              cache_pct: input.to_i.positive? ? ((cached.to_i * 100.0) / input.to_i).round : 0 } # item 232
          end
          .sort_by { |r| -r[:cost_usd] }
  end

  def usage_totals(scope)
    calls, input, output, cost, cached = scope.pick(Arel.sql('COUNT(*)'), Arel.sql('SUM(input_tokens)'), Arel.sql('SUM(output_tokens)'),
                                                    Arel.sql('SUM(cost_usd)'), Arel.sql('SUM(cache_read_tokens)'))
    { calls: calls.to_i, input_tokens: input.to_i, output_tokens: output.to_i, cost_usd: cost.to_f.round(4),
      cache_pct: input.to_i.positive? ? ((cached.to_i * 100.0) / input.to_i).round : 0 } # item 232
  end

  def crm_settings
    @crm_settings ||= CrmSetting.find_or_create_by!(account: Current.account)
  end

  # { 'crm' => 'edit', … } só com nós do catálogo e níveis válidos (rodada 334)
  def sanitize_access_tree(raw)
    raw = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
    raw.each_with_object({}) do |(key, level), out|
      key = Cevico::AccessCatalog.canonical(key) # 🧹 item 458: nó que mudou de lugar
      level = level.to_s
      next unless Cevico::AccessCatalog.exist?(key) && Cevico::AccessCatalog::LEVELS.include?(level)
      next if Cevico::AccessCatalog.admin_only?(key)

      out[key] = Cevico::AccessCatalog.clamp(key, level)
    end
  end

  def settings_params
    # rodada 334: agent_permissions NÃO entra mais por aqui (árvore/papéis têm endpoints próprios)
    params.permit(:n8n_base_url, :n8n_api_key, column_presets: [:name, { stage_ids: [] }])
  end

  def oftalmofacil_json(s)
    of = (s.agenda_config || {})['oftalmofacil'] || {}
    {
      base_url: of['base_url'],
      key_set: of['api_key'].present?,
      # item 157: conexão de banco só-leitura (senha nunca volta)
      db_host: of['db_host'], db_port: of['db_port'] || 3306, db_name: of['db_name'], db_user: of['db_user'],
      db_password_set: of['db_password'].present?,
      provider_name: of['provider_name'].presence || 'CATARATA_SP',
      enabled: of['enabled'] == true,
      doctors: of['doctors'] || {},
      configured: Crm::OftalmofacilSyncService.configured?(of),
      last_sync_at: of['last_sync_at'], last_run_at: of['last_run_at'], last_result: of['last_result'],
      # Rodada 4 (achado #382): a última falha e o alerta da faixa vermelha (erro cru só para admin)
      last_error: of['last_error'], last_error_at: of['last_error_at'], sync_alert: Crm::OftalmofacilSyncJob.alert_for(of, account_id: s.account_id),
      mirror_count: Crm::OftalmofacilSurgery.where(account_id: s.account_id).count,
      # 🏥 item 228: parceiros + Agenda
      partners_enabled: of['partners_enabled'] == true,
      partner_pipeline_id: of['partner_pipeline_id'],
      own_pipeline_id: of['own_pipeline_id'],
      partner_inbox_ids: Array(of['partner_inbox_ids']), # 🚧 item 231
      agenda_enabled: of['agenda_enabled'] == true,
      agenda_from: of['agenda_from'],
      clinics: of['clinics'] || {},
      partners_seen: Crm::OftalmofacilSurgery.where(account_id: s.account_id).group(:provider_name).count
                                             .map { |name, total| { name: name, total: total } }.sort_by { |x| -x[:total] },
      clinics_seen: Crm::OftalmofacilSurgery.where(account_id: s.account_id).where.not(clinic_name: [nil, ''])
                                            .group(:clinic_name).count.map { |name, total| { name: name, total: total } }.sort_by { |x| -x[:total] },
      types_seen: Crm::OftalmofacilSurgery.where(account_id: s.account_id).group(:procedure_type).count
                                          .map { |name, total| { name: name.presence || '(sem tipo)', total: total } }.sort_by { |x| -x[:total] },
      agenda_count: s.account.tasks.where(source: 'oftalmofacil').count,
      updated_at: of['updated_at']
    }
  end

  # 📞 ligações nativas (item 167) com os padrões preenchidos
  def calls_json(record)
    Crm::Calls::Settings.new(Current.account, crm_settings: record).to_h
  end

  # 🤖📞 item 169: mantém ai_config['voice'] (fonte da assistente) em dia com o
  # que o card do Painel dos agentes salvou: interruptor e, desde a 195, a caixa
  # do WhatsApp p/ continuar por escrito. O "prompt" NÃO é mais espelhado — ele
  # é o bloco da etapa e vive só em agents.voice.prompt (o script inteiro é
  # montado por Crm::VoiceAgent::Script.build). Chave/número/voz: Integrações.
  def mirror_voice_agent!(cfg, agent)
    voice = cfg['voice'] || {}
    voice['enabled'] = agent['enabled'] == true if agent.key?('enabled')
    voice['handoff_inbox_id'] = Current.account.inboxes.find_by(id: agent['handoff_inbox_id'])&.id if agent.key?('handoff_inbox_id')
    voice.delete('prompt') # resquício do script inteiro custom (antes da 195)
    cfg['voice'] = voice
  end

  # 🎙️ (195) valida/normaliza a config do Agente de Ligação no próprio
  # `permitted`: live_days 0..6 sem repetição, números dentro dos limites
  # (Crm::VoiceAgent::UnresponsiveLeads::LIMITS), stage_ids só desta conta.
  # Ao vivo exige a trava do servidor, colunas vigiadas e ElevenLabs configurada.
  VOICE_LIVE_LOCKED = 'O modo Ao vivo está trancado no servidor (variável CEVICO_RESPONDERS_LIVE). ' \
                      'Por enquanto o Agente de Ligação só monta a lista em sombra.'.freeze
  VOICE_LIVE_NO_STAGES = 'Para ficar Ao vivo, escolha pelo menos uma coluna para o Agente de Ligação vigiar.'.freeze
  VOICE_LIVE_NOT_READY = 'Para ficar Ao vivo, configure e sincronize a ElevenLabs em Integrações → Agente de Ligação ' \
                         '(chave da API + agente).'.freeze

  def voice_live_error(cfg, permitted)
    agent = permitted['voice']
    return nil if agent.blank?

    normalize_voice_agent!(agent)
    return nil unless agent['mode'] == 'live'
    return VOICE_LIVE_LOCKED unless Crm::ResponderAgentJob::LIVE_ENABLED

    stages = agent.key?('stage_ids') ? agent['stage_ids'] : Array(cfg.dig('agents', 'voice', 'stage_ids'))
    return VOICE_LIVE_NO_STAGES if stages.compact_blank.empty?
    return VOICE_LIVE_NOT_READY unless Crm::VoiceAgent::Settings.new(Current.account, crm_settings: crm_settings).configured?

    nil
  end

  def normalize_voice_agent!(agent) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    agent['live_days'] = Array(agent['live_days']).map(&:to_i).select { |d| d.between?(0, 6) }.uniq if agent.key?('live_days')
    if agent.key?('stage_ids')
      ids = Array(agent['stage_ids']).map(&:to_i).select(&:positive?).uniq
      agent['stage_ids'] = Crm::Stage.joins(:pipeline).where(crm_pipelines: { account_id: Current.account.id }, id: ids).pluck(:id)
    end
    Crm::VoiceAgent::UnresponsiveLeads::LIMITS.each_key do |key|
      agent[key] = Crm::VoiceAgent::UnresponsiveLeads.setting(agent, key) if agent.key?(key)
    end
    agent['mode'] = %w[shadow live].include?(agent['mode']) ? agent['mode'] : 'shadow' if agent.key?('mode')
  end

  # 🎙️ (195) depois de PUBLICAR o card do Agente de Ligação (não o simples
  # interruptor), sobe o prompt novo para a ElevenLabs. Devolve { ok, error }
  # ou nil quando não havia o que sincronizar. Nunca derruba o publish.
  def voice_sync_after_publish(agents_param)
    keys = voice_publish_keys(agents_param)
    return nil if (keys - %w[enabled]).empty? || Crm::VoiceAgent::Settings.simulate_env? # só o interruptor: nada a subir
    return nil unless Crm::VoiceAgent::Settings.new(Current.account, crm_settings: crm_settings.reload).configured?

    result = Crm::VoiceAgent::SyncService.new(Current.account).perform
    { ok: result[:ok] == true, error: result[:error] }
  rescue StandardError => e
    { ok: false, error: e.message.to_s.truncate(200) }
  end

  # chaves enviadas em params[:agents][:voice] (vazio quando o card não veio)
  def voice_publish_keys(agents_param)
    return [] unless agents_param.respond_to?(:key?) && agents_param.key?(:voice)

    voice_param = agents_param[:voice]
    voice_param.respond_to?(:keys) ? voice_param.keys.map(&:to_s) : []
  end

  # 🤖📞 agente de ligação (item 169) — sem segredos, com defaults e URLs prontas
  def voice_json(record)
    Crm::VoiceAgent::Settings.new(Current.account, crm_settings: record).to_h
  end

  def settings_json(s)
    {
      n8n_base_url: s.n8n_base_url,
      n8n_api_key_configured: s.n8n_api_key.present?,
      n8n_workflows: s.n8n_workflows || [],
      n8n_workflows_fetched_at: s.n8n_workflows_fetched_at,
      column_presets: s.column_presets || [],
      agent_permissions: s.agent_permissions || {},
      # 🔐 rodada 334: o nível de QUEM está logado em cada nó da árvore + catálogo
      access: cevico_access.to_h,
      # 🏢 identidade da empresa (ramo, vocabulário, unidades, assistente)
      company: cevico_company.to_h,
      meta_ads: meta_ads_json(s),
      google_ads: google_ads_json(s),
      ai: ai_json(s),
      sheets: sheets_json(s),
      oftalmofacil: oftalmofacil_json(s),
      calls: calls_json(s),
      voice: voice_json(s),
      agenda_windows: (s.agenda_config || {})['windows'] || [],
      agenda_blocked: (s.agenda_config || {})['blocked'] || [],
      agenda_blocked_days: (s.agenda_config || {})['blocked_days'] || [],
      agenda_open_days: (s.agenda_config || {})['open_days'] || [], # item 375: aberturas pontuais
      agenda_closed_doctors: (s.agenda_config || {})['closed_doctors'] || [],
      agenda_ai_rules: (s.agenda_config || {})['ai_rules'].to_s, # item 307
      agenda_hourly_evaluations: Crm::AgendaSlots.cap_from(s.agenda_config), # item 367
      agenda_quarter_evaluations: Crm::AgendaSlots.quarter_cap_from(s.agenda_config), # Agendamento Eficiente 1.0
      agenda_evaluation_screen_mode: Crm::AgendaSlots.screen_mode_from(s.agenda_config),
      agenda_lane_steps: Crm::AgendaSlots.lane_steps_from(s.agenda_config), # 🗂️ agendas independentes (28/11)
      agenda_load_balance: Crm::AgendaSlots.balance_from(s.agenda_config), # item 422
      attendance_stages: (s.agenda_config || {})['attendance_stages'] || {},
      attendance_owners: (s.agenda_config || {})['attendance_owners'] || {},
      retorno_team_user_ids: Array((s.agenda_config || {})[Crm::TaskOwner::RETORNO_TEAM_KEY]), # 🔁 item 343
      team_roles: (s.agenda_config || {})['team_roles'] || {},
      surgery_locations: (s.agenda_config || {})['surgery_locations'] || [],
      surgery_windows: (s.agenda_config || {})['surgery_windows'] || [],
      exam_windows: (s.agenda_config || {})['exam_windows'] || [],
      appointment_prices: Crm::AppointmentPrice::DEFAULTS.merge((s.agenda_config || {})[Crm::AppointmentPrice::KEY] || {}), # 💰 item 324
      agenda_theme: (s.agenda_config || {})['theme'],
      # 🕐 janela de envio dos robôs de follow-up (item 147; padrão 08h–20h)
      followup_hours: (s.agenda_config || {})['followup_hours'] || { 'start' => 8, 'end' => 20 },
      # 🚦 ritmo de envio por número (item 345; padrão 5 a cada 5 min)
      followup_pace: Crm::FollowupBotJob.pace_config((s.agenda_config || {})['followup_pace']),
      # 🏷️ etiquetas que encerram o follow-up de todos os robôs (rodada 158)
      followup_stop_labels: (s.agenda_config || {})['followup_stop_labels'] || [],
      # 📅 lembretes do dia da consulta D-1/D-0 (item 156)
      appointment_reminders: (s.agenda_config || {})['appointment_reminders'] || {},
      appointment_reminders_state: (s.agenda_config || {})[Crm::AppointmentReminderSendJob::STATE_KEY] || {},
      appointment_confirmation: (s.agenda_config || {})[Crm::AppointmentReminderSendJob::MASTER_KEY] || {},
      # 📊 item 256: pesquisa de satisfação (com os tipos padrão quando ainda não salvou)
      nps_survey: Crm::NpsSurvey.config(s.account),
      nps_survey_state: (s.agenda_config || {})[Crm::NpsSurvey::STATE_KEY] || {},
      # tabela de preços vigente (com os padrões quando não há tabela salva)
      price_table: {
        items: Cevico::PriceList.items(Current.account),
        customized: (s.agenda_config || {}).dig('price_table', 'items').present?,
        updated_at: (s.agenda_config || {}).dig('price_table', 'updated_at')
      },
      panel_assignments: (s.agenda_config || {})['panel_assignments'] || {},
      panel_owners: panel_owners_json(s.agenda_config || {}),
      ai_user_id: (s.agenda_config || {})['ai_user_id'],
      panel_themes: (s.agenda_config || {})['panel_themes'] || {},
      custom_kpis: (s.agenda_config || {})['custom_kpis'] || [],
      kpi_layout: (s.agenda_config || {})['kpi_layout'] || {},
      block_layout: (s.agenda_config || {})['block_layout'] || {},
      panel_palettes: (s.agenda_config || {})['panel_palettes'] || {},
      person_colors: (s.agenda_config || {})['person_colors'] || {},
      list_clean_for_agents: (s.agenda_config || {})['list_clean_for_agents'] == true,
      list_clean_mode: list_clean_mode(s.agenda_config || {}),
      performance_metrics: (s.agenda_config || {})['performance_metrics'] || {},
      performance_metric_keys: Crm::AgentPerformance::METRIC_KEYS,
      panel_goals: (s.agenda_config || {})['panel_goals'] || {},
      custom_panels: (s.agenda_config || {})['custom_panels'] || [],
      # 🧑‍🤝‍🧑 painéis por pessoa (rodada 160)
      panel_variants: (s.agenda_config || {})['panel_variants'] || [],
      main_panel: (s.agenda_config || {})['main_panel'].presence,
      company_actions: (s.agenda_config || {})['company_actions'] || [],
      clinical_access: (s.agenda_config || {})['clinical_access'] || {},
      agenda_backfill_last_run: (s.agenda_config || {})['backfill_last_run'],
      scheduler_log: Array((s.agenda_config || {})['scheduler_log']).first(30),
      scheduler_stage_ids: Crm::Automation.joins(stage: :pipeline)
                                          .where(crm_pipelines: { account_id: Current.account.id })
                                          .where(action_type: 'schedule_appointment', name: SCHEDULER_MARKER)
                                          .pluck(:stage_id),
      agent_stage_ids: AGENT_STAGE_ACTIONS.to_h do |agent, action|
        [agent, Crm::Automation.joins(stage: :pipeline)
                               .where(crm_pipelines: { account_id: Current.account.id })
                               .where(action_type: action, name: agent_marker(agent))
                               .pluck(:stage_id)]
      end
    }
  end

  def sheets_json(s)
    cfg = s.sheets_config || {}
    {
      sheet_url: cfg['sheet_url'],
      configured: cfg['sheet_url'].present?,
      fetched_at: cfg['fetched_at'],
      cached_count: (cfg['cache_rows'] || []).size
    }
  end

  # colunas (stage_ids) não podem se repetir entre os atendentes do WhatsApp
  # (193) valida a janela ao vivo dos respondedores e normaliza live_days no
  # próprio `permitted` (inteiros 0..6, sem repetição). Devolve a mensagem de
  # erro ou nil. Ao vivo sem caixa marcada (nem agora, nem já gravada) = 422.
  def responder_live_error(existing, permitted) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    CrmListener::RESPONDER_KEYS.each do |key|
      agent = permitted[key]
      next if agent.blank?

      agent['live_days'] = Array(agent['live_days']).map(&:to_i).select { |d| d.between?(0, 6) }.uniq if agent.key?('live_days')
      next unless agent['mode'] == 'live'
      unless Crm::ResponderAgentJob::LIVE_ENABLED
        return 'O modo Ao vivo está trancado no servidor (variável CEVICO_RESPONDERS_LIVE). Por enquanto os atendentes só trabalham em sombra.'
      end

      inboxes = agent.key?('inbox_ids') ? Array(agent['inbox_ids']) : Array(existing.dig(key, 'inbox_ids'))
      return 'Para ficar Ao vivo, marque pelo menos uma caixa de WhatsApp para o atendente.' if inboxes.compact_blank.empty?
    end
    nil
  end

  # ── 🧪 item 400: teste A/B de motor ──────────────────────────────────────
  def experiment_agent_key
    key = params[:agent].to_s
    Crm::LlmEngines.openai_agent?(key) ? key : nil
  end

  # o "número" de um teste novo é a hora em que ele começa; nunca repete o de um
  # teste que já está no histórico (encerrar e recomeçar no mesmo segundo)
  def experiment_new_id(agent)
    taken = Crm::EngineExperiment.history(agent).pluck('id')
    at = Time.current.change(usec: 0)
    at += 1.second while taken.include?(at.iso8601)
    at.iso8601
  end

  # o motor da B que veio da tela: em branco ou igual ao da A = "o mesmo da A"
  # 🧭 item 405: com motor por coluna, o modelo do cartão TAMBÉM vale como motor
  # da B (ele pode ser diferente do que a A usa numa coluna)
  def experiment_model_b_param(key, agent, current)
    chosen = params.key?(:model_b) ? params[:model_b].to_s.strip : current['model_b'].to_s
    return chosen if Crm::StageEngine.config(agent).any?

    chosen == Crm::EngineExperiment.model_a(key, agent) ? '' : chosen
  end

  # 🧭 item 405: em quais colunas a B troca o motor (só colunas que o agente lê;
  # vazio = em todas)
  def experiment_stages_b(agent, current)
    return Crm::EngineExperiment.stages_b(current) unless params.key?(:stages_b)

    allowed = Array(agent['stage_ids']).map { |id| id.to_i.to_s }
    allowed << Crm::StageEngine::NO_CARD if agent['no_card'] == true
    Array(params[:stages_b]).map(&:to_s).uniq & allowed
  end

  # 🧑‍🏫 item 414: o consultor escolhido só para este teste do simulador
  # ({ model, mode, tool }); em branco = o que o cartão do agente tem
  def simulate_consultant
    raw = params[:consultant]
    return nil unless raw.respond_to?(:to_unsafe_h)

    chosen = raw.to_unsafe_h.slice('model', 'mode', 'tool')
    model = chosen['model'].to_s.strip
    return nil if model.blank? || llm_choice_error(crm_settings.ai_config || {}, model)

    { 'model' => model, 'mode' => Crm::ConsultantConfig::MODES.include?(chosen['mode'].to_s) ? chosen['mode'].to_s : 'ativo',
      'tool' => ActiveModel::Type::Boolean.new.cast(chosen['tool']) == true }
  end

  # ligado exige modelo reconhecido e a chave do fornecedor dele salva
  def consultant_error(cfg, clean)
    return nil unless clean['enabled']
    return 'Escolha o modelo do consultor superior.' if clean['model'].blank?

    choice_error = llm_choice_error(cfg, clean['model'])
    return choice_error if choice_error
    return 'Salve antes a chave da Claude em CRM → Integrações.' unless Crm::LlmCatalog.usable?(cfg, clean['model'])
    return 'Ligue pelo menos um gatilho (ou a ferramenta de orientação) para o consultor ter o que fazer.' if consultant_idle?(clean)

    nil
  end

  def consultant_idle?(clean)
    clean['triggers'].values.none? && !(clean['tool'] && clean['mode'] == 'ativo')
  end

  def consultant_json(key)
    cfg = crm_settings.reload.ai_config || {}
    agent = cfg.dig('agents', key) || {}
    {
      agent: key, config: Crm::ConsultantConfig.normalize(agent), ready: Crm::ConsultantConfig.active(agent, cfg).present?,
      default_model: experiment_model_a(key, agent), staged: Crm::StageEngine.config(agent).any?,
      triggers: Crm::ConsultantConfig::TRIGGERS, stages: Crm::ResponderAgentService::ETAPAS,
      efforts: Crm::AiAgentConfig::EFFORTS, effect_labels: Crm::ConsultantConfig::EFFECT_LABELS,
      trigger_labels: Crm::ConsultantConfig::TRIGGER_LABELS,
      limits: { cap_max: Crm::ConsultantConfig::MAX_CAP, timeout_min: Crm::ConsultantConfig::TIMEOUT_RANGE.first,
                timeout_max: Crm::ConsultantConfig::TIMEOUT_RANGE.last },
      stats: Crm::ConsultantConfig.summary(cfg, key), recent: consultant_recent(key), usd_brl: experiment_usd_rate
    }
  end

  # as últimas consultas ao superior (notas internas das conversas, 14 dias)
  def consultant_recent(key)
    note_key = Crm::ConsultantConfig::NOTE_KEY
    Current.account.messages.where(message_type: :activity, private: true, created_at: 14.days.ago..)
           .where('additional_attributes ? :key', key: note_key)
           .includes(conversation: :contact).reorder(created_at: :desc).limit(40)
           .filter_map { |note| consultant_item(note, key) }.first(20)
  end

  def consultant_item(note, key)
    record = note.additional_attributes[Crm::ConsultantConfig::NOTE_KEY]
    shadow_agent = note.additional_attributes.dig('cevico_ia_shadow', 'agent')
    return nil unless record.is_a?(Hash) && (shadow_agent.nil? || shadow_agent == key)

    conversation = note.conversation
    { id: note.id, at: note.created_at.iso8601, conversation_id: conversation&.display_id,
      contact: conversation&.contact&.name.to_s.truncate(40), headline: Crm::ConsultantConfig.headline(record),
      record: record.slice('gatilho', 'modo', 'modelo', 'principal', 'status', 'efeito', 'mudou', 'aplicado', 'custo_usd', 'ms',
                           'antes', 'depois', 'erro', 'duvida', 'orientacao', 'teste', 'tarefa_aberta') }
  end

  # 🧭 23/11 (motor por coluna): colunas do agente na ordem do funil (+ "sem
  # card" quando ele atende contato novo), a escolha de cada uma, o modelo do
  # cartão (o que vale onde não há escolha) e o gasto por modelo em 7 dias
  def stage_models_json(key)
    agent = (crm_settings.reload.ai_config || {}).dig('agents', key) || {}
    stages = stage_models_stages(agent)
    {
      agent: key, default_model: experiment_model_a(key, agent), stages: stages,
      stage_models: Crm::StageEngine.config(agent).slice(*stages.pluck(:slot)),
      usage_7d: stage_models_usage(key), usd_brl: experiment_usd_rate
    }.merge(inbox_engines_json(agent))
  end

  # 📥 item 416: caixas que o agente lê + o motor/esforço/Roteiro próprio de cada uma
  def inbox_engines_json(agent)
    { inboxes: stage_models_inboxes(agent), default_effort: agent['effort'].presence,
      inbox_engines: Crm::InboxEngine.config(agent).slice(*Array(agent['inbox_ids']).map(&:to_s)) }
  end

  # 📥 item 416: o motor por caixa vem no mesmo endereço do motor por coluna,
  # com `part: 'inbox'`; cada salvar grava SÓ a sua parte (lista vazia = tirou
  # tudo daquela parte, nunca apaga a outra)
  def engine_changes(agent)
    if params[:part].to_s == 'inbox'
      { Crm::InboxEngine::CONFIG_KEY => Crm::InboxEngine.sanitize(params[:inbox_engines] || {}, agent) }
    else
      { Crm::StageEngine::CONFIG_KEY => Crm::StageEngine.sanitize(params[:stage_models] || {}, agent) }
    end
  end

  def engine_chosen_models(changes)
    Array(changes[Crm::StageEngine::CONFIG_KEY]&.values) +
      Array(changes[Crm::InboxEngine::CONFIG_KEY]&.values).filter_map { |entry| entry['model'] }
  end

  def stage_models_stages(agent)
    stages = Crm::Stage.joins(:pipeline)
                       .where(crm_pipelines: { account_id: Current.account.id }, id: Array(agent['stage_ids']).map(&:to_i))
                       .order('crm_pipelines.id', :position)
                       .map { |stage| { slot: stage.id.to_s, name: stage.name } }
    stages.unshift({ slot: Crm::StageEngine::NO_CARD, name: 'Sem card ainda (contato novo)' }) if agent['no_card'] == true
    stages
  end

  def stage_models_inboxes(agent)
    ids = Array(agent['inbox_ids']).map(&:to_i)
    Current.account.inboxes.where(id: ids).order(:id).map { |inbox| { id: inbox.id.to_s, name: inbox.name } }
  end

  def stage_models_usage(key)
    Crm::AiUsage.where(account_id: Current.account.id, agent_key: key, created_at: 7.days.ago..)
                .group(:model).pluck(:model, Arel.sql('COUNT(*)'), Arel.sql('SUM(cost_usd)'))
                .map { |model, calls, cost| { model: model, calls: calls, cost_usd: cost.to_f.round(4) } }
                .sort_by { |row| -row[:cost_usd] }
  end

  # o modelo que a variante A usa de verdade (o do cartão; em branco = recomendado)
  def experiment_model_a(key, agent)
    agent['model'].presence || Crm::AiAgentConfig::RECOMMENDED.dig(key, 'model') || Crm::AiAgentConfig::DEFAULT_MODEL
  end

  # só as caixas em que o agente LÊ, e só os modos diferentes do padrão ('a')
  def experiment_inboxes(agent)
    raw = params[:inboxes].respond_to?(:to_unsafe_h) ? params[:inboxes].to_unsafe_h : {}
    allowed = Array(agent['inbox_ids']).map(&:to_s)
    raw.to_h { |id, mode| [id.to_s, mode.to_s] }.select { |id, mode| allowed.include?(id) && %w[b split].include?(mode) }
  end

  def experiment_error(enabled, model_b, script_b, inboxes) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    same = model_b.blank? && script_b != 'v2'
    return nil if !enabled && same
    return 'A variante B está igual à A: escolha o Roteiro 2 (outro prompt) ou outro motor para ela.' if same

    if model_b.present?
      return 'Modelo da variante B não reconhecido.' unless Crm::LlmCatalog.valid_id?(model_b)

      choice_error = llm_choice_error(crm_settings.ai_config || {}, model_b)
      return choice_error if choice_error
    end
    return 'Escolha pelo menos uma caixa para a variante B ou para o sorteio.' if enabled && inboxes.empty?

    nil
  end

  def experiment_kind(config, model_a, agent)
    return nil unless Crm::EngineExperiment.variant_b?(config)

    Crm::EngineExperiment.kind(config, model_a, staged: Crm::StageEngine.config(agent).any?)
  end

  # o teste que está saindo de cena (trocou a B ou zerou o placar) vai para o
  # histórico com a foto do placar — só se chegou a atender alguém e ainda não
  # foi guardado pelo "Encerrar teste" do Laboratório
  def experiment_archive(key, agent, current)
    return nil if current['started_at'].blank? || current['ended_at'].present?
    return nil unless Crm::EngineExperiment.any_rows?(Current.account, key, current['started_at'])

    report = Crm::EngineExperiment.report(Current.account, key, current['started_at'])
    Crm::EngineExperiment.history_entry(current, key, agent, by: Current.user&.name)
                         .merge('snapshot' => Crm::EngineExperiment.snapshot(report))
  end

  def experiment_json(key)
    agent = (crm_settings.reload.ai_config || {}).dig('agents', key) || {}
    config = agent[Crm::EngineExperiment::CONFIG_KEY] || {}
    model_a = Crm::EngineExperiment.model_a(key, agent)
    {
      agent: key, model_a: model_a,
      # 🧭 item 405: o mapa de motor por coluna da A e onde a B troca o motor
      stages: Crm::StageEngine.rows(Current.account, agent),
      config: { enabled: config['enabled'] == true, model_b: config['model_b'], script_b: Crm::EngineExperiment.script_b(config),
                stages_b: Crm::EngineExperiment.stages_b(config),
                name: config['name'], inboxes: config['inboxes'] || {}, started_at: config['started_at'], ended_at: config['ended_at'],
                kind: experiment_kind(config, model_a, agent) },
      report: Crm::EngineExperiment.report(Current.account, key),
      history_count: Crm::EngineExperiment.history(agent).size,
      usd_brl: experiment_usd_rate
    }
  end

  # cotação do dólar para mostrar o custo em reais; sem cotação, a tela mostra só US$
  def experiment_usd_rate
    known = Crm::UsdRateService.last_known
    known.is_a?(Hash) ? (known[:rate] || known['rate']).to_f.nonzero? : nil
  rescue StandardError
    nil
  end

  # 🧠 22/11: todo agente pode usar qualquer modelo dos 3 fornecedores; quem
  # escolhe um modelo de fora do Claude precisa ter a chave daquele fornecedor
  # salva — senão o agente cairia no Claude sem a pessoa perceber
  def llm_model_error(cfg, permitted)
    permitted.each_value do |agent|
      next unless agent.is_a?(Hash)

      [agent['model'], agent.dig('draft', 'model')].compact_blank.each do |chosen|
        error = llm_choice_error(cfg, chosen)
        return error if error
      end
    end
    nil
  end

  def llm_choice_error(cfg, chosen)
    return "Modelo \"#{chosen}\" não reconhecido. Use o id oficial (ex.: claude-…, gpt-…, gemini-…)." unless Crm::LlmCatalog.valid_id?(chosen)

    provider = Crm::LlmCatalog.provider(chosen)
    return nil if provider == 'anthropic'

    key_name = Crm::LlmCatalog.key_name(provider)
    return nil if cfg[key_name].present? || params[key_name].present?

    "Para usar #{Crm::LlmCatalog.label(chosen)}, salve antes a chave do #{Crm::LlmCatalog::PROVIDERS.dig(provider, :label)} em CRM → Integrações."
  end

  def responder_stage_conflict(existing, permitted)
    keys = CrmListener::RESPONDER_KEYS
    merged = keys.index_with { |k| (existing[k] || {}).merge(permitted[k] || {}) }
    seen = {}
    keys.each do |k|
      # rascunho não conta: só o que está (ou vai ficar) publicado
      Array(merged[k]['stage_ids']).map(&:to_i).each do |sid|
        return Crm::Stage.find_by(id: sid)&.name || sid if seen[sid] && seen[sid] != k

        seen[sid] = k
      end
    end
    nil
  end

  # uma nota de sombra + a mensagem do paciente que a disparou + o que foi
  # respondido DE VERDADE em seguida (N8N ou equipe), para comparar
  def shadow_item(note) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    shadow = (note.additional_attributes || {})['cevico_ia_shadow'] || {}
    conversation = note.conversation
    trigger = conversation.messages.find_by(id: shadow['trigger_message_id'])
    real = conversation.messages
                       .where(message_type: :outgoing, private: false)
                       .where('id > ?', shadow['trigger_message_id'].to_i)
                       .where('created_at < ?', note.created_at + 30.minutes)
                       .reorder(:id).limit(3)
    {
      id: note.id,
      at: note.created_at.iso8601,
      conversation_id: conversation.display_id,
      contact: conversation.contact&.name.presence || conversation.contact&.phone_number || 'Paciente',
      patient_said: trigger&.content.to_s.truncate(400),
      shadow: shadow.slice('etapa', 'mensagens', 'agendar', 'agendamento', 'slot_valid', 'chamar_humano', 'cancelar', 'pausar', 'leitura',
                           'rating', 'rating_note', 'acoes'), # acoes = ferramentas (rodada 192)
      real_replies: real.map { |m| { content: m.content.to_s.truncate(400), by: reply_author(m), at: m.created_at.iso8601 } }
    }
  end

  def reply_author(message)
    attrs = message.additional_attributes || {}
    return 'agente interno' if attrs['cevico_ia_agent'].present?
    return 'robô de follow-up' if attrs['cevico_followup_bot_id'].present?
    return 'jornada' if attrs['cevico_journey'].present?

    message.sender.is_a?(User) ? (message.sender.name.presence || 'equipe') : 'N8N / API'
  end

  def shadow_summary(items) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    total = items.size
    booked = items.count { |i| i[:shadow]['agendar'] }
    {
      total: total,
      would_book: booked,
      slot_valid: items.count { |i| i[:shadow]['agendar'] && i[:shadow]['slot_valid'] },
      human: items.count { |i| i[:shadow]['chamar_humano'] },
      rated_good: items.count { |i| i[:shadow]['rating'] == 'good' },
      rated_bad: items.count { |i| i[:shadow]['rating'] == 'bad' },
      by_stage: items.group_by { |i| i[:shadow]['etapa'].presence || '?' }.transform_values(&:size)
    }
  end

  def ai_json(s)
    cfg = s.ai_config || {}
    agents = cfg['agents'] || {}
    default_prompts = {
      'conversation' => Crm::ConversationInsightService::SYSTEM_PROMPT,
      'form' => Crm::FormInsightService::SYSTEM_PROMPT,
      'scheduler' => Crm::AppointmentExtractionService::SYSTEM_PROMPT,
      'opportunity' => Crm::OpportunityRadarService::SYSTEM_PROMPT,
      'journey_radar' => Crm::JourneyRadarService::SYSTEM_PROMPT,
      'closing' => Crm::SurgeryClosingService::SYSTEM_PROMPT,
      'nps' => Crm::NpsService::SYSTEM_PROMPT,
      'sales' => Crm::SalesCoachService::SYSTEM_PROMPT,
      'instagram' => Crm::InstagramAgentService::SYSTEM_PROMPT,
      'copywriter' => Crm::CopywriterService::SYSTEM_PROMPT,
      'pagebuilder' => Crm::PageBuilderService::SYSTEM_PROMPT,
      'mentor' => Crm::WeeklyMentorService::SYSTEM_PROMPT,
      'comments' => Crm::CommentsAgentService::SYSTEM_PROMPT,
      'harvest' => Crm::HarvestService::SYSTEM_PROMPT,
      'manager' => Crm::AutoManagerService::SYSTEM_PROMPT,
      'auditor' => Crm::ConversationAuditorService::SYSTEM_PROMPT,
      'creative' => Crm::CreativeService::SYSTEM_PROMPT,
      # 🎙️ rodada 195: o prompt do Agente de Ligação também é o BLOCO DA ETAPA (Roteiro + regras de voz vão à parte)
      'voice' => Crm::CevicoScript.default_stage_prompt('voice', 'v1', account: s.account),
      # 🗣️ rodada 188: o prompt do Atendente é o BLOCO DA ETAPA; o Roteiro vai à parte (script)
      'atendente_agendamento' => Crm::CevicoScript.default_stage_prompt('atendente_agendamento', 'v1', account: s.account),
      'atendente_pos' => Crm::CevicoScript.default_stage_prompt('atendente_pos', 'v1', account: s.account),
      'atendente_pos_op' => Crm::CevicoScript.default_stage_prompt('atendente_pos_op', 'v1', account: s.account)
    }
    {
      api_key_set: cfg['api_key'].present?,
      gemini_key_set: cfg['gemini_api_key'].present?,
      # 🧠 item 399: ChatGPT como motor dos atendentes (chave nunca volta; só o "tem/não tem")
      openai_key_set: cfg[Crm::LlmEngines::OPENAI_KEY].present?,
      # 24/11: os 4 últimos caracteres, como a própria OpenAI mostra na lista de chaves (para conferir qual chave está gravada)
      openai_key_hint: cfg[Crm::LlmEngines::OPENAI_KEY].to_s.last(4).presence,
      openai_models: Crm::LlmEngines.openai_catalog,
      openai_agents: Crm::LlmEngines::OPENAI_AGENT_KEYS,
      # 🧠 22/11: os 3 fornecedores para o seletor de modelo de TODO agente
      # (só o que já está guardado; a lista ao vivo vem por llm_models)
      llm_catalog: Crm::LlmCatalog.catalog(s.account, ai_config: cfg),
      model: cfg['model'].presence || Crm::AiAgentConfig::DEFAULT_MODEL,
      effort: cfg['effort'].presence || 'high',
      configured: cfg['api_key'].present?,
      opportunity_last_run_at: cfg.dig('opportunity_state', 'last_run_at'),
      opportunity_alerts_count: visible_alerts_count(cfg),
      opportunity_last_run: cfg.dig('opportunity_state', 'last_run'),
      # 📡 item 427: última rodada do Radar da Jornada (memória separada)
      journey_radar_last_run: cfg.dig('opportunity_state', 'journey_last_run'),
      sales_insights: cfg.dig('agents', 'sales', 'insights'),
      instagram_events: Array(cfg.dig('instagram_state', 'events')).first(30),
      # 🗣️ rodada 188: Roteiro CEVICO (fonte única) + registro/sombra do Atendente de Agendamento
      script: Crm::CevicoScript.sections(s.account),
      script_updated_at: cfg.dig('script', 'updated_at'),
      # 🧪 (22/09) Roteiro v2 paralelo (seções do Roteiro + passos dos 2 atendentes), só para o teste
      script_v2: Crm::CevicoScript.sections(s.account, 'v2'),
      script_v2_updated_at: cfg.dig('script_v2', 'updated_at'),
      responder_events: CrmListener::RESPONDER_KEYS.index_with { |k| Array(cfg.dig("#{k}_state", 'events')).first(30) },
      responder_shadow_today: CrmListener::RESPONDER_KEYS.index_with do |k|
        (cfg.dig("#{k}_state", 'shadow_days', Time.current.in_time_zone('America/Sao_Paulo').to_date.to_s) || {}).slice('count', 'conversation_ids')
      end,
      live_enabled: Crm::ResponderAgentJob::LIVE_ENABLED,
      # 🔁 23/11 (atendimento sem buraco): prazos de religar a IA, resgate e motor reserva (valor em uso)
      responder_settings: responder_settings_json(cfg),
      # 🎙️ rodada 195: Agente de Ligação — registro, lista "ligaria hoje" (sombra) ou
      # "ligações hoje" (ao vivo), ElevenLabs pronta e se está ao vivo AGORA
      voice_events: Array(cfg.dig('voice_state', 'events')).first(30),
      voice_shadow: voice_shadow_json(cfg),
      voice_ready: voice_settings_of(s).configured?,
      voice_live_now: Crm::VoiceAgent::UnresponsiveLeadsJob.live_now?(s.account, agents['voice'] || {}, settings: voice_settings_of(s)),
      comments_events: Array(cfg.dig('comments_state', 'events')).first(30),
      comments_last_run_at: cfg.dig('comments_state', 'last_run_at'),
      # 🌾 resumo da colheita do mês (a lista completa vem por harvest_status)
      harvest_last: (cfg['harvest_state'] || {}).slice('month_key', 'status', 'generated_at', 'approved_at', 'stats', 'last_error'),
      # 📊 último diagnóstico do Gestor Autônomo
      manager_state: (cfg['manager_state'] || {}).slice('last_run_at', 'brief', 'findings', 'tasks_opened'),
      # 🎓 resumo do Auditor (ranking 7 dias sai por auditor_summary)
      auditor_last: { last_run_at: cfg.dig('auditor_state', 'last_run_at'),
                      days_done: (cfg.dig('auditor_state', 'days_done') || {}).keys.max },
      # 🎨 semana atual do Criativo Perpétuo (lista completa por creative_state)
      creative_last: { week_key: cfg.dig('creative_state', 'week_key'),
                       generated_at: cfg.dig('creative_state', 'generated_at'),
                       winners: Array(cfg.dig('creative_state', 'winners')).size,
                       pending: Array(cfg.dig('creative_state', 'winners'))
                         .sum { |w| Array(w['variations']).count { |v| v['status'] == 'pending' } } },
      agents: default_prompts.to_h do |key, default_prompt|
        recommended = Crm::AiAgentConfig::RECOMMENDED[key] || {}
        [key, {
          # opt-in: sem enabled true gravado, o agente está DESLIGADO
          enabled: agents.dig(key, 'enabled') == true,
          prompt: agents.dig(key, 'prompt').presence,
          references: agents.dig(key, 'references').presence,
          model: agents.dig(key, 'model').presence,
          effort: agents.dig(key, 'effort').presence,
          recommended_model: recommended['model'],
          recommended_effort: recommended['effort'],
          stage_ids: Array(agents.dig(key, 'stage_ids')).map(&:to_i),
          inbox_ids: Array(agents.dig(key, 'inbox_ids')).map(&:to_i),
          wait_minutes: agents.dig(key, 'wait_minutes').presence&.to_i,
          response_goal_minutes: agents.dig(key, 'response_goal_minutes').presence&.to_i,
          lookback_hours: agents.dig(key, 'lookback_hours').presence&.to_i,
          # Respondedor de Comentários (token nunca volta pro navegador)
          page_token_set: agents.dig(key, 'page_access_token').present?,
          fb_page_id: agents.dig(key, 'fb_page_id').presence,
          ig_user_id: agents.dig(key, 'ig_user_id').presence,
          # 🌾 Colheitadeira (item 128)
          monthly_size: agents.dig(key, 'monthly_size').presence&.to_i,
          cold_days: agents.dig(key, 'cold_days').presence&.to_i,
          daily_cap: agents.dig(key, 'daily_cap').presence&.to_i,
          # 🎙️ Agente de Ligação (195): horas sem resposta, dias olhados, tentativas por lead,
          # caixa do WhatsApp p/ continuar por escrito (a de Integrações vale quando o card não tem)
          silence_hours: agents.dig(key, 'silence_hours').presence&.to_i,
          lookback_days: agents.dig(key, 'lookback_days').presence&.to_i,
          max_attempts: agents.dig(key, 'max_attempts').presence&.to_i,
          handoff_inbox_id: voice_handoff_inbox_id(cfg, agents, key),
          day_of_month: agents.dig(key, 'day_of_month').presence&.to_i,
          inbox_id: agents.dig(key, 'inbox_id').presence&.to_i,
          require_approval: agents.dig(key, 'require_approval') != false,
          message_preview: agents.dig(key, 'message_preview').presence,
          mode: agents.dig(key, 'mode').presence,
          template_params: agents.dig(key, 'template_params').presence,
          # 📊 Gestor Autônomo (item 128)
          drop_pct: agents.dig(key, 'drop_pct').presence&.to_i,
          # 🗣️ Atendente de Agendamento (rodada 188)
          no_card: (agents.dig(key, 'no_card').nil? ? nil : agents.dig(key, 'no_card') == true),
          after_booking_stage_id: agents.dig(key, 'after_booking_stage_id').presence&.to_i,
          shadow_daily_cap: agents.dig(key, 'shadow_daily_cap').presence&.to_i,
          hours_start: agents.dig(key, 'hours_start').presence,
          hours_end: agents.dig(key, 'hours_end').presence,
          # (193) janela ao vivo por dia da semana (0=dom … 6=sáb; vazio = todos os dias)
          live_days: Array(agents.dig(key, 'live_days')).map(&:to_i),
          # 🔁 (343) quem recebe as tarefas dos atendentes (id ou 'retorno_team') e a
          # janela de cirurgia recente do pós-op — antes não voltavam para a tela
          task_assignee_id: agents.dig(key, 'task_assignee_id').presence,
          recent_surgery_days: agents.dig(key, 'recent_surgery_days'),
          watchers: Array(agents.dig(key, 'watchers')).map do |w|
            {
              stage_id: w['stage_id'].to_i,
              user_id: w['user_id'].presence&.to_i,
              lookback_hours: w['lookback_hours'].presence&.to_i || 24,
              # 📡 item 427: "passa para" do Radar da Jornada
              backup_user_id: w['backup_user_id'].presence&.to_i,
              backup_after_minutes: w['backup_after_minutes'].presence&.to_i
            }.compact
          end,
          draft: agent_draft_json(agents.dig(key, 'draft')),
          # Rodada 2 (achado #338): rascunho antigo com token gravado só avisa que existe
          draft_token_set: agents.dig(key, 'draft').is_a?(Hash) && agents.dig(key, 'draft', 'page_access_token').present?,
          default_prompt: default_prompt
        }]
      end
    }
  end

  # ── 🔁 23/11 (atendimento sem buraco): chaves de CONTA dos atendentes do WhatsApp ──
  # Vão soltas no corpo do update_ai (fora de `agents`), valem para os três atendentes:
  #   responder_resume_after_human_minutes    IA religa N min depois da última mensagem da equipe (padrão 2; 0 = nunca)
  #   responder_resume_after_handoff_minutes  IA chamou a equipe, paciente escreveu e ninguém respondeu em N min (padrão 10; 0 = nunca)
  #   responder_rescue_max_hours              até quando o resgate insiste (padrão 23; 1 a 23)
  #   responder_rescue_per_round              conversas resgatadas por rodada de 5 min (padrão 15; 1 a 40)
  #   responder_engine_reserve                Claude falhou → ChatGPT/Gemini respondem no lugar (padrão ligado)
  #   responder_reserve_openai_model / responder_reserve_gemini_model   modelo da reserva (em branco = padrão)
  # Número em branco = volta ao padrão; fora dos limites = encaixa no limite; texto que não é número é ignorado.
  def apply_responder_settings!(fresh)
    Crm::ResponderPause::SETTINGS.each do |key, (_default, min, max)|
      next unless params.key?(key)

      raw = params[key].to_s.strip
      value = Integer(raw, 10, exception: false)
      if raw.empty? then fresh.delete(key)
      elsif value then fresh[key] = value.clamp(min, max)
      end
    end
    apply_responder_reserve!(fresh)
  end

  def apply_responder_reserve!(fresh)
    if params.key?(:responder_engine_reserve)
      fresh['responder_engine_reserve'] = ActiveModel::Type::Boolean.new.cast(params[:responder_engine_reserve]) != false
    end
    Crm::ResponderAgentService::RESERVE_MODEL_KEYS.each do |provider, key|
      next unless params.key?(key)

      chosen = params[key].to_s.strip
      if chosen.empty? then fresh.delete(key)
      elsif Crm::LlmCatalog.valid_id?(chosen) && Crm::LlmCatalog.provider(chosen) == provider then fresh[key] = chosen
      end
    end
  end

  def responder_settings_json(cfg)
    json = Crm::ResponderPause::SETTINGS.keys.index_with { |key| Crm::ResponderPause.setting(cfg, key) }
    json['responder_engine_reserve'] = cfg['responder_engine_reserve'] != false
    Crm::ResponderAgentService::RESERVE_MODEL_KEYS.each do |provider, key|
      json[key] = cfg[key].presence || Crm::ResponderAgentService::RESERVE_MODELS[provider]
    end
    json
  end

  # rascunho de um agente sem as chaves sensíveis (nil quando não sobra nada)
  def agent_draft_json(draft)
    return nil unless draft.is_a?(Hash)

    draft.except(*DRAFT_SECRET_KEYS).presence
  end

  # ── 🔐 Rodada 2 (achados #295/#337): o que a EQUIPE recebe em GET settings ──
  # Parte do JSON completo e tira o que é do admin: concessões dos colegas,
  # tabela de preços (salvo quem pode VER "Tabela de preços" ou editar o
  # orçamento do paciente), Roteiro/prompts,
  # registros com nome de paciente (lembretes, NPS, Secretário, eventos dos
  # atendentes de IA), insights comerciais, papéis da equipe, dados de conexão
  # (hub, Meta, Google, planilha, N8N) e a lista de médicos do cadeado clínico
  # (fica só o próprio usuário). Mantém o que CrmBoard, Conversas, Meu Painel,
  # Agenda, Chamadas e Espaço do Paciente usam.
  def team_settings_json(full) # rubocop:disable Metrics/AbcSize
    json = full.except(*TEAM_HIDDEN_KEYS)
    # a tabela de preços fica para quem pode VER "Tabela de preços" OU altera o
    # orçamento no Espaço do Paciente (nó "pacientes" EDITAR): sem ela a tela
    # cairia nos preços fixos do código e um valor errado iria ao paciente sem
    # ninguém perceber (decisão R2-G4, registrada no BACKLOG)
    json[:price_table] = full[:price_table] if cevico_can?('configuracoes.precos', :view) || cevico_can?('pacientes', :edit)
    # quem cuida de lembretes/confirmação/NPS (nó "modelos") continua vendo o
    # estado das rodadas no card — mesmo nó que appointment_reminders#run
    if cevico_can?('configuracoes.modelos', :view)
      json[:appointment_reminders_state] = full[:appointment_reminders_state]
      json[:nps_survey_state] = full[:nps_survey_state]
    end
    ai = full[:ai].to_h
    json[:ai] = ai.slice(*TEAM_AI_KEYS).merge(
      agents: ai[:agents].to_h.transform_values { |agent| agent.slice(*TEAM_AGENT_KEYS) }
    )
    json[:oftalmofacil] = full[:oftalmofacil].to_h.except(*TEAM_OFTALMOFACIL_HIDDEN)
    json[:voice] = full[:voice].to_h.slice(*TEAM_VOICE_KEYS)
    json[:meta_ads] = full[:meta_ads].to_h.slice(:configured, :insights_configured)
    json[:google_ads] = full[:google_ads].to_h.slice(:configured, :insights_configured, :cost_configured)
    json[:sheets] = full[:sheets].to_h.slice(:configured)
    json[:clinical_access] = own_clinical_access(full[:clinical_access].to_h)
    json
  end

  # do cadeado clínico, a equipe só precisa saber de si: "sou médico?" e se a
  # equipe vê o Espaço do Médico — a lista de colegas não viaja
  def own_clinical_access(access)
    ids = Array(access['doctor_user_ids']).map(&:to_i)
    { 'team_view' => access['team_view'] == true, 'doctor_user_ids' => ids & [Current.user.id] }
  end

  def voice_settings_of(record)
    @voice_settings_of ||= {}
    @voice_settings_of[record.id] ||= Crm::VoiceAgent::Settings.new(record.account, crm_settings: record)
  end

  # caixa do WhatsApp p/ continuar por escrito: a do card; senão a da Integração (só o voice)
  def voice_handoff_inbox_id(cfg, agents, key)
    value = agents.dig(key, 'handoff_inbox_id').presence
    value ||= cfg.dig('voice', 'handoff_inbox_id') if key == 'voice'
    value.presence&.to_i
  end

  # 🎙️ (195) lista do dia do Agente de Ligação: só vale se for de HOJE (a de
  # ontem some sozinha); mode 'shadow' = ligaria, 'live' = está na campanha
  def voice_shadow_json(cfg)
    shadow = cfg.dig('voice_state', 'shadow') || {}
    today = Time.current.in_time_zone('America/Sao_Paulo').to_date.to_s
    return { 'date' => today, 'at' => nil, 'mode' => 'shadow', 'items' => [] } unless shadow['date'] == today

    shadow.slice('date', 'at', 'mode', 'campaign_id', 'items')
  end

  # badge do Radar na sidebar: admin vê tudo; atendente só vê os avisos
  # do próprio painel + os sem direcionamento
  def visible_alerts_count(cfg)
    alerts = Array(cfg.dig('opportunity_state', 'alerts'))
    return alerts.size if Current.account_user.administrator?

    alerts.count { |a| Crm::RadarAudience.visible_to?(a, Current.user.id) }
  end

  def meta_ads_json(s)
    cfg = s.meta_ads_config || {}
    {
      pixel_id: cfg['pixel_id'],
      access_token_set: cfg['access_token'].present?,
      ad_account_id: cfg['ad_account_id'],
      test_event_code: cfg['test_event_code'],
      configured: cfg['pixel_id'].present? && cfg['access_token'].present?,
      insights_configured: cfg['ad_account_id'].present? && cfg['access_token'].present?,
      whatsapp_datasets: meta_whatsapp_datasets(s, cfg)
    }
  end

  # 📣 item 345: caixa do WhatsApp → conjunto de dados da conta (só leitura)
  def meta_whatsapp_datasets(setting, cfg)
    Crm::MetaWabaDatasets.new(setting.account, cfg).overview
  rescue StandardError => e
    Rails.logger.warn "[MetaWabaDatasets] lista da tela falhou: #{e.message}"
    []
  end

  # cor escolhida pelo admin por card da fileira (item 143): só strings de
  # cor/gradiente CSS simples — nada de caracteres que escapem do style
  # {mode, key, blocks} de um painel; modo fixo sem chave válida vira cor do
  # dia; "cor do dia" sem bloco próprio = nada a guardar (nil)
  def sanitize_panel_palette(raw)
    h = (raw || {}).to_h
    key = palette_key(h['mode'], h['key'])
    mode = palette_mode(h['mode'], key)
    blocks = sanitize_palette_blocks(h['blocks'])
    return nil if mode == 'day' && blocks.empty?

    { 'mode' => mode, 'key' => key, 'blocks' => blocks }
  end

  # modo fixo sem chave válida vira cor do dia; 'random' (item 387) = uma
  # paleta sorteada cada vez que a tela abre
  def palette_mode(raw_mode, key)
    mode = %w[day fixed salad random mix].include?(raw_mode.to_s) ? raw_mode.to_s : 'day'
    mode == 'fixed' && key.blank? ? 'day' : mode
  end

  # ♿ item 423: na mistura a chave é qual mistura (sem chave válida = todas as 6)
  def palette_key(raw_mode, raw_key)
    if raw_mode.to_s == 'mix'
      PALETTE_MIX_KEYS.include?(raw_key.to_s) ? raw_key.to_s : 'todas'
    else
      PALETTE_KEYS.include?(raw_key.to_s) ? raw_key.to_s : ''
    end
  end

  # blocos: id curto da seção (cada tela tem os seus) → chave de paleta
  def sanitize_palette_blocks(raw)
    (raw || {}).to_h.to_a.first(30).each_with_object({}) do |(bid, pk), acc|
      next unless bid.to_s.match?(/\A[a-z0-9_-]{1,40}\z/) && PALETTE_KEYS.include?(pk.to_s)

      acc[bid.to_s] = pk.to_s
    end
  end

  # item 266: cada célula da grade do ímã = {id, x, y, w} inteiros dentro das
  # 12 colunas; lista ausente vira nil (o painel monta a grade pela ordem antiga)
  def sanitize_blocked_days(list)
    Array(list).filter_map do |b|
      next b.to_s if b.is_a?(String)

      h = b.respond_to?(:permit) ? b.permit(:date, :unit, :doctor).to_h : b.to_h
      date = h['date'].to_s[/\A\d{4}-\d{2}-\d{2}\z/]
      next if date.blank?

      part = { 'date' => date, 'unit' => h['unit'].to_s[0, 40].presence, 'doctor' => h['doctor'].to_s[0, 80].presence }.compact
      part.size == 1 ? date : part
    end.uniq
  end

  # 🗓️ item 415: vigência (from/until em AAAA-MM-DD) e "sem encaixe" (solo) da faixa —
  # data inválida ou vazia sai; solo só fica quando é true
  def window_validity(win)
    %w[from until].each do |key|
      date = Crm::AgendaSlots.iso_date(win[key])
      date ? win[key] = date.to_s : win.delete(key)
    end
    win = Crm::AgendaSlots.solo?(win) ? win.merge('solo' => true) : win.except('solo')
    # ⏱️ item 431: "os robôs seguem este bloco" (ritmo próprio da avaliação) — só fica quando é true
    Crm::AgendaSlots.truthy?(win['own_pace']) && !win['solo'] ? win.merge('own_pace' => true) : win.except('own_pace')
  end

  # 📅 item 375: abertura pontual = {date, doctor, unit, start, end, block};
  # sem data, médico, unidade ou com "até" antes do "das", cai fora
  # 🧩 item 441 (30/11): "ajustar horário deste dia" — `replace` (só quando true) diz que
  # os turnos desta data SÃO a agenda inteira do médico na unidade (a faixa da semana sai)
  HHMM = /\A([01]\d|2[0-3]):[0-5]\d\z/
  def sanitize_open_days(list)
    Array(list).filter_map do |o|
      h = o.respond_to?(:permit) ? o.permit(:date, :doctor, :unit, :start, :end, :block, :replace, :solo, only: []).to_h : o.to_h
      date = h['date'].to_s[/\A\d{4}-\d{2}-\d{2}\z/]
      doctor = h['doctor'].to_s[0, 80].presence
      unit = h['unit'].to_s[0, 40].presence
      from = h['start'].to_s[HHMM]
      to = h['end'].to_s[HHMM]
      next if date.blank? || doctor.nil? || unit.nil? || from.nil? || to.nil? || from >= to

      block = h['block'].to_i
      { 'date' => date, 'doctor' => doctor, 'unit' => unit, 'start' => from, 'end' => to,
        'block' => block.between?(5, 120) ? block : 15 }.merge(open_day_extras(h))
    end.uniq { |o| o.values_at('date', 'doctor', 'unit', 'start') }
  end

  # faixa reservada (`only`) e, 🧩 item 441, `replace` — cada um só quando vale
  def open_day_extras(attrs)
    only = Array(attrs['only']).map(&:to_s) & Crm::AgendaSlots::RESERVABLE
    extras = only.any? ? { 'only' => only } : {}
    extras = extras.merge('replace' => true) if Crm::AgendaSlots.truthy?(attrs['replace'])
    # faixa SEM ENCAIXE (item 415) ajustada num dia continua sem encaixe naquele dia
    Crm::AgendaSlots.solo?(attrs) ? extras.merge('solo' => true) : extras
  end

  # item 366: cadeado de UM horário ({date, time, unit, doctor}); lixo cai fora
  # 🗂️ agendas independentes (28/11): cadeado da grade de avaliação ou da de
  # retorno/pós-op leva a agenda junto; sem `lane` (os antigos) fecha as duas
  def lock_lane(value)
    value.to_s.presence_in(Crm::AgendaSlots::LANES)
  end

  def sanitize_blocked_slots(list)
    Array(list).filter_map do |b|
      h = b.respond_to?(:permit) ? b.permit(:date, :time, :unit, :doctor, :lane).to_h : b.to_h
      next if h['date'].to_s !~ /\A\d{4}-\d{2}-\d{2}\z/ || h['time'].to_s !~ /\A\d{1,2}:\d{2}\z/

      blocked_slot(h)
    end.uniq
  end

  def blocked_slot(raw)
    { 'date' => raw['date'], 'time' => raw['time'], 'unit' => raw['unit'].to_s[0, 40].presence,
      'doctor' => raw['doctor'].to_s[0, 80].presence, 'lane' => lock_lane(raw['lane']) }.compact
  end

  def sanitize_block_grid(list)
    return nil unless list.is_a?(Array)

    list.first(20).filter_map do |raw|
      g = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
      id = g['id'].to_s[0, 40]
      next if id.blank?

      w = g['w'].to_i.clamp(2, 12)
      { 'id' => id, 'x' => g['x'].to_i.clamp(0, 12 - w), 'y' => g['y'].to_i.clamp(0, 9999), 'w' => w }
    end
  end

  # item 266b: célula do card na grade de 12 colunas; h em linhas de 16 px
  # min_w: blocos = 2 colunas; cards do Meu Painel (item 276) = 1 quadrado
  def sanitize_tile_grid(list, min_w: 2)
    return nil unless list.is_a?(Array)

    list.first(KPI_LAYOUT_MAX).filter_map do |raw|
      g = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
      id = g['id'].to_s[0, 40]
      next if id.blank?

      w = g['w'].to_i.clamp(min_w, 12)
      { 'id' => id, 'x' => g['x'].to_i.clamp(0, 12 - w), 'y' => g['y'].to_i.clamp(0, 9999), 'w' => w,
        'h' => g['h'].to_i.clamp(4, 80) }
    end
  end

  def sanitize_kpi_colors(raw)
    (raw || {}).to_h.to_a.first(KPI_LAYOUT_MAX).each_with_object({}) do |(k, v), acc|
      key = k.to_s[0, 40]
      color = v.to_s.strip[0, 160]
      next if key.blank? || color.blank?
      next unless color.match?(/\A[#(),.%a-zA-Z0-9\s-]+\z/)

      acc[key] = color
    end
  end

  def google_ads_json(s) # rubocop:disable Metrics/AbcSize
    cfg = s.google_ads_config || {}
    {
      measurement_id: cfg['measurement_id'],
      traffic_source_rules: Cevico::TrafficSource.sanitize_rules(cfg['traffic_source_rules']),
      api_secret_set: cfg['api_secret'].present?,
      client_id: cfg['client_id'],
      developer_token_set: cfg['developer_token'].present?,
      customer_id: cfg['customer_id'],
      configured: cfg['measurement_id'].present? && cfg['api_secret'].present?,
      insights_configured: cfg['developer_token'].present? && cfg['customer_id'].present?,
      ga4_property_id: cfg['ga4_property_id'],
      service_account_set: cfg['service_account_json'].present?,
      cost_configured: cfg['ga4_property_id'].present? && cfg['service_account_json'].present?,
      # 🔎 Search Console: o e-mail da conta de serviço é o que se adiciona lá
      service_account_email: Cevico::GoogleServiceAccount.email(cfg['service_account_json']),
      search_console_site: cfg['search_console_site'].presence || Cevico::SearchConsole::DEFAULT_SITE,
      search_console_fetched_at: (cfg.dig('search_console_cache', 'fetched_at') unless cfg.dig('search_console_cache', 'demo')),
      search_console_error: cfg.dig('search_console_cache', 'error')
    }.merge(google_ads_api_json(cfg))
  end

  # 🎯 item 371: estado do envio direto ao Google Ads (segredos nunca voltam)
  def google_ads_api_json(cfg)
    api = Cevico::GoogleAdsApi.new(cfg)
    {
      login_customer_id: cfg['login_customer_id'],
      oauth_client_id: cfg['oauth_client_id'],
      oauth_secret_set: cfg['oauth_client_secret'].present?,
      oauth_refresh_token_set: cfg['oauth_refresh_token'].present?,
      ads_impersonate_email: cfg['ads_impersonate_email'],
      ads_auth_mode: api.auth_mode,
      ads_api_configured: api.configured?,
      conversions_via: cfg['conversions_via'].presence || 'ga4',
      ads_actions: cfg['ads_conversion_actions'] || {},
      ads_variables: cfg['ads_custom_variables'] || {},
      ads_prepared_at: cfg['ads_prepared_at'],
      ads_last_error: cfg['ads_last_error']
    }
  end

  # Extrai o path do webhook do primeiro nó Webhook ativo no workflow
  def extract_webhook_path(workflow)
    nodes = workflow['nodes'] || []
    webhook_node = nodes.find { |n| n['type'] == 'n8n-nodes-base.webhook' }
    webhook_node&.dig('parameters', 'path')
  rescue StandardError
    nil
  end
end
