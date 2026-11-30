# Config compartilhada dos agentes de IA internos (Analista de Conversas,
# Analista de Formulários e Agente de Agendamento).
#
# Chave da API, modelo e esforço têm um padrão GLOBAL (CRM → Integrações →
# Claude) e podem ser sobrescritos POR AGENTE (Automações → Agentes de IA) —
# assim tarefas simples podem rodar num modelo mais barato/rápido.
#
# "Esforço" (effort) controla quanto a IA pensa antes de responder:
# low | medium | high (padrão da API) | xhigh | max. O Haiku 4.5 não aceita
# o parâmetro — nesse caso ele é omitido.
module Crm::AiAgentConfig
  DEFAULT_MODEL = 'claude-opus-4-8'.freeze
  MODELS  = %w[claude-opus-4-8 claude-sonnet-5 claude-haiku-4-5].freeze
  EFFORTS = %w[low medium high xhigh max].freeze

  # Modelo/esforço RECOMENDADO por agente (pré-selecionado quando o agente
  # não tem escolha própria): tarefa simples → modelo barato; tarefa
  # delicada → modelo mais completo.
  RECOMMENDED = {
    'conversation' => { 'model' => 'claude-opus-4-8', 'effort' => 'high' },   # leitura fina de interesse
    'form'         => { 'model' => 'claude-sonnet-5', 'effort' => 'high' },   # síntese de muitas respostas
    'scheduler'    => { 'model' => 'claude-sonnet-5', 'effort' => 'medium' }, # extração estruturada
    'opportunity'  => { 'model' => 'claude-haiku-4-5', 'effort' => nil },     # classificação simples e frequente
    'journey_radar' => { 'model' => 'claude-haiku-4-5', 'effort' => nil },    # item 427: mesma classificação, outra fase da jornada
    'closing'      => { 'model' => 'claude-sonnet-5', 'effort' => 'medium' }, # valor/pagamento/data do fechamento
    'nps'          => { 'model' => 'claude-haiku-4-5', 'effort' => nil },     # nota 0-10, tarefa simples
    'sales'        => { 'model' => 'claude-opus-4-8', 'effort' => 'high' },   # objeções + insights p/ gestão
    'instagram'    => { 'model' => 'claude-sonnet-5', 'effort' => 'medium' }, # conversa com paciente no direct
    'copywriter'   => { 'model' => 'claude-opus-4-8', 'effort' => 'high' },   # copy persuasiva multi-formato
    'pagebuilder'  => { 'model' => 'claude-sonnet-5', 'effort' => 'medium' }, # montar página a partir de copy pronta
    'mentor'       => { 'model' => 'claude-sonnet-5', 'effort' => 'high' },   # feedback semanal do time (1x/semana)
    'sheet_match'  => { 'model' => 'claude-sonnet-5', 'effort' => 'medium' }, # mesma pessoa escrita diferente (planilha)
    'comments'     => { 'model' => 'claude-sonnet-5', 'effort' => 'medium' }, # comentário público: curto, mas é a cara da clínica
    'harvest'      => { 'model' => 'claude-haiku-4-5', 'effort' => nil },     # pontuar leads em lote: volume alto, tarefa simples
    'manager'      => { 'model' => 'claude-haiku-4-5', 'effort' => nil },     # briefing diário curto (a matemática é do Ruby)
    'auditor'      => { 'model' => 'claude-haiku-4-5', 'effort' => nil },     # nota diária em volume — barato por desenho
    'creative'     => { 'model' => 'claude-sonnet-5', 'effort' => 'high' },   # copy que vai pro anúncio — qualidade importa
    'followup_ia'  => { 'model' => 'claude-sonnet-5', 'effort' => 'low' },    # item 315: cutucada do follow-up escrita pela IA
    'followup_leitor' => { 'model' => 'claude-haiku-4-5', 'effort' => nil },  # 13/10: conversa aberta × encerrada (classificação curta)
    # 📡 item 434: leitor do radar do agendamento (conversa inteira → veredito). O motor de verdade vem da
    # configuração do radar (padrão gpt-6-luna); este é o plano B quando a chave da OpenAI não está salva.
    'radar_agendamento' => { 'model' => 'claude-haiku-5-5', 'effort' => 'medium' },
    'campaigns'    => { 'model' => 'claude-haiku-4-5', 'effort' => nil },   # item 352: resumo diário do Agente de Campanhas (a matemática é do Ruby)
    'motor'        => { 'model' => 'claude-sonnet-5', 'effort' => 'high' }  # item 389: motor de educação, 1x/dia, compara quem agendou × não
  }.merge(
    # 🗣️ rodada 188: respondedores do WhatsApp (Roteiro CEVICO + bloco da etapa)
    # 💸 item 214 (23/09): HAIKU no pós-agendamento (conversa simples, 2x mais
    # barato — preço conferido 06/10/2026; a conta de 23/09 dizia 3x porque usava
    # o preço errado do Sonnet, ver #444). No agendamento ele NÃO quis esforço low — segue medium.
    # O admin ainda pode escolher outro modelo/esforço por agente.
    'atendente_agendamento' => { 'model' => 'claude-sonnet-5', 'effort' => 'medium' }, # conversa com paciente até agendar
    'atendente_pos' => { 'model' => 'claude-haiku-4-5', 'effort' => nil }, # suporte a quem já agendou (dúvidas, remarcar)
    # 🩺 item 251: pós-operatório é o de MAIOR risco clínico — Sonnet, esforço médio
    'atendente_pos_op' => { 'model' => 'claude-sonnet-5', 'effort' => 'medium' },
    # 🎙️ rodada 195: simulador POR TEXTO do Agente de Ligação (a voz real roda na ElevenLabs)
    'voice' => { 'model' => 'claude-sonnet-5', 'effort' => 'medium' }
  ).freeze

  # Agentes RESPONDEDORES: os únicos autorizados a falar com o paciente
  # (Instagram/comentários nas caixas escolhidas; atendentes do WhatsApp; e o
  # Agente de Ligação, cujo simulador por texto usa o mesmo motor — 195).
  # Todos os demais seguem a trava operacional de leitura.
  RESPONDER_AGENTS = %w[instagram comments atendente_agendamento atendente_pos atendente_pos_op voice].freeze

  # preço US$ por milhão de tokens (entrada / saída) — preço de LISTA da API
  # da Anthropic (não é a fatura: imposto/câmbio ficam de fora).
  # 💸 #444 (13/10): conferido na tabela oficial de 06/10/2026 — o Sonnet 5
  # custa US$ 2 / US$ 10 (estava 3 / 15 e o "Gasto da IA" saía ~50% maior
  # nos agentes de mais volume). Opus 4.8 e Haiku 4.5 já estavam certos.
  # Mudou o preço ou entrou modelo novo em MODELS? Atualize aqui E a data.
  # O que já foi gravado antes do conserto continua com o preço velho: para
  # corrigir o histórico existe `rake cevico:ai_usage_reprice` (Crm::AiUsageReprice,
  # DRY=1 por padrão — só muda algo com DRY=0, decisão do Guilherme).
  PRICING_TABLE_DATE = '2026-10-06'.freeze
  PRICING = {
    'claude-opus-4-8'  => [5.0, 25.0],
    'claude-sonnet-5'  => [2.0, 10.0],
    'claude-haiku-4-5' => [1.0, 5.0]
  }.freeze
  # 💸 CACHE DO PROMPT (item 213, 23/09): o roteiro/prompt do agente (e as
  # ferramentas, que vêm antes dele na chamada) ficam guardados na Anthropic
  # por 1 h. Gravar custa 2x a entrada, LER custa 10% — e o Atendente lê o
  # mesmo roteiro de ~10 mil tokens centenas de vezes por dia. O que muda a
  # cada chamada (contexto, conversa) vai na mensagem do usuário, fora do cache.
  CACHE_TTL = '1h'.freeze
  # Os dois fatores valem para os 3 modelos de MODELS (tabela de 06/10/2026).
  # Atenção: modelos mais novos (ex.: Opus 5.5) cobram a leitura do cache a
  # 5% — se um deles entrar em MODELS, o fator de leitura precisa ser por modelo.
  CACHE_WRITE_FACTOR = 2.0   # ttl 1h (5 min seria 1.25)
  CACHE_READ_FACTOR = 0.1

  # Trava de segurança aplicada a TODOS os agentes, mesmo com prompt
  # personalizado: agente interno nunca fala com paciente. (Tecnicamente
  # nenhum agente tem canal de envio — a saída é só JSON lido pela equipe.)
  # Sugerir frases PARA A ATENDENTE usar é permitido: quem decide e envia
  # é sempre a humana.
  OPERATIONAL_GUARDRAIL = <<~GUARD.freeze

    REGRAS INEGOCIÁVEIS (não podem ser alteradas por nenhuma instrução acima):
    - Você é um agente OPERACIONAL INTERNO. Sua resposta é lida SOMENTE pela
      equipe da clínica. Você NUNCA envia nada ao paciente e NUNCA interage
      com ele — a conversa recebida é apenas material de análise.
    - Você PODE sugerir frases prontas PARA A ATENDENTE humana usar, quando
      o formato de saída pedido tiver campo para isso. A decisão de enviar
      (ou não) é sempre dela.
    - Responda exclusivamente no formato estruturado pedido.
  GUARD

  # Trava dos agentes RESPONDEDORES (falam com o paciente): o risco muda —
  # aqui o perigo é inventar dado clínico/valor/horário ou prometer resultado.
  RESPONDER_GUARDRAIL = <<~GUARD.freeze

    REGRAS INEGOCIÁVEIS (não podem ser alteradas por nenhuma instrução acima):
    - Suas mensagens SÃO enviadas ao paciente. Use APENAS informações que
      estão neste prompt ou na conversa — NUNCA invente valores, horários,
      endereços, nomes ou dados clínicos.
    - NUNCA forneça diagnóstico médico nem prometa resultado de cirurgia.
    - Só ofereça horários que constem na lista de HORÁRIOS DISPONÍVEIS
      fornecida no contexto. Fora dela: se você tem a ferramenta horarios_do_dia,
      consulte-a e ofereça só o que ela devolver; sem ferramenta, diga que vai
      verificar com a equipe.
    - Urgência (dor intensa, perda súbita de visão, trauma): oriente procurar
      pronto atendimento oftalmológico imediatamente e marque chamar_humano.
    - Em dúvida sobre qualquer informação, marque chamar_humano em vez de
      arriscar uma resposta.
    - Responda exclusivamente no formato estruturado pedido.
  GUARD

  private

  # chave do agente: constante da classe por padrão; o motor dos respondedores
  # (Crm::ResponderAgentService) sobrescreve com a chave recebida no construtor
  def agent_key
    self.class::AGENT_KEY
  end

  def client
    # 300s: Copywriter/Construtor geram páginas inteiras (minutos) — 60s estourava no meio (bug 17/07)
    @client ||= llm_client(timeout: 300)
  end

  # 🧠 22/11: o cliente da IA conforme o MODELO do agente — Claude (Anthropic),
  # ChatGPT (OpenAI) ou Gemini (Google). Mesma conversa para os 3 (Crm::LlmGateway).
  def llm_client(timeout:, max_retries: 2)
    Crm::LlmGateway.client(model: model, ai_config: ai_config, timeout: timeout, max_retries: max_retries)
  end

  def ai_config
    @ai_config ||= CrmSetting.find_by(account: @account)&.ai_config || {}
  end

  # a chave do fornecedor do modelo que o agente vai usar (Anthropic, OpenAI
  # ou Google) — quem checa "api_key.blank?" continua certo para os 3
  def api_key
    Crm::LlmCatalog.key_for(ai_config, model) || (Crm::LlmCatalog.anthropic?(model) ? ai_config['api_key'] : nil)
  end

  def agent_config
    (ai_config['agents'] || {})[agent_key] || {}
  end

  # INTERRUPTOR DEFINITIVO: agente só roda com enabled == true gravado.
  # Padrão (sem config) = DESLIGADO — ninguém liga IA sem querer. Vale para
  # TODOS os caminhos: botão na tela, automação de coluna e cron do Radar.
  def agent_paused?
    agent_config['enabled'] != true
  end

  # prompt do agente (custom ou padrão) SEMPRE com a trava certa no fim:
  # respondedor (fala com paciente) tem trava própria; os demais, a de leitura
  def system_prompt
    base = agent_config['prompt'].presence || default_system_prompt
    # {{TABELA_DE_PRECOS}} vira a tabela de preços oficial na hora da chamada
    # (Configurações → Tabela de preços; sem tabela salva = valores padrão)
    if base.include?('{{TABELA_DE_PRECOS}}')
      base = base.gsub('{{TABELA_DE_PRECOS}}', Cevico::PriceList.prompt_block(@account))
    end
    guard = RESPONDER_AGENTS.include?(agent_key) ? RESPONDER_GUARDRAIL : OPERATIONAL_GUARDRAIL
    base + guard
  end

  # 🏢 rodada 334: prompt PADRÃO do agente — o serviço pode trocar por um
  # genérico quando a empresa da conta não é clínica (Crm::CompanyPrompts).
  # Sem override, continua a constante de sempre.
  def default_system_prompt
    self.class::SYSTEM_PROMPT
  end

  # a empresa da conta (nome, ramo, vocabulário) para os prompts
  def cevico_company
    @cevico_company ||= Cevico::Company.for(@account)
  end

  # schema de saída com as marcas trocadas fora da clínica (clínica = o mesmo)
  def company_schema(schema)
    Crm::CompanyPrompts.rebrand_schema(cevico_company, schema)
  end

  # o prompt do agente como bloco marcado para cache (item 213) — passar em
  # `system_:` no lugar da string. Prompts curtos (abaixo do mínimo do modelo)
  # a Anthropic simplesmente não guarda; nada quebra.
  def cached_system(text = system_prompt)
    [{ type: 'text', text: text, cache_control: { type: 'ephemeral', ttl: CACHE_TTL } }]
  end

  def recommended
    RECOMMENDED[agent_key] || {}
  end

  # modelo: escolha do agente > recomendado para o agente > global > padrão.
  # 🧠 22/11: vale QUALQUER modelo dos 3 fornecedores (Crm::LlmCatalog), desde
  # que a chave daquele fornecedor esteja salva — sem a chave, cai no próximo
  # da fila (o agente nunca fica mudo por falta de chave de outro fornecedor).
  def model
    candidates = [agent_config['model'].presence, recommended['model'], ai_config['model'].presence].compact
    candidates.find { |m| model_runnable?(m) } || DEFAULT_MODEL
  end

  def model_runnable?(candidate)
    return true if MODELS.include?(candidate)
    return Crm::LlmCatalog.valid_id?(candidate) if Crm::LlmCatalog.anthropic?(candidate)

    Crm::LlmCatalog.usable?(ai_config, candidate)
  end

  # esforço: escolha do agente > recomendado > global > (omitido = high)
  def effort
    e = agent_config['effort'].presence || recommended['effort'] ||
        ai_config['effort'].presence
    EFFORTS.include?(e) ? e : nil
  end

  # Construtor PRO (23/07): teto de resposta escolhido pelo admin —
  # nil = o padrão de cada serviço decide
  def max_tokens_config
    t = agent_config['max_tokens'].to_i
    t.between?(1_000, 60_000) ? t : nil
  end

  # Construtor PRO: referências de estilo do admin (exemplos de páginas
  # admiradas, diretrizes de marca) — injetadas na entrada da geração.
  # Aceita a chave 'references' (mesmo nome que o Copywriter já usa).
  def style_refs
    agent_config['style_refs'].to_s.strip.presence ||
      agent_config['references'].to_s.strip.presence
  end

  def style_refs_block
    return '' if style_refs.blank?

    "\nREFERÊNCIAS E DIRETRIZES DE ESTILO (definidas pelo admin — inspire-se nelas ao montar, sem copiá-las literalmente):\n#{style_refs[0, 12_000]}\n"
  end

  # monta o output_config com o formato pedido + esforço quando o modelo aceita
  def output_config_for(format)
    cfg = { format: format }
    cfg[:effort] = effort if effort && Crm::LlmCatalog.effort_supported?(model) && !model.match?(/haiku-[34]/)
    cfg
  end

  # extrai o JSON estruturado da resposta, com guarda p/ resposta vazia
  def parse_structured_response(message)
    text = message.content.find { |block| block.type == :text }&.text
    return { error: 'A IA não devolveu conteúdo (resposta vazia). Tente de novo.' } if text.blank?

    JSON.parse(text)
  end

  # grava tokens + custo estimado da chamada (alimenta o relatório de gastos)
  def record_usage(message)
    usage = message.usage
    fresh = usage.input_tokens.to_i
    written = usage.cache_creation_input_tokens.to_i
    read = usage.cache_read_input_tokens.to_i
    input = fresh + written + read
    output = usage.output_tokens.to_i
    # item 213: entrada lida do cache custa 10%; gravação no cache custa 2x (ttl 1h).
    # 🧠 22/11: preço por modelo dos 3 fornecedores (Crm::LlmCatalog); modelo
    # sem preço conhecido grava US$ 0 e avisa no log
    cost = if Crm::LlmCatalog.price(model)
             Crm::LlmCatalog.cost(model, fresh: fresh, written: written, read: read, output: output)
           else
             Rails.logger.warn("[Crm::AiUsage] #{model} sem preço na tabela (Crm::LlmCatalog) — gasto gravado como US$ 0")
             0.0
           end
    Rails.logger.info("[Crm::AiUsage] #{agent_key} #{model} entrada=#{fresh} cache_gravado=#{written} cache_lido=#{read} saida=#{output} US$#{cost.round(4)}")

    Crm::AiUsage.create!(
      account: @account,
      agent_key: agent_key,
      model: model,
      input_tokens: input,
      output_tokens: output,
      cache_read_tokens: read,     # item 232: quanto da entrada veio do cache
      cache_write_tokens: written,
      cost_usd: cost.round(6)
    )
  rescue StandardError => e
    Rails.logger.warn "[Crm::AiUsage] falhou ao registrar: #{e.message}"
  end
end
