# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[7.2].define(version: 2026_11_30_010000) do
  # These extensions should be enabled to support this database
  enable_extension "pg_stat_statements"
  enable_extension "pg_trgm"
  enable_extension "pgcrypto"
  enable_extension "plpgsql"
  enable_extension "unaccent"
  enable_extension "vector"

  create_table "access_tokens", force: :cascade do |t|
    t.string "owner_type"
    t.bigint "owner_id"
    t.string "token"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["owner_type", "owner_id"], name: "index_access_tokens_on_owner_type_and_owner_id"
    t.index ["token"], name: "index_access_tokens_on_token", unique: true
  end

  create_table "account_saml_settings", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "sso_url"
    t.text "certificate"
    t.string "sp_entity_id"
    t.string "idp_entity_id"
    t.json "role_mappings", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_account_saml_settings_on_account_id"
  end

  create_table "account_users", force: :cascade do |t|
    t.bigint "account_id"
    t.bigint "user_id"
    t.integer "role", default: 0
    t.bigint "inviter_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.datetime "active_at", precision: nil
    t.integer "availability", default: 0, null: false
    t.boolean "auto_offline", default: true, null: false
    t.bigint "custom_role_id"
    t.bigint "agent_capacity_policy_id"
    t.index ["account_id", "user_id"], name: "uniq_user_id_per_account_id", unique: true
    t.index ["account_id"], name: "index_account_users_on_account_id"
    t.index ["agent_capacity_policy_id"], name: "index_account_users_on_agent_capacity_policy_id"
    t.index ["custom_role_id"], name: "index_account_users_on_custom_role_id"
    t.index ["user_id"], name: "index_account_users_on_user_id"
  end

  create_table "accounts", id: :serial, force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "locale", default: 0
    t.string "domain", limit: 100
    t.string "support_email", limit: 100
    t.bigint "feature_flags", default: 0, null: false
    t.integer "auto_resolve_duration"
    t.jsonb "limits", default: {}
    t.jsonb "custom_attributes", default: {}
    t.integer "status", default: 0
    t.jsonb "internal_attributes", default: {}, null: false
    t.jsonb "settings", default: {}
    t.bigint "feature_flags_ext_1", default: 0, null: false
    t.index ["status"], name: "index_accounts_on_status"
  end

  create_table "action_mailbox_inbound_emails", force: :cascade do |t|
    t.integer "status", default: 0, null: false
    t.string "message_id", null: false
    t.string "message_checksum", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["message_id", "message_checksum"], name: "index_action_mailbox_inbound_emails_uniqueness", unique: true
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", precision: nil, null: false
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "agent_bot_inboxes", force: :cascade do |t|
    t.integer "inbox_id"
    t.integer "agent_bot_id"
    t.integer "status", default: 0
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "account_id"
  end

  create_table "agent_bots", force: :cascade do |t|
    t.string "name"
    t.string "description"
    t.string "outgoing_url"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "account_id"
    t.integer "bot_type", default: 0
    t.jsonb "bot_config", default: {}
    t.string "secret"
    t.index ["account_id"], name: "index_agent_bots_on_account_id"
  end

  create_table "agent_capacity_policies", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 255, null: false
    t.text "description"
    t.jsonb "exclusion_rules", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_agent_capacity_policies_on_account_id"
  end

  create_table "agent_sessions", force: :cascade do |t|
    t.integer "session_type", null: false
    t.string "subject_type", null: false
    t.bigint "subject_id", null: false
    t.string "result_type"
    t.bigint "result_id"
    t.bigint "account_id", null: false
    t.bigint "assistant_id", null: false
    t.bigint "user_id"
    t.string "llm_model"
    t.float "credits_consumed"
    t.jsonb "faq_ids", default: []
    t.jsonb "document_ids", default: []
    t.jsonb "scenario_ids", default: []
    t.jsonb "run_context", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "cited_document_ids", default: [], null: false
    t.jsonb "used_faq_ids", default: [], null: false
    t.index ["account_id", "result_type", "result_id"], name: "idx_on_account_id_result_type_result_id_ca66c00cd7"
    t.index ["account_id", "session_type", "created_at"], name: "idx_on_account_id_session_type_created_at_c20a14bd4e"
    t.index ["account_id", "subject_type", "subject_id"], name: "idx_on_account_id_subject_type_subject_id_6d60963b3d"
    t.index ["account_id"], name: "index_agent_sessions_on_account_id"
    t.index ["assistant_id"], name: "index_agent_sessions_on_assistant_id"
    t.index ["cited_document_ids"], name: "index_agent_sessions_on_cited_document_ids", using: :gin
    t.index ["document_ids"], name: "index_agent_sessions_on_document_ids", using: :gin
    t.index ["used_faq_ids"], name: "index_agent_sessions_on_used_faq_ids", using: :gin
    t.index ["user_id"], name: "index_agent_sessions_on_user_id"
  end

  create_table "applied_slas", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "sla_policy_id", null: false
    t.bigint "conversation_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "sla_status", default: 0
    t.datetime "completed_at"
    t.index ["account_id", "sla_policy_id", "conversation_id"], name: "index_applied_slas_on_account_sla_policy_conversation", unique: true
    t.index ["account_id"], name: "index_applied_slas_on_account_id"
    t.index ["conversation_id"], name: "index_applied_slas_on_conversation_id"
    t.index ["sla_policy_id"], name: "index_applied_slas_on_sla_policy_id"
  end

  create_table "article_embeddings", force: :cascade do |t|
    t.bigint "article_id", null: false
    t.text "term", null: false
    t.vector "embedding", limit: 1536
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["embedding"], name: "index_article_embeddings_on_embedding", using: :ivfflat
  end

  create_table "articles", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "portal_id", null: false
    t.integer "category_id"
    t.integer "folder_id"
    t.string "title"
    t.text "description"
    t.text "content"
    t.integer "status"
    t.integer "views"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "author_id"
    t.bigint "associated_article_id"
    t.jsonb "meta", default: {}
    t.string "slug", null: false
    t.integer "position"
    t.string "locale", default: "en", null: false
    t.string "draft_title"
    t.text "draft_content"
    t.index ["account_id"], name: "index_articles_on_account_id"
    t.index ["associated_article_id"], name: "index_articles_on_associated_article_id"
    t.index ["author_id"], name: "index_articles_on_author_id"
    t.index ["portal_id"], name: "index_articles_on_portal_id"
    t.index ["slug"], name: "index_articles_on_slug", unique: true
    t.index ["status"], name: "index_articles_on_status"
    t.index ["views"], name: "index_articles_on_views"
  end

  create_table "assignment_policies", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 255, null: false
    t.text "description"
    t.integer "assignment_order", default: 0, null: false
    t.integer "conversation_priority", default: 0, null: false
    t.integer "fair_distribution_limit", default: 100, null: false
    t.integer "fair_distribution_window", default: 3600, null: false
    t.boolean "enabled", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "exclude_older_than_hours", default: 168
    t.index ["account_id", "name"], name: "index_assignment_policies_on_account_id_and_name", unique: true
    t.index ["account_id"], name: "index_assignment_policies_on_account_id"
    t.index ["enabled"], name: "index_assignment_policies_on_enabled"
  end

  create_table "attachments", id: :serial, force: :cascade do |t|
    t.integer "file_type", default: 0
    t.string "external_url"
    t.float "coordinates_lat", default: 0.0
    t.float "coordinates_long", default: 0.0
    t.integer "message_id", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "fallback_title"
    t.string "extension"
    t.jsonb "meta", default: {}
    t.index ["account_id"], name: "index_attachments_on_account_id"
    t.index ["message_id"], name: "index_attachments_on_message_id"
  end

  create_table "audits", force: :cascade do |t|
    t.bigint "auditable_id"
    t.string "auditable_type"
    t.bigint "associated_id"
    t.string "associated_type"
    t.bigint "user_id"
    t.string "user_type"
    t.string "username"
    t.string "action"
    t.jsonb "audited_changes"
    t.integer "version", default: 0
    t.string "comment"
    t.string "remote_address"
    t.string "request_uuid"
    t.datetime "created_at", precision: nil
    t.index ["associated_type", "associated_id", "created_at"], name: "index_audits_on_associated_and_created_at"
    t.index ["associated_type", "associated_id"], name: "associated_index"
    t.index ["auditable_type", "auditable_id", "version"], name: "auditable_index"
    t.index ["created_at"], name: "index_audits_on_created_at"
    t.index ["request_uuid"], name: "index_audits_on_request_uuid"
    t.index ["user_id", "user_type"], name: "user_index"
  end

  create_table "automation_rule_pending_executions", force: :cascade do |t|
    t.bigint "automation_rule_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "account_id", null: false
    t.bigint "message_id"
    t.datetime "due_at", null: false
    t.string "episode_key", null: false
    t.integer "status", default: 0, null: false
    t.string "skip_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_automation_rule_pending_executions_on_account_id"
    t.index ["automation_rule_id", "conversation_id", "episode_key"], name: "uniq_automation_pending_execution_episode", unique: true
    t.index ["automation_rule_id"], name: "index_automation_rule_pending_executions_on_automation_rule_id"
    t.index ["conversation_id"], name: "index_automation_rule_pending_executions_on_conversation_id"
    t.index ["status", "due_at"], name: "index_automation_rule_pending_executions_on_status_and_due_at"
    t.index ["status", "updated_at"], name: "index_automation_pending_executions_on_status_and_updated_at"
  end

  create_table "automation_rules", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.text "description"
    t.string "event_name", null: false
    t.jsonb "conditions", default: "{}", null: false
    t.jsonb "actions", default: "{}", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "active", default: true, null: false
    t.integer "execution_delay"
    t.index ["account_id"], name: "index_automation_rules_on_account_id"
  end

  create_table "calls", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "message_id"
    t.bigint "accepted_by_agent_id"
    t.string "provider_call_id", null: false
    t.integer "provider", default: 0, null: false
    t.integer "direction", null: false
    t.string "status", default: "ringing", null: false
    t.datetime "started_at"
    t.integer "duration_seconds"
    t.string "end_reason"
    t.jsonb "meta", default: {}
    t.text "transcript"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "contact_id"], name: "index_calls_on_account_id_and_contact_id"
    t.index ["account_id", "conversation_id"], name: "index_calls_on_account_id_and_conversation_id"
    t.index ["account_id", "created_at"], name: "index_calls_on_account_id_and_created_at"
    t.index ["message_id"], name: "index_calls_on_message_id"
    t.index ["provider", "provider_call_id"], name: "index_calls_on_provider_and_provider_call_id", unique: true
  end

  create_table "campaign_recipients", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "campaign_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "inbox_id", null: false
    t.string "source_id"
    t.integer "status", default: 0, null: false
    t.string "error_code"
    t.string "error_title"
    t.text "error_message"
    t.text "message_content"
    t.datetime "sent_at"
    t.datetime "delivered_at"
    t.datetime "read_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "campaign_id"], name: "index_campaign_recipients_on_account_id_and_campaign_id"
    t.index ["account_id"], name: "index_campaign_recipients_on_account_id"
    t.index ["campaign_id", "contact_id"], name: "index_campaign_recipients_on_campaign_id_and_contact_id", unique: true
    t.index ["campaign_id", "status"], name: "index_campaign_recipients_on_campaign_id_and_status"
    t.index ["campaign_id"], name: "index_campaign_recipients_on_campaign_id"
    t.index ["contact_id"], name: "index_campaign_recipients_on_contact_id"
    t.index ["inbox_id"], name: "index_campaign_recipients_on_inbox_id"
    t.index ["source_id"], name: "index_campaign_recipients_on_source_id", unique: true, where: "(source_id IS NOT NULL)"
  end

  create_table "campaigns", force: :cascade do |t|
    t.integer "display_id", null: false
    t.string "title", null: false
    t.text "description"
    t.text "message", null: false
    t.integer "sender_id"
    t.boolean "enabled", default: true
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.jsonb "trigger_rules", default: {}
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "campaign_type", default: 0, null: false
    t.integer "campaign_status", default: 0, null: false
    t.jsonb "audience", default: []
    t.datetime "scheduled_at", precision: nil
    t.boolean "trigger_only_during_business_hours", default: false
    t.jsonb "template_params"
    t.datetime "started_at"
    t.datetime "completed_at"
    t.index ["account_id"], name: "index_campaigns_on_account_id"
    t.index ["campaign_status"], name: "index_campaigns_on_campaign_status"
    t.index ["campaign_type"], name: "index_campaigns_on_campaign_type"
    t.index ["inbox_id"], name: "index_campaigns_on_inbox_id"
    t.index ["scheduled_at"], name: "index_campaigns_on_scheduled_at"
  end

  create_table "canned_responses", id: :serial, force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "short_code"
    t.text "content"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "captain_assistant_responses", force: :cascade do |t|
    t.string "question", null: false
    t.text "answer", null: false
    t.vector "embedding", limit: 1536
    t.bigint "assistant_id", null: false
    t.bigint "documentable_id"
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "status", default: 1, null: false
    t.string "documentable_type"
    t.boolean "edited", default: false, null: false
    t.index ["account_id"], name: "index_captain_assistant_responses_on_account_id"
    t.index ["assistant_id"], name: "index_captain_assistant_responses_on_assistant_id"
    t.index ["documentable_id", "documentable_type"], name: "idx_cap_asst_resp_on_documentable"
    t.index ["embedding"], name: "vector_idx_knowledge_entries_embedding", using: :ivfflat
    t.index ["status"], name: "index_captain_assistant_responses_on_status"
  end

  create_table "captain_assistants", force: :cascade do |t|
    t.string "name", null: false
    t.bigint "account_id", null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "config", default: {}, null: false
    t.jsonb "response_guidelines", default: []
    t.jsonb "guardrails", default: []
    t.index ["account_id"], name: "index_captain_assistants_on_account_id"
  end

  create_table "captain_custom_tools", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "slug", null: false
    t.string "title", null: false
    t.text "description"
    t.string "http_method", default: "GET", null: false
    t.text "endpoint_url", null: false
    t.text "request_template"
    t.text "response_template"
    t.string "auth_type", default: "none"
    t.jsonb "auth_config", default: {}
    t.jsonb "param_schema", default: []
    t.boolean "enabled", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "slug"], name: "index_captain_custom_tools_on_account_id_and_slug", unique: true
    t.index ["account_id"], name: "index_captain_custom_tools_on_account_id"
  end

  create_table "captain_documents", force: :cascade do |t|
    t.string "name"
    t.text "external_link", null: false
    t.text "content"
    t.bigint "assistant_id", null: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "status", default: 0, null: false
    t.jsonb "metadata", default: {}
    t.integer "sync_status"
    t.datetime "last_synced_at"
    t.datetime "last_sync_attempted_at"
    t.index "assistant_id, md5(external_link)", name: "idx_captain_documents_on_assistant_id_and_external_link_md5", unique: true
    t.index ["account_id", "assistant_id", "sync_status", "last_synced_at"], name: "idx_captain_documents_on_account_assistant_sync_stats"
    t.index ["account_id", "sync_status"], name: "index_captain_documents_on_account_id_and_sync_status"
    t.index ["account_id"], name: "index_captain_documents_on_account_id"
    t.index ["assistant_id"], name: "index_captain_documents_on_assistant_id"
    t.index ["status"], name: "index_captain_documents_on_status"
  end

  create_table "captain_faq_observations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "faq_suggestion_id"
    t.string "generated_question", null: false
    t.text "generated_answer", null: false
    t.string "language", default: "en", null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_captain_faq_observations_on_account_id"
    t.index ["conversation_id", "faq_suggestion_id"], name: "idx_captain_faq_observations_on_conversation_and_suggestion", unique: true, where: "(faq_suggestion_id IS NOT NULL)"
    t.index ["conversation_id"], name: "index_captain_faq_observations_on_conversation_id"
    t.index ["faq_suggestion_id"], name: "index_captain_faq_observations_on_faq_suggestion_id"
  end

  create_table "captain_faq_suggestions", force: :cascade do |t|
    t.string "question", null: false
    t.text "answer", null: false
    t.vector "embedding", limit: 1536
    t.bigint "assistant_id", null: false
    t.bigint "account_id", null: false
    t.string "language", default: "en", null: false
    t.integer "source_count", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "assistant_id", "status", "language"], name: "idx_cap_faq_suggestions_on_account_assistant_status_language"
    t.index ["account_id"], name: "index_captain_faq_suggestions_on_account_id"
    t.index ["assistant_id"], name: "index_captain_faq_suggestions_on_assistant_id"
    t.index ["embedding"], name: "vector_idx_captain_faq_suggestions_embedding", opclass: :vector_cosine_ops, using: :ivfflat
  end

  create_table "captain_inboxes", force: :cascade do |t|
    t.bigint "captain_assistant_id", null: false
    t.bigint "inbox_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["captain_assistant_id", "inbox_id"], name: "index_captain_inboxes_on_captain_assistant_id_and_inbox_id", unique: true
    t.index ["captain_assistant_id"], name: "index_captain_inboxes_on_captain_assistant_id"
    t.index ["inbox_id"], name: "index_captain_inboxes_on_inbox_id"
  end

  create_table "captain_message_reports", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "message_id", null: false
    t.bigint "user_id", null: false
    t.string "report_reason", null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_captain_message_reports_on_account_id"
    t.index ["conversation_id"], name: "index_captain_message_reports_on_conversation_id"
    t.index ["message_id"], name: "index_captain_message_reports_on_message_id"
    t.index ["user_id"], name: "index_captain_message_reports_on_user_id"
  end

  create_table "captain_scenarios", force: :cascade do |t|
    t.string "title"
    t.text "description"
    t.text "instruction"
    t.jsonb "tools", default: []
    t.boolean "enabled", default: true, null: false
    t.bigint "assistant_id", null: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_captain_scenarios_on_account_id"
    t.index ["assistant_id", "enabled"], name: "index_captain_scenarios_on_assistant_id_and_enabled"
    t.index ["assistant_id"], name: "index_captain_scenarios_on_assistant_id"
    t.index ["enabled"], name: "index_captain_scenarios_on_enabled"
  end

  create_table "categories", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "portal_id", null: false
    t.string "name"
    t.text "description"
    t.integer "position"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "locale", default: "en"
    t.string "slug", null: false
    t.bigint "parent_category_id"
    t.bigint "associated_category_id"
    t.string "icon", default: ""
    t.string "icon_color", default: ""
    t.index ["associated_category_id"], name: "index_categories_on_associated_category_id"
    t.index ["locale", "account_id"], name: "index_categories_on_locale_and_account_id"
    t.index ["locale"], name: "index_categories_on_locale"
    t.index ["parent_category_id"], name: "index_categories_on_parent_category_id"
    t.index ["slug", "locale", "portal_id"], name: "index_categories_on_slug_and_locale_and_portal_id", unique: true
  end

  create_table "cevico_ad_creatives", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "ad_id", null: false
    t.string "ad_name"
    t.string "adset_id"
    t.string "adset_name"
    t.string "campaign_id"
    t.string "campaign_name"
    t.string "effective_status"
    t.string "format", default: "other", null: false
    t.jsonb "creative", default: {}, null: false
    t.datetime "synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "ad_id"], name: "index_cevico_ad_creatives_on_account_id_and_ad_id", unique: true
    t.index ["account_id", "campaign_id"], name: "index_cevico_ad_creatives_on_account_id_and_campaign_id"
    t.index ["account_id"], name: "index_cevico_ad_creatives_on_account_id"
  end

  create_table "cevico_ad_insights", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "ad_id", null: false
    t.date "date", null: false
    t.jsonb "metrics", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "ad_id", "date"], name: "index_cevico_ad_insights_on_account_id_and_ad_id_and_date", unique: true
    t.index ["account_id", "date"], name: "index_cevico_ad_insights_on_account_id_and_date"
    t.index ["account_id"], name: "index_cevico_ad_insights_on_account_id"
  end

  create_table "cevico_call_campaign_contacts", force: :cascade do |t|
    t.bigint "call_campaign_id", null: false
    t.bigint "contact_id", null: false
    t.string "status", default: "queued", null: false
    t.string "provider_conversation_id"
    t.bigint "call_id"
    t.string "outcome"
    t.text "error"
    t.integer "attempts", default: 0, null: false
    t.datetime "called_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["call_campaign_id", "contact_id"], name: "idx_on_call_campaign_id_contact_id_354be64df7", unique: true
    t.index ["call_campaign_id"], name: "index_cevico_call_campaign_contacts_on_call_campaign_id"
    t.index ["contact_id"], name: "index_cevico_call_campaign_contacts_on_contact_id"
    t.index ["provider_conversation_id"], name: "idx_on_provider_conversation_id_eaf197986e"
  end

  create_table "cevico_call_campaigns", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "status", default: 0, null: false
    t.jsonb "audience", default: {}, null: false
    t.text "objective"
    t.text "first_message"
    t.string "apply_label"
    t.jsonb "hours"
    t.integer "daily_cap", default: 50, null: false
    t.integer "concurrency", default: 2, null: false
    t.datetime "scheduled_at"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.jsonb "stats", default: {}, null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "status"], name: "index_cevico_call_campaigns_on_account_id_and_status"
    t.index ["account_id"], name: "index_cevico_call_campaigns_on_account_id"
  end

  create_table "cevico_calls", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.bigint "contact_id"
    t.bigint "conversation_id"
    t.bigint "user_id"
    t.bigint "message_id"
    t.string "meta_call_id", null: false
    t.integer "direction", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.string "wa_id"
    t.string "display_name"
    t.datetime "started_at"
    t.datetime "answered_at"
    t.datetime "ended_at"
    t.integer "duration"
    t.string "end_reason"
    t.string "error_code"
    t.text "error_message"
    t.text "sdp_offer"
    t.text "sdp_answer"
    t.jsonb "events", default: [], null: false
    t.integer "recording_duration"
    t.string "recording_mime"
    t.text "transcript"
    t.string "transcript_status"
    t.text "transcript_error"
    t.text "summary"
    t.datetime "transcribed_at"
    t.boolean "simulated", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "handled_by", default: "human", null: false
    t.string "provider"
    t.string "provider_call_id"
    t.string "outcome"
    t.bigint "campaign_id"
    t.jsonb "analysis", default: {}, null: false
    t.decimal "cost_usd", precision: 12, scale: 6
    t.index ["account_id", "meta_call_id"], name: "index_cevico_calls_on_account_id_and_meta_call_id", unique: true
    t.index ["account_id", "provider_call_id"], name: "index_cevico_calls_on_account_id_and_provider_call_id"
    t.index ["account_id", "started_at"], name: "index_cevico_calls_on_account_id_and_started_at"
    t.index ["account_id", "status"], name: "index_cevico_calls_on_account_id_and_status"
    t.index ["account_id"], name: "index_cevico_calls_on_account_id"
    t.index ["campaign_id"], name: "index_cevico_calls_on_campaign_id"
    t.index ["contact_id"], name: "index_cevico_calls_on_contact_id"
    t.index ["user_id"], name: "index_cevico_calls_on_user_id"
  end

  create_table "cevico_campaign_actions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "channel", null: false
    t.string "level", null: false
    t.string "ref_id", null: false
    t.string "ref_name"
    t.string "campaign_id"
    t.string "campaign_name"
    t.string "rule", null: false
    t.string "kind", null: false
    t.string "severity", default: "atencao", null: false
    t.string "status", default: "suggested", null: false
    t.string "key", null: false
    t.string "title", null: false
    t.text "evidence"
    t.text "suggestion"
    t.string "expected"
    t.jsonb "payload", default: {}, null: false
    t.jsonb "metrics_before", default: {}, null: false
    t.jsonb "metrics_after", default: {}, null: false
    t.string "outcome"
    t.date "suggested_on", null: false
    t.datetime "decided_at"
    t.bigint "decided_by_id"
    t.datetime "applied_at"
    t.string "applied_mode"
    t.datetime "learned_at"
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "channel", "ref_id"], name: "idx_on_account_id_channel_ref_id_a77366bd7c"
    t.index ["account_id", "key", "suggested_on"], name: "idx_on_account_id_key_suggested_on_041bac315a"
    t.index ["account_id", "status"], name: "index_cevico_campaign_actions_on_account_id_and_status"
    t.index ["account_id"], name: "index_cevico_campaign_actions_on_account_id"
  end

  create_table "cevico_campaign_days", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "channel", default: "google", null: false
    t.string "campaign_id", null: false
    t.string "campaign_name"
    t.date "date", null: false
    t.decimal "spend", precision: 12, scale: 2, default: "0.0", null: false
    t.integer "clicks", default: 0, null: false
    t.integer "impressions", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "channel", "campaign_id", "date"], name: "index_campaign_days_unique_day", unique: true
    t.index ["account_id", "date"], name: "index_cevico_campaign_days_on_account_id_and_date"
    t.index ["account_id"], name: "index_cevico_campaign_days_on_account_id"
  end

  create_table "cevico_content_items", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "title", null: false
    t.string "format", default: "post", null: false
    t.string "stage", default: "ideia", null: false
    t.integer "owner_id"
    t.date "due_on"
    t.text "notes"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "archived_at"
    t.index ["account_id", "stage"], name: "index_cevico_content_items_on_account_id_and_stage"
    t.index ["account_id"], name: "index_cevico_content_items_on_account_id"
  end

  create_table "cevico_finance_entries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.date "entry_date", null: false
    t.string "kind", null: false
    t.string "category"
    t.string "description", default: "", null: false
    t.decimal "amount", precision: 12, scale: 2, default: "0.0", null: false
    t.integer "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "entry_date"], name: "index_cevico_finance_entries_on_account_id_and_entry_date"
    t.index ["account_id", "kind"], name: "index_cevico_finance_entries_on_account_id_and_kind"
    t.index ["account_id"], name: "index_cevico_finance_entries_on_account_id"
  end

  create_table "cevico_goal_plans", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.date "month", null: false
    t.jsonb "targets", default: {}, null: false
    t.text "guidance"
    t.jsonb "process_notes", default: [], null: false
    t.jsonb "milestones", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "indicator_meta", default: {}, null: false
    t.string "period_type", default: "month", null: false
    t.index ["account_id", "period_type", "month"], name: "index_cevico_goal_plans_on_account_period_start", unique: true
    t.index ["account_id"], name: "index_cevico_goal_plans_on_account_id"
  end

  create_table "cevico_journey_messages", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.boolean "active", default: true, null: false
    t.string "step", default: "consulta", null: false
    t.bigint "inbox_id"
    t.jsonb "trigger", default: {}, null: false
    t.jsonb "audience", default: {}, null: false
    t.jsonb "content", default: {}, null: false
    t.string "approval", default: "auto", null: false
    t.boolean "expects_reply", default: false, null: false
    t.string "confirm_label"
    t.boolean "decline_alert", default: true, null: false
    t.boolean "respect_quiet", default: true, null: false
    t.integer "position", default: 0, null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "active"], name: "index_cevico_journey_messages_on_account_id_and_active"
    t.index ["account_id"], name: "index_cevico_journey_messages_on_account_id"
  end

  create_table "cevico_journey_sends", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "journey_message_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "conversation_id"
    t.string "source_type"
    t.bigint "source_id"
    t.string "event_key", null: false
    t.datetime "scheduled_for", null: false
    t.string "status", default: "queued", null: false
    t.datetime "sent_at"
    t.string "reply"
    t.datetime "replied_at"
    t.text "reply_text"
    t.text "error"
    t.text "preview"
    t.jsonb "variables", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "scheduled_for"], name: "index_cevico_journey_sends_on_account_id_and_scheduled_for"
    t.index ["account_id", "status"], name: "index_cevico_journey_sends_on_account_id_and_status"
    t.index ["account_id"], name: "index_cevico_journey_sends_on_account_id"
    t.index ["contact_id"], name: "index_cevico_journey_sends_on_contact_id"
    t.index ["journey_message_id", "event_key"], name: "index_cevico_journey_sends_on_journey_message_id_and_event_key", unique: true
    t.index ["journey_message_id"], name: "index_cevico_journey_sends_on_journey_message_id"
  end

  create_table "cevico_oftalmofacil_surgeries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "contact_id"
    t.string "item_token", null: false
    t.integer "scheduling_id"
    t.integer "item_id"
    t.string "status_id"
    t.string "status_label"
    t.string "status_kind", default: "outro", null: false
    t.string "patient_name"
    t.string "patient_cpf"
    t.string "patient_phone"
    t.string "patient_email"
    t.string "provider_name"
    t.string "clinic_name"
    t.integer "clinic_id"
    t.string "doctor_crm"
    t.string "procedure_name"
    t.string "procedure_type"
    t.string "eye"
    t.date "surgery_date"
    t.string "surgery_hour"
    t.decimal "amount", precision: 12, scale: 2
    t.decimal "clinic_price", precision: 12, scale: 2
    t.decimal "profit", precision: 12, scale: 2
    t.decimal "rebate", precision: 12, scale: 2
    t.decimal "paid_amount", precision: 12, scale: 2
    t.datetime "of_created_at"
    t.datetime "of_modified_at"
    t.string "match_via"
    t.string "applied_action"
    t.datetime "applied_at"
    t.jsonb "raw", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "cevico_source_id"
    t.string "cevico_born_via"
    t.index ["account_id", "item_token"], name: "index_of_surgeries_unique_token", unique: true
    t.index ["account_id", "status_kind"], name: "idx_on_account_id_status_kind_028c0b09a6"
    t.index ["account_id", "surgery_date"], name: "idx_on_account_id_surgery_date_a7392a9e19"
    t.index ["contact_id"], name: "index_cevico_oftalmofacil_surgeries_on_contact_id"
  end

  create_table "cevico_page_refs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "cevico_page_id"
    t.string "token", null: false
    t.jsonb "source_data", default: {}, null: false
    t.bigint "contact_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "created_at"], name: "index_cevico_page_refs_on_account_id_and_created_at"
    t.index ["cevico_page_id"], name: "index_cevico_page_refs_on_cevico_page_id"
    t.index ["contact_id"], name: "index_cevico_page_refs_on_contact_id"
    t.index ["token"], name: "index_cevico_page_refs_on_token", unique: true
  end

  create_table "cevico_page_traffic", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "cevico_page_id", null: false
    t.date "date", null: false
    t.string "source", default: "direto", null: false
    t.string "campaign", default: "", null: false
    t.integer "views", default: 0, null: false
    t.integer "cta_clicks", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "date"], name: "index_cevico_page_traffic_on_account_id_and_date"
    t.index ["cevico_page_id", "date", "source", "campaign"], name: "index_page_traffic_unique_bucket", unique: true
  end

  create_table "cevico_pages", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "title", null: false
    t.string "slug", null: false
    t.string "category", default: "captacao", null: false
    t.string "status", default: "draft", null: false
    t.string "emoji"
    t.string "color"
    t.string "subtitle"
    t.text "body"
    t.string "meta_title"
    t.text "meta_description"
    t.string "cta_label"
    t.string "cta_url"
    t.bigint "views_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "sections", default: [], null: false
    t.bigint "next_page_id"
    t.integer "cta_clicks_count", default: 0, null: false
    t.integer "next_clicks_count", default: 0, null: false
    t.jsonb "daily_stats", default: {}, null: false
    t.jsonb "ab_variants", default: [], null: false
    t.jsonb "team_comments", default: [], null: false
    t.string "seo_keywords"
    t.text "custom_html"
    t.index ["account_id", "category"], name: "index_cevico_pages_on_account_id_and_category"
    t.index ["account_id"], name: "index_cevico_pages_on_account_id"
    t.index ["next_page_id"], name: "index_cevico_pages_on_next_page_id"
    t.index ["slug"], name: "index_cevico_pages_on_slug", unique: true
  end

  create_table "cevico_people_profiles", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.jsonb "disc", default: {}, null: false
    t.jsonb "goals", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "life", default: {}, null: false
    t.jsonb "assessments", default: [], null: false
    t.index ["account_id", "user_id"], name: "index_cevico_people_profiles_on_account_id_and_user_id", unique: true
    t.index ["account_id"], name: "index_cevico_people_profiles_on_account_id"
    t.index ["user_id"], name: "index_cevico_people_profiles_on_user_id"
  end

  create_table "cevico_pillars", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "subtitle"
    t.string "emoji", default: "🏛️"
    t.string "color", default: "navy"
    t.string "status", default: "atencao", null: false
    t.text "health_note"
    t.jsonb "owner_ids", default: [], null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "position"], name: "index_cevico_pillars_on_account_id_and_position"
    t.index ["account_id"], name: "index_cevico_pillars_on_account_id"
  end

  create_table "cevico_short_links", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "code", null: false
    t.string "kind", null: false
    t.text "token", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_cevico_short_links_on_account_id"
    t.index ["code"], name: "index_cevico_short_links_on_code", unique: true
    t.index ["expires_at"], name: "index_cevico_short_links_on_expires_at"
  end

  create_table "cevico_sources", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "key", null: false
    t.string "name", null: false
    t.string "kind", default: "partner", null: false
    t.string "color"
    t.integer "position", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.jsonb "config", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "key"], name: "index_cevico_sources_on_account_id_and_key", unique: true
  end

  create_table "cevico_stock_items", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "category", default: "lentes", null: false
    t.string "specification", default: ""
    t.integer "quantity", default: 0, null: false
    t.integer "min_quantity", default: 0, null: false
    t.decimal "unit_cost", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "sale_price", precision: 12, scale: 2, default: "0.0", null: false
    t.string "supplier", default: ""
    t.string "notes", default: ""
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "category"], name: "index_cevico_stock_items_on_account_id_and_category"
    t.index ["account_id"], name: "index_cevico_stock_items_on_account_id"
  end

  create_table "cevico_stock_orders", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "stock_item_id"
    t.string "item_name", null: false
    t.string "specification", default: ""
    t.integer "quantity", default: 1, null: false
    t.string "reason", default: ""
    t.string "status", default: "pendente", null: false
    t.integer "task_id"
    t.integer "contact_id"
    t.integer "created_by_id"
    t.datetime "received_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "status"], name: "index_cevico_stock_orders_on_account_id_and_status"
    t.index ["account_id"], name: "index_cevico_stock_orders_on_account_id"
    t.index ["stock_item_id"], name: "index_cevico_stock_orders_on_stock_item_id"
  end

  create_table "cevico_strategies", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "pillar_id", null: false
    t.string "kind", default: "estrategia", null: false
    t.string "title", null: false
    t.text "description"
    t.string "status", default: "andamento", null: false
    t.integer "owner_id"
    t.date "due_on"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "kind"], name: "index_cevico_strategies_on_account_id_and_kind"
    t.index ["account_id"], name: "index_cevico_strategies_on_account_id"
    t.index ["pillar_id"], name: "index_cevico_strategies_on_pillar_id"
  end

  create_table "cevico_tools", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "title", null: false
    t.string "emoji", default: "🧰", null: false
    t.string "category", default: "", null: false
    t.text "content", default: "", null: false
    t.integer "position", default: 0, null: false
    t.boolean "published", default: true, null: false
    t.integer "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_cevico_tools_on_account_id"
  end

  create_table "channel_api", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "webhook_url"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "identifier"
    t.string "hmac_token"
    t.boolean "hmac_mandatory", default: false
    t.jsonb "additional_attributes", default: {}
    t.string "secret"
    t.index ["hmac_token"], name: "index_channel_api_on_hmac_token", unique: true
    t.index ["identifier"], name: "index_channel_api_on_identifier", unique: true
  end

  create_table "channel_email", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "email", null: false
    t.string "forward_to_email", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "imap_enabled", default: false
    t.string "imap_address", default: ""
    t.integer "imap_port", default: 0
    t.string "imap_login", default: ""
    t.string "imap_password", default: ""
    t.boolean "imap_enable_ssl", default: true
    t.boolean "smtp_enabled", default: false
    t.string "smtp_address", default: ""
    t.integer "smtp_port", default: 0
    t.string "smtp_login", default: ""
    t.string "smtp_password", default: ""
    t.string "smtp_domain", default: ""
    t.boolean "smtp_enable_starttls_auto", default: true
    t.string "smtp_authentication", default: "login"
    t.string "smtp_openssl_verify_mode", default: "none"
    t.boolean "smtp_enable_ssl_tls", default: false
    t.jsonb "provider_config", default: {}
    t.string "provider"
    t.boolean "verified_for_sending", default: false, null: false
    t.string "imap_authentication", default: "plain"
    t.index ["email"], name: "index_channel_email_on_email", unique: true
    t.index ["forward_to_email"], name: "index_channel_email_on_forward_to_email", unique: true
  end

  create_table "channel_facebook_pages", id: :serial, force: :cascade do |t|
    t.string "page_id", null: false
    t.string "user_access_token", null: false
    t.string "page_access_token", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "instagram_id"
    t.index ["page_id", "account_id"], name: "index_channel_facebook_pages_on_page_id_and_account_id", unique: true
    t.index ["page_id"], name: "index_channel_facebook_pages_on_page_id"
  end

  create_table "channel_instagram", force: :cascade do |t|
    t.string "access_token", null: false
    t.datetime "expires_at", null: false
    t.integer "account_id", null: false
    t.string "instagram_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["instagram_id"], name: "index_channel_instagram_on_instagram_id", unique: true
  end

  create_table "channel_line", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "line_channel_id", null: false
    t.string "line_channel_secret", null: false
    t.string "line_channel_token", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["line_channel_id"], name: "index_channel_line_on_line_channel_id", unique: true
  end

  create_table "channel_sms", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "phone_number", null: false
    t.string "provider", default: "default"
    t.jsonb "provider_config", default: {}
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["phone_number"], name: "index_channel_sms_on_phone_number", unique: true
  end

  create_table "channel_telegram", force: :cascade do |t|
    t.string "bot_name"
    t.integer "account_id", null: false
    t.string "bot_token", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["bot_token"], name: "index_channel_telegram_on_bot_token", unique: true
  end

  create_table "channel_tiktok", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "business_id", null: false
    t.string "access_token", null: false
    t.datetime "expires_at", null: false
    t.string "refresh_token", null: false
    t.datetime "refresh_token_expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["business_id"], name: "index_channel_tiktok_on_business_id", unique: true
  end

  create_table "channel_twilio_sms", force: :cascade do |t|
    t.string "phone_number"
    t.string "auth_token", null: false
    t.string "account_sid", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "medium", default: 0
    t.string "messaging_service_sid"
    t.string "api_key_sid"
    t.jsonb "content_templates", default: {}
    t.datetime "content_templates_last_updated"
    t.boolean "voice_enabled", default: false, null: false
    t.string "twiml_app_sid"
    t.string "api_key_secret"
    t.jsonb "provider_config", default: {}
    t.index ["account_sid", "phone_number"], name: "index_channel_twilio_sms_on_account_sid_and_phone_number", unique: true
    t.index ["messaging_service_sid"], name: "index_channel_twilio_sms_on_messaging_service_sid", unique: true
    t.index ["phone_number"], name: "index_channel_twilio_sms_on_phone_number", unique: true
  end

  create_table "channel_twitter_profiles", force: :cascade do |t|
    t.string "profile_id", null: false
    t.string "twitter_access_token", null: false
    t.string "twitter_access_token_secret", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "tweets_enabled", default: true
    t.index ["account_id", "profile_id"], name: "index_channel_twitter_profiles_on_account_id_and_profile_id", unique: true
  end

  create_table "channel_web_widgets", id: :serial, force: :cascade do |t|
    t.string "website_url"
    t.integer "account_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "website_token"
    t.string "widget_color", default: "#1f93ff"
    t.string "welcome_title"
    t.string "welcome_tagline"
    t.integer "feature_flags", default: 7, null: false
    t.integer "reply_time", default: 0
    t.string "hmac_token"
    t.boolean "pre_chat_form_enabled", default: false
    t.jsonb "pre_chat_form_options", default: {}
    t.boolean "hmac_mandatory", default: false
    t.boolean "continuity_via_email", default: true, null: false
    t.text "allowed_domains", default: ""
    t.index ["hmac_token"], name: "index_channel_web_widgets_on_hmac_token", unique: true
    t.index ["website_token"], name: "index_channel_web_widgets_on_website_token", unique: true
  end

  create_table "channel_whatsapp", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "phone_number", null: false
    t.string "provider", default: "default"
    t.jsonb "provider_config", default: {}
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.jsonb "message_templates", default: {}
    t.datetime "message_templates_last_updated", precision: nil
    t.jsonb "phone_number_health", default: {}, null: false
    t.datetime "phone_number_health_checked_at"
    t.string "phone_number_health_error", limit: 500
    t.text "business_management_token"
    t.index ["phone_number"], name: "index_channel_whatsapp_on_phone_number", unique: true
    t.index ["phone_number_health_checked_at"], name: "index_channel_whatsapp_on_phone_number_health_checked_at"
  end

  create_table "companies", force: :cascade do |t|
    t.string "name", null: false
    t.string "domain"
    t.text "description"
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "contacts_count", default: 0, null: false
    t.jsonb "additional_attributes", default: {}
    t.jsonb "custom_attributes", default: {}
    t.datetime "last_activity_at", precision: nil
    t.index ["account_id", "domain"], name: "index_companies_on_account_and_domain", unique: true, where: "(domain IS NOT NULL)"
    t.index ["account_id"], name: "index_companies_on_account_id"
    t.index ["name", "account_id"], name: "index_companies_on_name_and_account_id"
  end

  create_table "contact_inboxes", force: :cascade do |t|
    t.bigint "contact_id"
    t.bigint "inbox_id"
    t.text "source_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "hmac_verified", default: false
    t.string "pubsub_token"
    t.index ["contact_id"], name: "index_contact_inboxes_on_contact_id"
    t.index ["inbox_id", "source_id"], name: "index_contact_inboxes_on_inbox_id_and_source_id", unique: true
    t.index ["inbox_id"], name: "index_contact_inboxes_on_inbox_id"
    t.index ["pubsub_token"], name: "index_contact_inboxes_on_pubsub_token", unique: true
    t.index ["source_id"], name: "index_contact_inboxes_on_source_id"
  end

  create_table "contacts", id: :serial, force: :cascade do |t|
    t.string "name", default: ""
    t.string "email"
    t.string "phone_number"
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.jsonb "additional_attributes", default: {}
    t.string "identifier"
    t.jsonb "custom_attributes", default: {}
    t.datetime "last_activity_at", precision: nil
    t.integer "contact_type", default: 0
    t.string "middle_name", default: ""
    t.string "last_name", default: ""
    t.string "location", default: ""
    t.string "country_code", default: ""
    t.boolean "blocked", default: false, null: false
    t.bigint "company_id"
    t.bigint "cevico_source_id"
    t.string "cevico_born_via"
    t.index "lower((email)::text), account_id", name: "index_contacts_on_lower_email_account_id"
    t.index ["account_id", "contact_type"], name: "index_contacts_on_account_id_and_contact_type"
    t.index ["account_id", "created_at"], name: "index_contacts_on_account_and_created_at"
    t.index ["account_id", "email", "phone_number", "identifier"], name: "index_contacts_on_nonempty_fields", where: "(((email)::text <> ''::text) OR ((phone_number)::text <> ''::text) OR ((identifier)::text <> ''::text))"
    t.index ["account_id", "last_activity_at"], name: "index_contacts_on_account_id_and_last_activity_at", order: { last_activity_at: "DESC NULLS LAST" }
    t.index ["account_id"], name: "index_contacts_on_account_id"
    t.index ["account_id"], name: "index_resolved_contact_account_id", where: "(((email)::text <> ''::text) OR ((phone_number)::text <> ''::text) OR ((identifier)::text <> ''::text))"
    t.index ["blocked"], name: "index_contacts_on_blocked"
    t.index ["company_id"], name: "index_contacts_on_company_id"
    t.index ["email", "account_id"], name: "uniq_email_per_account_contact", unique: true
    t.index ["identifier", "account_id"], name: "uniq_identifier_per_account_contact", unique: true
    t.index ["name", "email", "phone_number", "identifier"], name: "index_contacts_on_name_email_phone_number_identifier", opclass: :gin_trgm_ops, using: :gin
    t.index ["phone_number", "account_id"], name: "index_contacts_on_phone_number_and_account_id"
  end

  create_table "conversation_outcomes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "assistant_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "inbox_id", null: false
    t.datetime "first_captain_reply_at"
    t.datetime "last_captain_reply_at"
    t.integer "captain_reply_count", default: 0, null: false
    t.datetime "first_human_reply_at"
    t.datetime "handoff_at"
    t.string "handoff_reason_category"
    t.datetime "resolved_at"
    t.integer "csat_rating"
    t.datetime "csat_received_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "episode_trigger", default: "initial", null: false
    t.datetime "started_at", null: false
    t.datetime "ended_at"
    t.index ["account_id", "assistant_id", "handoff_at"], name: "idx_conversation_outcomes_on_assistant_handoff_at"
    t.index ["account_id", "assistant_id", "resolved_at"], name: "idx_conversation_outcomes_on_assistant_resolved_at"
    t.index ["account_id", "assistant_id", "started_at"], name: "idx_conversation_outcomes_on_assistant_started_at"
    t.index ["account_id", "conversation_id", "started_at"], name: "idx_conversation_outcomes_unique_boundary", unique: true
    t.index ["account_id", "conversation_id"], name: "idx_conversation_outcomes_initial_episode", unique: true, where: "((episode_trigger)::text = 'initial'::text)"
    t.index ["account_id", "conversation_id"], name: "idx_conversation_outcomes_open_episode", unique: true, where: "(ended_at IS NULL)"
    t.index ["account_id"], name: "index_conversation_outcomes_on_account_id"
    t.index ["assistant_id"], name: "index_conversation_outcomes_on_assistant_id"
    t.index ["conversation_id"], name: "index_conversation_outcomes_on_conversation_id"
    t.index ["inbox_id"], name: "index_conversation_outcomes_on_inbox_id"
  end

  create_table "conversation_participants", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.bigint "conversation_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["account_id"], name: "index_conversation_participants_on_account_id"
    t.index ["conversation_id"], name: "index_conversation_participants_on_conversation_id"
    t.index ["user_id", "conversation_id"], name: "index_conversation_participants_on_user_id_and_conversation_id", unique: true
    t.index ["user_id"], name: "index_conversation_participants_on_user_id"
  end

  create_table "conversations", id: :serial, force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "inbox_id", null: false
    t.integer "status", default: 0, null: false
    t.integer "assignee_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "contact_id"
    t.integer "display_id", null: false
    t.datetime "contact_last_seen_at", precision: nil
    t.datetime "agent_last_seen_at", precision: nil
    t.jsonb "additional_attributes", default: {}
    t.bigint "contact_inbox_id"
    t.uuid "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.string "identifier"
    t.datetime "last_activity_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.bigint "team_id"
    t.bigint "campaign_id"
    t.datetime "snoozed_until", precision: nil
    t.jsonb "custom_attributes", default: {}
    t.datetime "assignee_last_seen_at", precision: nil
    t.datetime "first_reply_created_at", precision: nil
    t.integer "priority"
    t.bigint "sla_policy_id"
    t.datetime "waiting_since"
    t.text "cached_label_list"
    t.bigint "assignee_agent_bot_id"
    t.datetime "status_changed_at"
    t.string "ai_assignee_type"
    t.index ["account_id", "display_id"], name: "index_conversations_on_account_id_and_display_id", unique: true
    t.index ["account_id", "id"], name: "index_conversations_on_id_and_account_id"
    t.index ["account_id", "inbox_id", "status", "assignee_id"], name: "conv_acid_inbid_stat_asgnid_idx"
    t.index ["account_id", "status", "created_at"], name: "index_conversations_on_account_id_status_created_at"
    t.index ["account_id"], name: "index_conversations_on_account_id"
    t.index ["assignee_id", "account_id"], name: "index_conversations_on_assignee_id_and_account_id"
    t.index ["campaign_id"], name: "index_conversations_on_campaign_id"
    t.index ["contact_id"], name: "index_conversations_on_contact_id"
    t.index ["contact_inbox_id"], name: "index_conversations_on_contact_inbox_id"
    t.index ["created_at"], name: "index_conversations_on_created_at"
    t.index ["first_reply_created_at"], name: "index_conversations_on_first_reply_created_at"
    t.index ["identifier", "account_id"], name: "index_conversations_on_identifier_and_account_id"
    t.index ["inbox_id"], name: "index_conversations_on_inbox_id"
    t.index ["priority"], name: "index_conversations_on_priority"
    t.index ["status", "account_id"], name: "index_conversations_on_status_and_account_id"
    t.index ["status", "priority"], name: "index_conversations_on_status_and_priority"
    t.index ["team_id"], name: "index_conversations_on_team_id"
    t.index ["uuid"], name: "index_conversations_on_uuid", unique: true
    t.index ["waiting_since"], name: "index_conversations_on_waiting_since"
  end

  create_table "copilot_messages", force: :cascade do |t|
    t.bigint "copilot_thread_id", null: false
    t.bigint "account_id", null: false
    t.jsonb "message", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "message_type", default: 0
    t.index ["account_id"], name: "index_copilot_messages_on_account_id"
    t.index ["copilot_thread_id"], name: "index_copilot_messages_on_copilot_thread_id"
  end

  create_table "copilot_threads", force: :cascade do |t|
    t.string "title", null: false
    t.bigint "user_id", null: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "assistant_id"
    t.index ["account_id"], name: "index_copilot_threads_on_account_id"
    t.index ["assistant_id"], name: "index_copilot_threads_on_assistant_id"
    t.index ["user_id"], name: "index_copilot_threads_on_user_id"
  end

  create_table "crm_agent_guidances", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "agent_key", null: false
    t.integer "conversation_id"
    t.bigint "message_id"
    t.string "source", default: "manual", null: false
    t.text "patient_excerpt"
    t.text "agent_text"
    t.text "ideal_reply"
    t.text "rule"
    t.string "target_section"
    t.string "status", default: "pending", null: false
    t.datetime "applied_at"
    t.bigint "created_by_id"
    t.bigint "applied_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "message_id"], name: "index_crm_agent_guidances_on_account_id_and_message_id"
    t.index ["account_id", "status"], name: "index_crm_agent_guidances_on_account_id_and_status"
    t.index ["account_id"], name: "index_crm_agent_guidances_on_account_id"
  end

  create_table "crm_ai_usages", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "agent_key", null: false
    t.string "model", null: false
    t.integer "input_tokens", default: 0, null: false
    t.integer "output_tokens", default: 0, null: false
    t.decimal "cost_usd", precision: 12, scale: 6, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "cache_read_tokens", default: 0, null: false
    t.integer "cache_write_tokens", default: 0, null: false
    t.index ["account_id", "agent_key"], name: "index_crm_ai_usages_on_account_id_and_agent_key"
    t.index ["account_id", "created_at"], name: "index_crm_ai_usages_on_account_id_and_created_at"
    t.index ["account_id"], name: "index_crm_ai_usages_on_account_id"
  end

  create_table "crm_automation_logs", force: :cascade do |t|
    t.bigint "automation_id", null: false
    t.bigint "contact_id", null: false
    t.string "status", default: "pending", null: false
    t.jsonb "payload", default: {}, null: false
    t.text "error_message"
    t.datetime "scheduled_at"
    t.datetime "fired_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["automation_id"], name: "index_crm_automation_logs_on_automation_id"
    t.index ["contact_id"], name: "index_crm_automation_logs_on_contact_id"
    t.index ["scheduled_at"], name: "index_crm_automation_logs_on_scheduled_at"
    t.index ["status"], name: "index_crm_automation_logs_on_status"
  end

  create_table "crm_automations", force: :cascade do |t|
    t.bigint "stage_id", null: false
    t.string "name", null: false
    t.string "trigger_type", null: false
    t.integer "delay_minutes", default: 0, null: false
    t.string "action_type", null: false
    t.jsonb "action_config", default: {}, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["stage_id"], name: "index_crm_automations_on_stage_id"
  end

  create_table "crm_campaign_contacts", force: :cascade do |t|
    t.bigint "campaign_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "conversation_id"
    t.datetime "sent_at"
    t.string "delivery_status", default: "sent", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["campaign_id", "contact_id"], name: "index_crm_campaign_contacts_on_campaign_id_and_contact_id", unique: true
    t.index ["campaign_id"], name: "index_crm_campaign_contacts_on_campaign_id"
    t.index ["contact_id"], name: "index_crm_campaign_contacts_on_contact_id"
    t.index ["conversation_id"], name: "index_crm_campaign_contacts_on_conversation_id"
  end

  create_table "crm_campaigns", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.bigint "sender_id"
    t.string "name", null: false
    t.jsonb "template_params", default: {}, null: false
    t.text "message_preview"
    t.jsonb "audience", default: {}, null: false
    t.string "apply_label"
    t.integer "status", default: 0, null: false
    t.jsonb "stats", default: {}, null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "conversion_stage_ids", default: [], null: false
    t.datetime "scheduled_at"
    t.jsonb "conversion_label_ids", default: [], null: false
    t.index ["account_id", "status"], name: "index_crm_campaigns_on_account_id_and_status"
    t.index ["account_id"], name: "index_crm_campaigns_on_account_id"
    t.index ["inbox_id"], name: "index_crm_campaigns_on_inbox_id"
    t.index ["scheduled_at"], name: "index_crm_campaigns_on_scheduled_at"
    t.index ["sender_id"], name: "index_crm_campaigns_on_sender_id"
  end

  create_table "crm_clinical_notes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "task_id"
    t.bigint "author_id", null: false
    t.string "doctor"
    t.datetime "performed_at", null: false
    t.jsonb "fields", default: {}, null: false
    t.text "observations"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "contact_id", "performed_at"], name: "index_clinical_notes_on_account_contact_performed"
    t.index ["account_id"], name: "index_crm_clinical_notes_on_account_id"
    t.index ["author_id"], name: "index_crm_clinical_notes_on_author_id"
    t.index ["contact_id"], name: "index_crm_clinical_notes_on_contact_id"
    t.index ["task_id"], name: "index_crm_clinical_notes_on_task_id"
  end

  create_table "crm_contact_stage_logs", force: :cascade do |t|
    t.bigint "crm_contact_id", null: false
    t.bigint "stage_id", null: false
    t.string "stage_name", null: false
    t.string "stage_color"
    t.string "event_type", default: "entered", null: false
    t.datetime "entered_at", null: false
    t.datetime "left_at"
    t.integer "duration_minutes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "cevico_source_id"
    t.string "cevico_born_via"
    t.index ["crm_contact_id", "entered_at"], name: "index_crm_contact_stage_logs_on_crm_contact_id_and_entered_at"
    t.index ["crm_contact_id"], name: "index_crm_contact_stage_logs_on_crm_contact_id"
    t.index ["stage_id", "entered_at"], name: "index_crm_stage_logs_on_stage_and_entered_at"
  end

  create_table "crm_contacts", force: :cascade do |t|
    t.bigint "contact_id", null: false
    t.bigint "pipeline_id", null: false
    t.bigint "stage_id", null: false
    t.bigint "assignee_id"
    t.decimal "value", precision: 15, scale: 2
    t.string "origin"
    t.string "procedure_of_interest"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "stage_moved_at"
    t.bigint "cevico_source_id"
    t.string "cevico_born_via"
    t.index ["assignee_id"], name: "index_crm_contacts_on_assignee_id"
    t.index ["contact_id", "pipeline_id"], name: "index_crm_contacts_on_contact_id_and_pipeline_id", unique: true
    t.index ["contact_id"], name: "index_crm_contacts_on_contact_id"
    t.index ["pipeline_id"], name: "index_crm_contacts_on_pipeline_id"
    t.index ["stage_id"], name: "index_crm_contacts_on_stage_id"
  end

  create_table "crm_followup_bots", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "inbox_id"
    t.bigint "sender_id"
    t.string "name", null: false
    t.boolean "active", default: true, null: false
    t.jsonb "steps", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "pipeline_id"
    t.bigint "stage_id"
    t.jsonb "required_labels", default: [], null: false
    t.jsonb "exclude_labels", default: [], null: false
    t.datetime "starts_at"
    t.datetime "ends_at"
    t.jsonb "activity_log", default: {}, null: false
    t.datetime "last_run_at"
    t.jsonb "inbox_ids", default: [], null: false
    t.jsonb "stage_ids", default: [], null: false
    t.index ["account_id", "active"], name: "index_crm_followup_bots_on_account_id_and_active"
    t.index ["account_id"], name: "index_crm_followup_bots_on_account_id"
    t.index ["inbox_id"], name: "index_crm_followup_bots_on_inbox_id"
    t.index ["pipeline_id"], name: "index_crm_followup_bots_on_pipeline_id"
    t.index ["sender_id"], name: "index_crm_followup_bots_on_sender_id"
    t.index ["stage_id"], name: "index_crm_followup_bots_on_stage_id"
  end

  create_table "crm_form_responses", force: :cascade do |t|
    t.bigint "crm_form_id", null: false
    t.bigint "account_id", null: false
    t.bigint "contact_id"
    t.jsonb "answers", default: [], null: false
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_crm_form_responses_on_account_id"
    t.index ["contact_id"], name: "index_crm_form_responses_on_contact_id"
    t.index ["crm_form_id"], name: "index_crm_form_responses_on_crm_form_id"
  end

  create_table "crm_forms", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "slug", null: false
    t.boolean "active", default: true, null: false
    t.string "intro_title"
    t.text "intro_text"
    t.text "thank_you_text"
    t.jsonb "questions", default: [], null: false
    t.jsonb "ai_insight", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "sent_count", default: 0, null: false
    t.jsonb "funnel_stats", default: {}, null: false
    t.index ["account_id"], name: "index_crm_forms_on_account_id"
    t.index ["slug"], name: "index_crm_forms_on_slug", unique: true
  end

  create_table "crm_message_automations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.bigint "sender_id"
    t.string "name", null: false
    t.string "trigger_label"
    t.integer "delay_days", default: 7, null: false
    t.jsonb "required_labels", default: [], null: false
    t.jsonb "exclude_labels", default: [], null: false
    t.string "marker_label"
    t.jsonb "template_params", default: {}, null: false
    t.text "message_preview"
    t.boolean "active", default: true, null: false
    t.jsonb "stats", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "trigger_stage_id"
    t.index ["account_id", "active"], name: "index_crm_message_automations_on_account_id_and_active"
    t.index ["account_id"], name: "index_crm_message_automations_on_account_id"
    t.index ["inbox_id"], name: "index_crm_message_automations_on_inbox_id"
    t.index ["sender_id"], name: "index_crm_message_automations_on_sender_id"
    t.index ["trigger_stage_id"], name: "index_crm_message_automations_on_trigger_stage_id"
  end

  create_table "crm_pipelines", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.text "description"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "position"], name: "index_crm_pipelines_on_account_id_and_position"
    t.index ["account_id"], name: "index_crm_pipelines_on_account_id"
  end

  create_table "crm_script_versions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "kind", default: "script", null: false
    t.string "agent_key"
    t.jsonb "content", default: {}, null: false
    t.string "note"
    t.bigint "created_by_id"
    t.bigint "guidance_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "created_at"], name: "index_crm_script_versions_on_account_id_and_created_at"
    t.index ["account_id"], name: "index_crm_script_versions_on_account_id"
  end

  create_table "crm_settings", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "n8n_base_url"
    t.string "n8n_api_key"
    t.jsonb "n8n_workflows", default: [], null: false
    t.datetime "n8n_workflows_fetched_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "meta_ads_config", default: {}, null: false
    t.jsonb "google_ads_config", default: {}, null: false
    t.jsonb "column_presets", default: [], null: false
    t.jsonb "agent_permissions", default: {}, null: false
    t.jsonb "ai_config", default: {}, null: false
    t.jsonb "sheets_config", default: {}, null: false
    t.jsonb "agenda_config", default: {}, null: false
    t.index ["account_id"], name: "index_crm_settings_on_account_id", unique: true
  end

  create_table "crm_stages", force: :cascade do |t|
    t.bigint "pipeline_id", null: false
    t.string "name", null: false
    t.string "color", default: "#6B7280", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "description"
    t.jsonb "settings", default: {}, null: false
    t.index ["pipeline_id", "position"], name: "index_crm_stages_on_pipeline_id_and_position"
    t.index ["pipeline_id"], name: "index_crm_stages_on_pipeline_id"
  end

  create_table "crm_weekly_feedbacks", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.date "week_start", null: false
    t.jsonb "stats", default: {}, null: false
    t.jsonb "feedback", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "cadence", default: "weekly", null: false
    t.index ["account_id", "user_id", "week_start", "cadence"], name: "idx_crm_weekly_feedbacks_unique", unique: true
    t.index ["account_id"], name: "index_crm_weekly_feedbacks_on_account_id"
    t.index ["user_id"], name: "index_crm_weekly_feedbacks_on_user_id"
  end

  create_table "crm_whatsapp_charges", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "waba_id", null: false
    t.string "phone_number", default: "", null: false
    t.date "day", null: false
    t.string "category", null: false
    t.string "pricing_type", null: false
    t.integer "volume", default: 0, null: false
    t.decimal "cost", precision: 12, scale: 4, default: "0.0", null: false
    t.string "currency", default: "USD", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "day"], name: "index_crm_whatsapp_charges_on_account_id_and_day"
    t.index ["account_id", "waba_id", "phone_number", "day", "category", "pricing_type"], name: "idx_crm_wa_charges_unique", unique: true
    t.index ["account_id"], name: "index_crm_whatsapp_charges_on_account_id"
  end

  create_table "csat_survey_responses", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "message_id", null: false
    t.integer "rating", null: false
    t.text "feedback_message"
    t.bigint "contact_id", null: false
    t.bigint "assigned_agent_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.text "csat_review_notes"
    t.datetime "review_notes_updated_at"
    t.bigint "review_notes_updated_by_id"
    t.index ["account_id"], name: "index_csat_survey_responses_on_account_id"
    t.index ["assigned_agent_id"], name: "index_csat_survey_responses_on_assigned_agent_id"
    t.index ["contact_id"], name: "index_csat_survey_responses_on_contact_id"
    t.index ["conversation_id"], name: "index_csat_survey_responses_on_conversation_id"
    t.index ["message_id"], name: "index_csat_survey_responses_on_message_id", unique: true
    t.index ["review_notes_updated_by_id"], name: "index_csat_survey_responses_on_review_notes_updated_by_id"
  end

  create_table "custom_attribute_definitions", force: :cascade do |t|
    t.string "attribute_display_name"
    t.string "attribute_key"
    t.integer "attribute_display_type", default: 0
    t.integer "default_value"
    t.integer "attribute_model", default: 0
    t.bigint "account_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.text "attribute_description"
    t.jsonb "attribute_values", default: []
    t.string "regex_pattern"
    t.string "regex_cue"
    t.index ["account_id"], name: "index_custom_attribute_definitions_on_account_id"
    t.index ["attribute_key", "attribute_model", "account_id"], name: "attribute_key_model_index", unique: true
  end

  create_table "custom_filters", force: :cascade do |t|
    t.string "name", null: false
    t.integer "filter_type", default: 0, null: false
    t.jsonb "query", default: "{}", null: false
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["account_id"], name: "index_custom_filters_on_account_id"
    t.index ["user_id"], name: "index_custom_filters_on_user_id"
  end

  create_table "custom_roles", force: :cascade do |t|
    t.string "name"
    t.string "description"
    t.bigint "account_id", null: false
    t.text "permissions", default: [], array: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_custom_roles_on_account_id"
  end

  create_table "dashboard_apps", force: :cascade do |t|
    t.string "title", null: false
    t.jsonb "content", default: []
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["account_id"], name: "index_dashboard_apps_on_account_id"
    t.index ["user_id"], name: "index_dashboard_apps_on_user_id"
  end

  create_table "data_import_errors", force: :cascade do |t|
    t.bigint "data_import_id", null: false
    t.bigint "data_import_item_id"
    t.string "source_object_type"
    t.string "source_object_id"
    t.string "error_code", null: false
    t.text "message"
    t.jsonb "details", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["data_import_id"], name: "index_data_import_errors_on_data_import_id"
    t.index ["data_import_item_id"], name: "index_data_import_errors_on_data_import_item_id"
    t.index ["source_object_type", "source_object_id"], name: "idx_data_import_errors_on_source"
  end

  create_table "data_import_items", force: :cascade do |t|
    t.bigint "data_import_id", null: false
    t.string "source_provider", null: false
    t.string "source_object_type", null: false
    t.string "source_object_id", null: false
    t.integer "status", default: 0, null: false
    t.string "chatwoot_record_type"
    t.bigint "chatwoot_record_id"
    t.integer "attempt_count", default: 0, null: false
    t.string "last_error_code"
    t.text "last_error_message"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["chatwoot_record_type", "chatwoot_record_id"], name: "idx_data_import_items_on_record"
    t.index ["data_import_id", "source_object_type", "source_object_id"], name: "idx_data_import_items_on_import_and_source", unique: true
    t.index ["data_import_id"], name: "index_data_import_items_on_data_import_id"
    t.index ["source_provider", "source_object_type", "source_object_id"], name: "idx_data_import_items_on_source"
  end

  create_table "data_import_mappings", force: :cascade do |t|
    t.integer "account_id", null: false
    t.bigint "data_import_id", null: false
    t.string "source_provider", null: false
    t.string "source_object_type", null: false
    t.string "source_object_id", null: false
    t.string "chatwoot_record_type", null: false
    t.bigint "chatwoot_record_id", null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "source_provider", "source_object_type", "source_object_id"], name: "idx_data_import_mappings_on_account_and_source", unique: true
    t.index ["chatwoot_record_type", "chatwoot_record_id"], name: "idx_data_import_mappings_on_record"
    t.index ["data_import_id"], name: "index_data_import_mappings_on_data_import_id"
  end

  create_table "data_imports", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "data_type", null: false
    t.integer "status", default: 0, null: false
    t.text "processing_errors"
    t.integer "total_records"
    t.integer "processed_records"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "name"
    t.string "source_type"
    t.string "source_provider"
    t.jsonb "import_types", default: [], null: false
    t.integer "initiated_by_id"
    t.text "access_token"
    t.jsonb "source_metadata", default: {}, null: false
    t.jsonb "stats", default: {}, null: false
    t.jsonb "cursor", default: {}, null: false
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "abandoned_at"
    t.datetime "last_error_at"
    t.index ["account_id"], name: "index_data_imports_on_account_id"
    t.index ["initiated_by_id"], name: "index_data_imports_on_initiated_by_id"
    t.index ["source_provider"], name: "index_data_imports_on_source_provider"
  end

  create_table "email_templates", force: :cascade do |t|
    t.string "name", null: false
    t.text "body", null: false
    t.integer "account_id"
    t.integer "template_type", default: 1
    t.integer "locale", default: 0, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "inbox_id"
    t.index ["account_id", "name", "template_type", "locale"], name: "index_email_templates_on_account_scope", unique: true, where: "((account_id IS NOT NULL) AND (inbox_id IS NULL))"
    t.index ["inbox_id", "name", "template_type", "locale"], name: "index_email_templates_on_inbox_scope", unique: true, where: "(inbox_id IS NOT NULL)"
    t.index ["inbox_id"], name: "index_email_templates_on_inbox_id"
    t.index ["name", "template_type", "locale"], name: "index_email_templates_on_installation_scope", unique: true, where: "((account_id IS NULL) AND (inbox_id IS NULL))"
  end

  create_table "folders", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "category_id", null: false
    t.string "name"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "inbox_assignment_policies", force: :cascade do |t|
    t.bigint "inbox_id", null: false
    t.bigint "assignment_policy_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["assignment_policy_id"], name: "index_inbox_assignment_policies_on_assignment_policy_id"
    t.index ["inbox_id"], name: "index_inbox_assignment_policies_on_inbox_id", unique: true
  end

  create_table "inbox_capacity_limits", force: :cascade do |t|
    t.bigint "agent_capacity_policy_id", null: false
    t.bigint "inbox_id", null: false
    t.integer "conversation_limit", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_capacity_policy_id", "inbox_id"], name: "idx_on_agent_capacity_policy_id_inbox_id_71c7ec4caf", unique: true
    t.index ["agent_capacity_policy_id"], name: "index_inbox_capacity_limits_on_agent_capacity_policy_id"
    t.index ["inbox_id"], name: "index_inbox_capacity_limits_on_inbox_id"
  end

  create_table "inbox_members", id: :serial, force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "inbox_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["inbox_id", "user_id"], name: "index_inbox_members_on_inbox_id_and_user_id", unique: true
    t.index ["inbox_id"], name: "index_inbox_members_on_inbox_id"
  end

  create_table "inboxes", id: :serial, force: :cascade do |t|
    t.integer "channel_id", null: false
    t.integer "account_id", null: false
    t.string "name", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "channel_type"
    t.boolean "enable_auto_assignment", default: true
    t.boolean "greeting_enabled", default: false
    t.string "greeting_message"
    t.string "email_address"
    t.boolean "working_hours_enabled", default: false
    t.string "out_of_office_message"
    t.string "timezone", default: "UTC"
    t.boolean "enable_email_collect", default: true
    t.boolean "csat_survey_enabled", default: false
    t.boolean "allow_messages_after_resolved", default: true
    t.jsonb "auto_assignment_config", default: {}
    t.boolean "lock_to_single_conversation", default: false, null: false
    t.bigint "portal_id"
    t.integer "sender_name_type", default: 0, null: false
    t.string "business_name"
    t.jsonb "csat_config", default: {}, null: false
    t.index ["account_id"], name: "index_inboxes_on_account_id"
    t.index ["channel_id", "channel_type"], name: "index_inboxes_on_channel_id_and_channel_type"
    t.index ["portal_id"], name: "index_inboxes_on_portal_id"
  end

  create_table "installation_configs", force: :cascade do |t|
    t.string "name", null: false
    t.jsonb "serialized_value", default: {}, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "locked", default: true, null: false
    t.index ["name", "created_at"], name: "index_installation_configs_on_name_and_created_at", unique: true
    t.index ["name"], name: "index_installation_configs_on_name", unique: true
  end

  create_table "integrations_hooks", force: :cascade do |t|
    t.integer "status", default: 1
    t.integer "inbox_id"
    t.integer "account_id"
    t.string "app_id"
    t.integer "hook_type", default: 0
    t.string "reference_id"
    t.string "access_token"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.jsonb "settings", default: {}
  end

  create_table "labels", force: :cascade do |t|
    t.string "title"
    t.text "description"
    t.string "color", default: "#1f93ff", null: false
    t.boolean "show_on_sidebar"
    t.bigint "account_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "position"
    t.index ["account_id"], name: "index_labels_on_account_id"
    t.index ["title", "account_id"], name: "index_labels_on_title_and_account_id", unique: true
  end

  create_table "leaves", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.date "start_date", null: false
    t.date "end_date", null: false
    t.integer "leave_type", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.text "reason"
    t.bigint "approved_by_id"
    t.datetime "approved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "status"], name: "index_leaves_on_account_id_and_status"
    t.index ["account_id"], name: "index_leaves_on_account_id"
    t.index ["approved_by_id"], name: "index_leaves_on_approved_by_id"
    t.index ["user_id"], name: "index_leaves_on_user_id"
  end

  create_table "macros", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "visibility", default: 0
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.jsonb "actions", default: {}, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["account_id"], name: "index_macros_on_account_id"
  end

  create_table "mentions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "account_id", null: false
    t.datetime "mentioned_at", precision: nil, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["account_id"], name: "index_mentions_on_account_id"
    t.index ["conversation_id"], name: "index_mentions_on_conversation_id"
    t.index ["user_id", "conversation_id"], name: "index_mentions_on_user_id_and_conversation_id", unique: true
    t.index ["user_id"], name: "index_mentions_on_user_id"
  end

  create_table "messages", id: :serial, force: :cascade do |t|
    t.text "content"
    t.integer "account_id", null: false
    t.integer "inbox_id", null: false
    t.integer "conversation_id", null: false
    t.integer "message_type", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "private", default: false, null: false
    t.integer "status", default: 0
    t.text "source_id"
    t.integer "content_type", default: 0, null: false
    t.json "content_attributes", default: {}
    t.string "sender_type"
    t.bigint "sender_id"
    t.jsonb "external_source_ids", default: {}
    t.jsonb "additional_attributes", default: {}
    t.text "processed_message_content"
    t.jsonb "sentiment", default: {}
    t.index "((additional_attributes -> 'campaign_id'::text))", name: "index_messages_on_additional_attributes_campaign_id", using: :gin
    t.index ["account_id", "content_type", "created_at"], name: "idx_messages_account_content_created"
    t.index ["account_id", "created_at", "message_type"], name: "index_messages_on_account_created_type"
    t.index ["account_id", "inbox_id"], name: "index_messages_on_account_id_and_inbox_id"
    t.index ["account_id"], name: "index_messages_on_account_id"
    t.index ["content"], name: "index_messages_on_content", opclass: :gin_trgm_ops, using: :gin
    t.index ["conversation_id", "account_id", "message_type", "created_at"], name: "index_messages_on_conversation_account_type_created"
    t.index ["conversation_id", "message_type", "created_at"], name: "index_messages_on_conversation_type_created"
    t.index ["conversation_id"], name: "index_messages_on_conversation_id"
    t.index ["created_at"], name: "index_messages_on_created_at"
    t.index ["inbox_id"], name: "index_messages_on_inbox_id"
    t.index ["sender_type", "sender_id", "created_at"], name: "index_messages_on_sender_and_created"
    t.index ["sender_type", "sender_id"], name: "index_messages_on_sender_type_and_sender_id"
    t.index ["source_id"], name: "index_messages_on_source_id"
  end

  create_table "notes", force: :cascade do |t|
    t.text "content", null: false
    t.bigint "account_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "user_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["account_id"], name: "index_notes_on_account_id"
    t.index ["contact_id"], name: "index_notes_on_contact_id"
    t.index ["user_id"], name: "index_notes_on_user_id"
  end

  create_table "notification_settings", force: :cascade do |t|
    t.integer "account_id"
    t.integer "user_id"
    t.integer "email_flags", default: 0, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "push_flags", default: 0, null: false
    t.index ["account_id", "user_id"], name: "by_account_user", unique: true
  end

  create_table "notification_subscriptions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "subscription_type", null: false
    t.jsonb "subscription_attributes", default: {}, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.text "identifier"
    t.index ["identifier"], name: "index_notification_subscriptions_on_identifier", unique: true
    t.index ["user_id"], name: "index_notification_subscriptions_on_user_id"
  end

  create_table "notifications", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.integer "notification_type", null: false
    t.string "primary_actor_type", null: false
    t.bigint "primary_actor_id", null: false
    t.string "secondary_actor_type"
    t.bigint "secondary_actor_id"
    t.datetime "read_at", precision: nil
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.datetime "snoozed_until"
    t.datetime "last_activity_at", default: -> { "CURRENT_TIMESTAMP" }
    t.jsonb "meta", default: {}
    t.index ["account_id"], name: "index_notifications_on_account_id"
    t.index ["last_activity_at"], name: "index_notifications_on_last_activity_at"
    t.index ["primary_actor_type", "primary_actor_id"], name: "uniq_primary_actor_per_account_notifications"
    t.index ["secondary_actor_type", "secondary_actor_id"], name: "uniq_secondary_actor_per_account_notifications"
    t.index ["user_id", "account_id", "snoozed_until", "read_at"], name: "idx_notifications_performance"
    t.index ["user_id"], name: "index_notifications_on_user_id"
  end

  create_table "otica_customers", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "contact_id"
    t.string "source", default: "savwin", null: false
    t.string "code", default: "", null: false
    t.string "name", default: "", null: false
    t.string "document", default: "", null: false
    t.string "phone"
    t.string "phone_status", default: "ok", null: false
    t.boolean "holder", default: true, null: false
    t.date "birthdate"
    t.string "sex", default: "", null: false
    t.string "neighborhood", default: "", null: false
    t.string "city", default: "", null: false
    t.string "state", default: "", null: false
    t.string "zip", default: "", null: false
    t.date "registered_on"
    t.string "registered_by", default: "", null: false
    t.date "last_purchase_on"
    t.decimal "last_purchase_value", precision: 12, scale: 2
    t.integer "purchases_count", default: 0, null: false
    t.decimal "total_spent", precision: 12, scale: 2, default: "0.0", null: false
    t.string "lens", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "document"], name: "index_otica_customers_on_account_id_and_document"
    t.index ["account_id", "last_purchase_on"], name: "index_otica_customers_on_account_id_and_last_purchase_on"
    t.index ["account_id", "source", "code"], name: "index_otica_customers_on_account_id_and_source_and_code", unique: true
    t.index ["account_id"], name: "index_otica_customers_on_account_id"
    t.index ["contact_id"], name: "index_otica_customers_on_contact_id"
  end

  create_table "otica_lab_orders", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "order_id", null: false
    t.bigint "order_item_id"
    t.bigint "supplier_id"
    t.string "status", default: "pendente", null: false
    t.datetime "sent_at"
    t.date "expected_on"
    t.datetime "received_at"
    t.decimal "cost", precision: 12, scale: 2, default: "0.0", null: false
    t.string "notes", default: ""
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "status"], name: "index_otica_lab_orders_on_account_id_and_status"
    t.index ["account_id"], name: "index_otica_lab_orders_on_account_id"
    t.index ["order_id"], name: "index_otica_lab_orders_on_order_id"
    t.index ["order_item_id"], name: "index_otica_lab_orders_on_order_item_id"
    t.index ["supplier_id"], name: "index_otica_lab_orders_on_supplier_id"
  end

  create_table "otica_order_items", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "order_id", null: false
    t.bigint "product_id"
    t.string "kind", default: "outro", null: false
    t.string "description", default: "", null: false
    t.integer "quantity", default: 1, null: false
    t.decimal "unit_price", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "discount", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "total", precision: 12, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_otica_order_items_on_account_id"
    t.index ["order_id"], name: "index_otica_order_items_on_order_id"
    t.index ["product_id"], name: "index_otica_order_items_on_product_id"
  end

  create_table "otica_orders", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "seller_id"
    t.bigint "prescription_id"
    t.bigint "second_pair_of_id"
    t.integer "number", null: false
    t.string "status", default: "aberta", null: false
    t.string "doctor_name", default: ""
    t.date "sold_on", null: false
    t.date "due_on"
    t.datetime "delivered_at"
    t.decimal "gross", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "discount", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "net", precision: 12, scale: 2, default: "0.0", null: false
    t.text "notes"
    t.integer "crm_contact_id"
    t.integer "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "ready_at"
    t.index ["account_id", "number"], name: "index_otica_orders_on_account_id_and_number", unique: true
    t.index ["account_id", "sold_on"], name: "index_otica_orders_on_account_id_and_sold_on"
    t.index ["account_id", "status"], name: "index_otica_orders_on_account_id_and_status"
    t.index ["account_id"], name: "index_otica_orders_on_account_id"
    t.index ["contact_id"], name: "index_otica_orders_on_contact_id"
    t.index ["prescription_id"], name: "index_otica_orders_on_prescription_id"
    t.index ["second_pair_of_id"], name: "index_otica_orders_on_second_pair_of_id"
    t.index ["seller_id"], name: "index_otica_orders_on_seller_id"
  end

  create_table "otica_payments", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "order_id", null: false
    t.string "method", default: "pix", null: false
    t.integer "installments", default: 1, null: false
    t.decimal "amount", precision: 12, scale: 2, default: "0.0", null: false
    t.date "paid_on"
    t.string "notes", default: ""
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_otica_payments_on_account_id"
    t.index ["order_id"], name: "index_otica_payments_on_order_id"
  end

  create_table "otica_prescriptions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "contact_id", null: false
    t.string "doctor_name", default: ""
    t.date "prescribed_on"
    t.date "valid_until"
    t.decimal "od_sphere", precision: 6, scale: 2
    t.decimal "od_cylinder", precision: 6, scale: 2
    t.integer "od_axis"
    t.decimal "od_addition", precision: 6, scale: 2
    t.decimal "od_dnp", precision: 6, scale: 2
    t.decimal "od_height", precision: 6, scale: 2
    t.decimal "oe_sphere", precision: 6, scale: 2
    t.decimal "oe_cylinder", precision: 6, scale: 2
    t.integer "oe_axis"
    t.decimal "oe_addition", precision: 6, scale: 2
    t.decimal "oe_dnp", precision: 6, scale: 2
    t.decimal "oe_height", precision: 6, scale: 2
    t.string "photo_url", default: ""
    t.string "notes", default: ""
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_otica_prescriptions_on_account_id"
    t.index ["contact_id"], name: "index_otica_prescriptions_on_contact_id"
  end

  create_table "otica_products", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "supplier_id"
    t.string "kind", default: "armacao", null: false
    t.string "name", default: "", null: false
    t.string "brand", default: ""
    t.string "line", default: ""
    t.string "model", default: ""
    t.string "color", default: ""
    t.string "size", default: ""
    t.string "sku", default: ""
    t.string "barcode", default: ""
    t.string "ncm", default: ""
    t.decimal "cost", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "list_price", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "promo_price", precision: 12, scale: 2
    t.date "promo_until"
    t.boolean "active", default: true, null: false
    t.integer "quantity", default: 0, null: false
    t.integer "min_quantity", default: 0, null: false
    t.string "lens_type", default: ""
    t.string "lens_material", default: ""
    t.string "lens_treatment", default: ""
    t.integer "lab_days", default: 0, null: false
    t.string "notes", default: ""
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "frame_shape", default: "", null: false
    t.string "frame_fit", default: "", null: false
    t.boolean "try_on", default: true, null: false
    t.string "visagismo_notes", default: "", null: false
    t.decimal "max_discount_pct", precision: 5, scale: 2, default: "0.0", null: false
    t.string "pitch", default: "", null: false
    t.index ["account_id", "barcode"], name: "index_otica_products_on_account_id_and_barcode"
    t.index ["account_id", "kind"], name: "index_otica_products_on_account_id_and_kind"
    t.index ["account_id", "sku"], name: "index_otica_products_on_account_id_and_sku"
    t.index ["account_id"], name: "index_otica_products_on_account_id"
    t.index ["supplier_id"], name: "index_otica_products_on_supplier_id"
  end

  create_table "otica_purchase_items", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "purchase_id", null: false
    t.bigint "product_id"
    t.string "description", default: "", null: false
    t.string "ean", default: ""
    t.string "ncm", default: ""
    t.string "code", default: ""
    t.integer "quantity", default: 1, null: false
    t.decimal "unit_cost", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "total", precision: 12, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_otica_purchase_items_on_account_id"
    t.index ["product_id"], name: "index_otica_purchase_items_on_product_id"
    t.index ["purchase_id"], name: "index_otica_purchase_items_on_purchase_id"
  end

  create_table "otica_purchases", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "supplier_id"
    t.string "status", default: "rascunho", null: false
    t.string "supplier_name", default: ""
    t.string "supplier_cnpj", default: ""
    t.string "number", default: ""
    t.string "series", default: ""
    t.string "access_key", default: ""
    t.date "issued_on"
    t.datetime "received_at"
    t.decimal "total", precision: 12, scale: 2, default: "0.0", null: false
    t.string "notes", default: ""
    t.integer "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "access_key"], name: "index_otica_purchases_on_account_id_and_access_key"
    t.index ["account_id", "status"], name: "index_otica_purchases_on_account_id_and_status"
    t.index ["account_id"], name: "index_otica_purchases_on_account_id"
    t.index ["supplier_id"], name: "index_otica_purchases_on_supplier_id"
  end

  create_table "otica_reports", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "title", default: "", null: false
    t.string "note", default: "", null: false
    t.integer "size_bytes", default: 0, null: false
    t.integer "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "created_at"], name: "index_otica_reports_on_account_id_and_created_at"
    t.index ["account_id"], name: "index_otica_reports_on_account_id"
  end

  create_table "otica_stock_moves", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "product_id", null: false
    t.string "kind", null: false
    t.string "origin", default: "manual", null: false
    t.integer "quantity", null: false
    t.integer "delta", null: false
    t.integer "balance_after", null: false
    t.decimal "unit_cost", precision: 12, scale: 2
    t.string "reference_type"
    t.bigint "reference_id"
    t.string "notes", default: ""
    t.integer "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "created_at"], name: "index_otica_stock_moves_on_account_id_and_created_at"
    t.index ["account_id", "product_id"], name: "index_otica_stock_moves_on_account_id_and_product_id"
    t.index ["account_id"], name: "index_otica_stock_moves_on_account_id"
    t.index ["product_id"], name: "index_otica_stock_moves_on_product_id"
    t.index ["reference_type", "reference_id"], name: "index_otica_stock_moves_on_reference_type_and_reference_id"
  end

  create_table "otica_suppliers", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "kind", default: "fornecedor", null: false
    t.string "phone", default: ""
    t.string "email", default: ""
    t.integer "lab_days", default: 0, null: false
    t.string "notes", default: ""
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "kind"], name: "index_otica_suppliers_on_account_id_and_kind"
    t.index ["account_id"], name: "index_otica_suppliers_on_account_id"
  end

  create_table "platform_app_permissibles", force: :cascade do |t|
    t.bigint "platform_app_id", null: false
    t.string "permissible_type", null: false
    t.bigint "permissible_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["permissible_type", "permissible_id"], name: "index_platform_app_permissibles_on_permissibles"
    t.index ["platform_app_id", "permissible_id", "permissible_type"], name: "unique_permissibles_index", unique: true
    t.index ["platform_app_id"], name: "index_platform_app_permissibles_on_platform_app_id"
  end

  create_table "platform_apps", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "platform_banners", force: :cascade do |t|
    t.text "banner_message", null: false
    t.integer "banner_type", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "portals", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "name", null: false
    t.string "slug", null: false
    t.string "custom_domain"
    t.string "color"
    t.string "homepage_link"
    t.string "page_title"
    t.text "header_text"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.jsonb "config", default: {"allowed_locales" => ["en"]}
    t.boolean "archived", default: false
    t.bigint "channel_web_widget_id"
    t.jsonb "ssl_settings", default: {}, null: false
    t.index ["channel_web_widget_id"], name: "index_portals_on_channel_web_widget_id"
    t.index ["custom_domain"], name: "index_portals_on_custom_domain", unique: true
    t.index ["slug"], name: "index_portals_on_slug", unique: true
  end

  create_table "portals_members", id: false, force: :cascade do |t|
    t.bigint "portal_id", null: false
    t.bigint "user_id", null: false
    t.index ["portal_id", "user_id"], name: "index_portals_members_on_portal_id_and_user_id", unique: true
    t.index ["portal_id"], name: "index_portals_members_on_portal_id"
    t.index ["user_id"], name: "index_portals_members_on_user_id"
  end

  create_table "related_categories", force: :cascade do |t|
    t.bigint "category_id"
    t.bigint "related_category_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["category_id", "related_category_id"], name: "index_related_categories_on_category_id_and_related_category_id", unique: true
    t.index ["related_category_id", "category_id"], name: "index_related_categories_on_related_category_id_and_category_id", unique: true
  end

  create_table "reporting_events", force: :cascade do |t|
    t.string "name"
    t.float "value"
    t.integer "account_id"
    t.integer "inbox_id"
    t.integer "user_id"
    t.integer "conversation_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.float "value_in_business_hours"
    t.datetime "event_start_time", precision: nil
    t.datetime "event_end_time", precision: nil
    t.index ["account_id", "name", "created_at"], name: "reporting_events__account_id__name__created_at"
    t.index ["account_id", "name", "inbox_id", "created_at"], name: "index_reporting_events_for_response_distribution"
    t.index ["account_id"], name: "index_reporting_events_on_account_id"
    t.index ["conversation_id"], name: "index_reporting_events_on_conversation_id"
    t.index ["created_at"], name: "index_reporting_events_on_created_at"
    t.index ["inbox_id"], name: "index_reporting_events_on_inbox_id"
    t.index ["name"], name: "index_reporting_events_on_name"
    t.index ["user_id"], name: "index_reporting_events_on_user_id"
  end

  create_table "reporting_events_rollups", force: :cascade do |t|
    t.integer "account_id", null: false
    t.date "date", null: false
    t.string "dimension_type", null: false
    t.bigint "dimension_id", null: false
    t.string "metric", null: false
    t.bigint "count", default: 0, null: false
    t.float "sum_value", default: 0.0, null: false
    t.float "sum_value_business_hours", default: 0.0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "date", "dimension_type", "dimension_id", "metric"], name: "index_rollup_unique_key", unique: true
    t.index ["account_id", "dimension_type", "date"], name: "index_rollup_summary"
    t.index ["account_id", "metric", "date"], name: "index_rollup_timeseries"
  end

  create_table "sla_events", force: :cascade do |t|
    t.bigint "applied_sla_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "account_id", null: false
    t.bigint "sla_policy_id", null: false
    t.bigint "inbox_id", null: false
    t.integer "event_type"
    t.jsonb "meta", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_sla_events_on_account_id"
    t.index ["applied_sla_id"], name: "index_sla_events_on_applied_sla_id"
    t.index ["conversation_id"], name: "index_sla_events_on_conversation_id"
    t.index ["inbox_id"], name: "index_sla_events_on_inbox_id"
    t.index ["sla_policy_id"], name: "index_sla_events_on_sla_policy_id"
  end

  create_table "sla_policies", force: :cascade do |t|
    t.string "name", null: false
    t.float "first_response_time_threshold"
    t.float "next_response_time_threshold"
    t.boolean "only_during_business_hours", default: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "description"
    t.float "resolution_time_threshold"
    t.index ["account_id"], name: "index_sla_policies_on_account_id"
  end

  create_table "taggings", id: :serial, force: :cascade do |t|
    t.integer "tag_id"
    t.string "taggable_type"
    t.integer "taggable_id"
    t.string "tagger_type"
    t.integer "tagger_id"
    t.string "context", limit: 128
    t.datetime "created_at", precision: nil
    t.index ["context"], name: "index_taggings_on_context"
    t.index ["tag_id", "taggable_id", "taggable_type", "context", "tagger_id", "tagger_type"], name: "taggings_idx", unique: true
    t.index ["tag_id"], name: "index_taggings_on_tag_id"
    t.index ["taggable_id", "taggable_type", "context"], name: "index_taggings_on_taggable_id_and_taggable_type_and_context"
    t.index ["taggable_id", "taggable_type", "tagger_id", "context"], name: "taggings_idy"
    t.index ["taggable_id"], name: "index_taggings_on_taggable_id"
    t.index ["taggable_type"], name: "index_taggings_on_taggable_type"
    t.index ["tagger_id", "tagger_type"], name: "index_taggings_on_tagger_id_and_tagger_type"
    t.index ["tagger_id"], name: "index_taggings_on_tagger_id"
  end

  create_table "tags", id: :serial, force: :cascade do |t|
    t.string "name"
    t.integer "taggings_count", default: 0
    t.index "lower((name)::text) gin_trgm_ops", name: "tags_name_trgm_idx", using: :gin
    t.index ["name"], name: "index_tags_on_name", unique: true
  end

  create_table "tasks", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "creator_id", null: false
    t.bigint "assignee_id"
    t.string "title", null: false
    t.text "description"
    t.string "task_type"
    t.integer "priority", default: 1, null: false
    t.integer "status", default: 0, null: false
    t.datetime "due_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "unit"
    t.string "phone"
    t.string "procedure"
    t.string "doctor"
    t.datetime "canceled_at"
    t.integer "rescheduled_count", default: 0, null: false
    t.string "attendance"
    t.string "surgery_indication"
    t.string "indicated_procedure"
    t.jsonb "comments", default: [], null: false
    t.string "modality"
    t.bigint "contact_id"
    t.datetime "archived_at"
    t.string "booking_kind"
    t.datetime "confirmed_at"
    t.datetime "declined_at"
    t.string "source"
    t.string "source_detail"
    t.string "external_ref"
    t.string "color"
    t.string "origin"
    t.bigint "canceled_by_id"
    t.string "cancel_reason"
    t.bigint "cevico_source_id"
    t.string "cevico_born_via"
    t.jsonb "charges", default: [], null: false
    t.boolean "particular", default: false, null: false
    t.index ["account_id", "external_ref"], name: "index_tasks_on_account_and_external_ref", unique: true, where: "(external_ref IS NOT NULL)"
    t.index ["account_id", "status"], name: "index_tasks_on_account_id_and_status"
    t.index ["account_id", "task_type", "created_at"], name: "index_tasks_on_account_type_created"
    t.index ["account_id", "task_type", "due_at"], name: "index_tasks_on_account_type_due"
    t.index ["account_id", "unit"], name: "index_tasks_on_account_id_and_unit"
    t.index ["account_id"], name: "index_tasks_on_account_id"
    t.index ["assignee_id"], name: "index_tasks_on_assignee_id"
    t.index ["canceled_by_id"], name: "index_tasks_on_canceled_by_id"
    t.index ["contact_id"], name: "index_tasks_on_contact_id"
    t.index ["creator_id"], name: "index_tasks_on_creator_id"
  end

  create_table "team_members", force: :cascade do |t|
    t.bigint "team_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["team_id", "user_id"], name: "index_team_members_on_team_id_and_user_id", unique: true
    t.index ["team_id"], name: "index_team_members_on_team_id"
    t.index ["user_id"], name: "index_team_members_on_user_id"
  end

  create_table "teams", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.boolean "allow_auto_assign", default: true
    t.bigint "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "icon", default: ""
    t.string "icon_color", default: ""
    t.index ["account_id"], name: "index_teams_on_account_id"
    t.index ["name", "account_id"], name: "index_teams_on_name_and_account_id", unique: true
  end

  create_table "user_sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "client_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.string "browser_name"
    t.string "browser_version"
    t.string "device_name"
    t.string "platform_name"
    t.string "platform_version"
    t.string "city"
    t.string "country"
    t.string "country_code"
    t.datetime "last_activity_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "client_id"], name: "index_user_sessions_on_user_id_and_client_id", unique: true
    t.index ["user_id"], name: "index_user_sessions_on_user_id"
  end

  create_table "users", id: :serial, force: :cascade do |t|
    t.string "provider", default: "email", null: false
    t.string "uid", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at", precision: nil
    t.datetime "remember_created_at", precision: nil
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at", precision: nil
    t.datetime "last_sign_in_at", precision: nil
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.string "confirmation_token"
    t.datetime "confirmed_at", precision: nil
    t.datetime "confirmation_sent_at", precision: nil
    t.string "unconfirmed_email"
    t.string "name", null: false
    t.string "display_name"
    t.string "email"
    t.json "tokens"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "pubsub_token"
    t.integer "availability", default: 0
    t.jsonb "ui_settings", default: {}
    t.jsonb "custom_attributes", default: {}
    t.string "type"
    t.text "message_signature"
    t.string "otp_secret"
    t.integer "consumed_timestep"
    t.boolean "otp_required_for_login", default: false, null: false
    t.text "otp_backup_codes"
    t.index ["email"], name: "index_users_on_email"
    t.index ["otp_required_for_login"], name: "index_users_on_otp_required_for_login"
    t.index ["otp_secret"], name: "index_users_on_otp_secret", unique: true
    t.index ["pubsub_token"], name: "index_users_on_pubsub_token", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["uid", "provider"], name: "index_users_on_uid_and_provider", unique: true
  end

  create_table "webhooks", force: :cascade do |t|
    t.integer "account_id"
    t.integer "inbox_id"
    t.text "url"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "webhook_type", default: 0
    t.jsonb "subscriptions", default: ["conversation_status_changed", "conversation_updated", "conversation_created", "contact_created", "contact_updated", "message_created", "message_updated", "webwidget_triggered"]
    t.string "name"
    t.string "secret"
    t.index ["account_id", "url"], name: "index_webhooks_on_account_id_and_url", unique: true
  end

  create_table "working_hours", force: :cascade do |t|
    t.bigint "inbox_id"
    t.bigint "account_id"
    t.integer "day_of_week", null: false
    t.boolean "closed_all_day", default: false
    t.integer "open_hour"
    t.integer "open_minutes"
    t.integer "close_hour"
    t.integer "close_minutes"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "open_all_day", default: false
    t.index ["account_id"], name: "index_working_hours_on_account_id"
    t.index ["inbox_id"], name: "index_working_hours_on_inbox_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "campaign_recipients", "accounts", on_delete: :cascade
  add_foreign_key "campaign_recipients", "campaigns", on_delete: :cascade
  add_foreign_key "campaign_recipients", "contacts", on_delete: :cascade
  add_foreign_key "campaign_recipients", "inboxes", on_delete: :cascade
  add_foreign_key "cevico_ad_creatives", "accounts", on_delete: :cascade
  add_foreign_key "cevico_ad_insights", "accounts", on_delete: :cascade
  add_foreign_key "cevico_call_campaign_contacts", "cevico_call_campaigns", column: "call_campaign_id", on_delete: :cascade
  add_foreign_key "cevico_call_campaign_contacts", "contacts", on_delete: :cascade
  add_foreign_key "cevico_call_campaigns", "accounts", on_delete: :cascade
  add_foreign_key "cevico_calls", "accounts", on_delete: :cascade
  add_foreign_key "cevico_calls", "contacts", on_delete: :nullify
  add_foreign_key "cevico_calls", "conversations", on_delete: :nullify
  add_foreign_key "cevico_calls", "inboxes", on_delete: :cascade
  add_foreign_key "cevico_calls", "users", on_delete: :nullify
  add_foreign_key "cevico_campaign_actions", "accounts", on_delete: :cascade
  add_foreign_key "cevico_campaign_days", "accounts", on_delete: :cascade
  add_foreign_key "cevico_content_items", "accounts"
  add_foreign_key "cevico_finance_entries", "accounts"
  add_foreign_key "cevico_goal_plans", "accounts"
  add_foreign_key "cevico_journey_messages", "accounts", on_delete: :cascade
  add_foreign_key "cevico_journey_sends", "accounts", on_delete: :cascade
  add_foreign_key "cevico_journey_sends", "cevico_journey_messages", column: "journey_message_id", on_delete: :cascade
  add_foreign_key "cevico_journey_sends", "contacts", on_delete: :cascade
  add_foreign_key "cevico_oftalmofacil_surgeries", "accounts"
  add_foreign_key "cevico_oftalmofacil_surgeries", "contacts", on_delete: :nullify
  add_foreign_key "cevico_page_refs", "accounts"
  add_foreign_key "cevico_page_refs", "cevico_pages"
  add_foreign_key "cevico_page_refs", "contacts", on_delete: :cascade
  add_foreign_key "cevico_page_traffic", "accounts"
  add_foreign_key "cevico_page_traffic", "cevico_pages"
  add_foreign_key "cevico_pages", "accounts"
  add_foreign_key "cevico_pages", "cevico_pages", column: "next_page_id"
  add_foreign_key "cevico_people_profiles", "accounts"
  add_foreign_key "cevico_people_profiles", "users"
  add_foreign_key "cevico_pillars", "accounts"
  add_foreign_key "cevico_short_links", "accounts"
  add_foreign_key "cevico_sources", "accounts"
  add_foreign_key "cevico_stock_items", "accounts"
  add_foreign_key "cevico_stock_orders", "accounts"
  add_foreign_key "cevico_stock_orders", "cevico_stock_items", column: "stock_item_id"
  add_foreign_key "cevico_strategies", "accounts"
  add_foreign_key "cevico_strategies", "cevico_pillars", column: "pillar_id"
  add_foreign_key "cevico_tools", "accounts"
  add_foreign_key "crm_agent_guidances", "accounts", on_delete: :cascade
  add_foreign_key "crm_ai_usages", "accounts"
  add_foreign_key "crm_automation_logs", "crm_automations", column: "automation_id"
  add_foreign_key "crm_automations", "crm_stages", column: "stage_id"
  add_foreign_key "crm_campaign_contacts", "contacts", on_delete: :cascade
  add_foreign_key "crm_campaign_contacts", "conversations"
  add_foreign_key "crm_campaign_contacts", "crm_campaigns", column: "campaign_id"
  add_foreign_key "crm_campaigns", "accounts"
  add_foreign_key "crm_campaigns", "inboxes"
  add_foreign_key "crm_campaigns", "users", column: "sender_id"
  add_foreign_key "crm_clinical_notes", "accounts"
  add_foreign_key "crm_clinical_notes", "contacts", on_delete: :cascade
  add_foreign_key "crm_clinical_notes", "tasks"
  add_foreign_key "crm_clinical_notes", "users", column: "author_id"
  add_foreign_key "crm_contacts", "contacts", on_delete: :cascade
  add_foreign_key "crm_contacts", "crm_pipelines", column: "pipeline_id"
  add_foreign_key "crm_contacts", "crm_stages", column: "stage_id"
  add_foreign_key "crm_contacts", "users", column: "assignee_id"
  add_foreign_key "crm_followup_bots", "accounts"
  add_foreign_key "crm_followup_bots", "crm_pipelines", column: "pipeline_id"
  add_foreign_key "crm_followup_bots", "crm_stages", column: "stage_id"
  add_foreign_key "crm_followup_bots", "inboxes"
  add_foreign_key "crm_followup_bots", "users", column: "sender_id"
  add_foreign_key "crm_form_responses", "accounts"
  add_foreign_key "crm_form_responses", "contacts", on_delete: :cascade
  add_foreign_key "crm_form_responses", "crm_forms"
  add_foreign_key "crm_forms", "accounts"
  add_foreign_key "crm_message_automations", "accounts"
  add_foreign_key "crm_message_automations", "crm_stages", column: "trigger_stage_id"
  add_foreign_key "crm_message_automations", "inboxes"
  add_foreign_key "crm_message_automations", "users", column: "sender_id"
  add_foreign_key "crm_pipelines", "accounts"
  add_foreign_key "crm_script_versions", "accounts", on_delete: :cascade
  add_foreign_key "crm_settings", "accounts"
  add_foreign_key "crm_stages", "crm_pipelines", column: "pipeline_id"
  add_foreign_key "crm_weekly_feedbacks", "accounts"
  add_foreign_key "crm_weekly_feedbacks", "users"
  add_foreign_key "crm_whatsapp_charges", "accounts"
  add_foreign_key "inboxes", "portals"
  add_foreign_key "otica_customers", "accounts"
  add_foreign_key "otica_lab_orders", "accounts"
  add_foreign_key "otica_lab_orders", "otica_order_items", column: "order_item_id", on_delete: :nullify
  add_foreign_key "otica_lab_orders", "otica_orders", column: "order_id", on_delete: :cascade
  add_foreign_key "otica_lab_orders", "otica_suppliers", column: "supplier_id", on_delete: :nullify
  add_foreign_key "otica_order_items", "accounts"
  add_foreign_key "otica_order_items", "otica_orders", column: "order_id", on_delete: :cascade
  add_foreign_key "otica_order_items", "otica_products", column: "product_id", on_delete: :nullify
  add_foreign_key "otica_orders", "accounts"
  add_foreign_key "otica_orders", "contacts", on_delete: :cascade
  add_foreign_key "otica_orders", "otica_orders", column: "second_pair_of_id", on_delete: :nullify
  add_foreign_key "otica_orders", "otica_prescriptions", column: "prescription_id", on_delete: :nullify
  add_foreign_key "otica_orders", "users", column: "seller_id", on_delete: :nullify
  add_foreign_key "otica_payments", "accounts"
  add_foreign_key "otica_payments", "otica_orders", column: "order_id", on_delete: :cascade
  add_foreign_key "otica_prescriptions", "accounts"
  add_foreign_key "otica_prescriptions", "contacts", on_delete: :cascade
  add_foreign_key "otica_products", "accounts"
  add_foreign_key "otica_products", "otica_suppliers", column: "supplier_id"
  add_foreign_key "otica_purchase_items", "accounts"
  add_foreign_key "otica_purchase_items", "otica_products", column: "product_id", on_delete: :nullify
  add_foreign_key "otica_purchase_items", "otica_purchases", column: "purchase_id", on_delete: :cascade
  add_foreign_key "otica_purchases", "accounts"
  add_foreign_key "otica_purchases", "otica_suppliers", column: "supplier_id", on_delete: :nullify
  add_foreign_key "otica_reports", "accounts"
  add_foreign_key "otica_stock_moves", "accounts"
  add_foreign_key "otica_stock_moves", "otica_products", column: "product_id", on_delete: :cascade
  add_foreign_key "otica_suppliers", "accounts"
  add_foreign_key "tasks", "accounts"
  add_foreign_key "tasks", "contacts", on_delete: :nullify
  add_foreign_key "tasks", "users", column: "assignee_id"
  add_foreign_key "tasks", "users", column: "canceled_by_id"
  add_foreign_key "tasks", "users", column: "creator_id"
  add_foreign_key "user_sessions", "users"
  create_trigger("accounts_after_insert_row_tr", :generated => true, :compatibility => 1).
      on("accounts").
      after(:insert).
      for_each(:row) do
    "execute format('create sequence IF NOT EXISTS conv_dpid_seq_%s', NEW.id);"
  end

  create_trigger("conversations_before_insert_row_tr", :generated => true, :compatibility => 1).
      on("conversations").
      before(:insert).
      for_each(:row) do
    "NEW.display_id := nextval('conv_dpid_seq_' || NEW.account_id);"
  end

  create_trigger("camp_dpid_before_insert", :generated => true, :compatibility => 1).
      on("accounts").
      name("camp_dpid_before_insert").
      after(:insert).
      for_each(:row) do
    "execute format('create sequence IF NOT EXISTS camp_dpid_seq_%s', NEW.id);"
  end

  create_trigger("campaigns_before_insert_row_tr", :generated => true, :compatibility => 1).
      on("campaigns").
      before(:insert).
      for_each(:row) do
    "NEW.display_id := nextval('camp_dpid_seq_' || NEW.account_id);"
  end

end
