-- XMZADD 20261211 在旧业务正文之上建立统一治理结构；此文件是审阅候选，不是迁移历史。
-- 前置：核对00只读清单并保存schema-only备份；不重跑001–004，不repair旧版本。
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';

-- 结构基线独立核验；结构吻合不证明旧迁移实际执行，不修改迁移历史。
DO $schema_baseline$ DECLARE v_expected jsonb; v_actual record; v_count integer;
BEGIN
  IF current_user <> 'postgres' THEN RAISE EXCEPTION 'XMZ_PLATFORM_MIGRATION_ROLE_REQUIRED'; END IF;
  FOR v_expected IN SELECT value FROM jsonb_array_elements($columns$[{"table_name":"ai_operation_logs","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"ai_operation_logs","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"ai_operation_logs","column_name":"provider_id","data_type":"uuid","not_null":false,"default_expression":null},{"table_name":"ai_operation_logs","column_name":"operation","data_type":"text","not_null":true,"default_expression":null},{"table_name":"ai_operation_logs","column_name":"model_used","data_type":"text","not_null":false,"default_expression":null},{"table_name":"ai_operation_logs","column_name":"input_tokens","data_type":"integer","not_null":false,"default_expression":null},{"table_name":"ai_operation_logs","column_name":"output_tokens","data_type":"integer","not_null":false,"default_expression":null},{"table_name":"ai_operation_logs","column_name":"prompt_text","data_type":"text","not_null":false,"default_expression":null},{"table_name":"ai_operation_logs","column_name":"response_text","data_type":"text","not_null":false,"default_expression":null},{"table_name":"ai_operation_logs","column_name":"status","data_type":"text","not_null":false,"default_expression":"'success'::text"},{"table_name":"ai_operation_logs","column_name":"error_message","data_type":"text","not_null":false,"default_expression":null},{"table_name":"ai_operation_logs","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"ai_providers","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"ai_providers","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"ai_providers","column_name":"provider_name","data_type":"text","not_null":true,"default_expression":null},{"table_name":"ai_providers","column_name":"provider_type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"ai_providers","column_name":"base_url","data_type":"text","not_null":true,"default_expression":null},{"table_name":"ai_providers","column_name":"api_key","data_type":"text","not_null":true,"default_expression":null},{"table_name":"ai_providers","column_name":"default_model","data_type":"text","not_null":false,"default_expression":null},{"table_name":"ai_providers","column_name":"is_enabled","data_type":"boolean","not_null":false,"default_expression":"true"},{"table_name":"ai_providers","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"ai_providers","column_name":"updated_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"ai_providers","column_name":"deleted_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null},{"table_name":"assistant_conversations","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"assistant_conversations","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"assistant_conversations","column_name":"title","data_type":"text","not_null":true,"default_expression":"'新的对话'::text"},{"table_name":"assistant_conversations","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"assistant_conversations","column_name":"updated_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"assistant_conversations","column_name":"deleted_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null},{"table_name":"assistant_messages","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"assistant_messages","column_name":"conversation_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"assistant_messages","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"assistant_messages","column_name":"role","data_type":"text","not_null":true,"default_expression":null},{"table_name":"assistant_messages","column_name":"content","data_type":"text","not_null":true,"default_expression":null},{"table_name":"assistant_messages","column_name":"attachments","data_type":"jsonb","not_null":true,"default_expression":"'[]'::jsonb"},{"table_name":"assistant_messages","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"files","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"files","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"files","column_name":"project_id","data_type":"uuid","not_null":false,"default_expression":null},{"table_name":"files","column_name":"file_name","data_type":"text","not_null":true,"default_expression":null},{"table_name":"files","column_name":"file_type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"files","column_name":"file_size","data_type":"bigint","not_null":false,"default_expression":null},{"table_name":"files","column_name":"storage_path","data_type":"text","not_null":true,"default_expression":null},{"table_name":"files","column_name":"remark","data_type":"text","not_null":false,"default_expression":null},{"table_name":"files","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"files","column_name":"updated_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"files","column_name":"deleted_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null},{"table_name":"ideas","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"ideas","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"ideas","column_name":"project_id","data_type":"uuid","not_null":false,"default_expression":null},{"table_name":"ideas","column_name":"title","data_type":"text","not_null":true,"default_expression":null},{"table_name":"ideas","column_name":"content","data_type":"text","not_null":false,"default_expression":null},{"table_name":"ideas","column_name":"category","data_type":"text","not_null":false,"default_expression":"'功能想法'::text"},{"table_name":"ideas","column_name":"status","data_type":"text","not_null":false,"default_expression":"'未整理'::text"},{"table_name":"ideas","column_name":"tags","data_type":"text[]","not_null":false,"default_expression":null},{"table_name":"ideas","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"ideas","column_name":"updated_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"ideas","column_name":"deleted_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null},{"table_name":"knowledge_documents","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"knowledge_documents","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"knowledge_documents","column_name":"project_id","data_type":"uuid","not_null":false,"default_expression":null},{"table_name":"knowledge_documents","column_name":"title","data_type":"text","not_null":true,"default_expression":null},{"table_name":"knowledge_documents","column_name":"content","data_type":"text","not_null":false,"default_expression":null},{"table_name":"knowledge_documents","column_name":"category","data_type":"text","not_null":false,"default_expression":null},{"table_name":"knowledge_documents","column_name":"tags","data_type":"text[]","not_null":false,"default_expression":null},{"table_name":"knowledge_documents","column_name":"source","data_type":"text","not_null":false,"default_expression":null},{"table_name":"knowledge_documents","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"knowledge_documents","column_name":"updated_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"knowledge_documents","column_name":"deleted_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null},{"table_name":"learning_code_attempts","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"learning_code_attempts","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"learning_code_attempts","column_name":"content_type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"learning_code_attempts","column_name":"content_slug","data_type":"text","not_null":true,"default_expression":null},{"table_name":"learning_code_attempts","column_name":"code","data_type":"text","not_null":true,"default_expression":null},{"table_name":"learning_code_attempts","column_name":"output","data_type":"text","not_null":true,"default_expression":"''::text"},{"table_name":"learning_code_attempts","column_name":"passed","data_type":"boolean","not_null":true,"default_expression":"false"},{"table_name":"learning_code_attempts","column_name":"created_at","data_type":"timestamp with time zone","not_null":true,"default_expression":"now()"},{"table_name":"learning_notes","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"learning_notes","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"learning_notes","column_name":"target_type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"learning_notes","column_name":"target_slug","data_type":"text","not_null":true,"default_expression":null},{"table_name":"learning_notes","column_name":"content","data_type":"text","not_null":true,"default_expression":"''::text"},{"table_name":"learning_notes","column_name":"created_at","data_type":"timestamp with time zone","not_null":true,"default_expression":"now()"},{"table_name":"learning_notes","column_name":"updated_at","data_type":"timestamp with time zone","not_null":true,"default_expression":"now()"},{"table_name":"learning_progress","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"learning_progress","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"learning_progress","column_name":"content_type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"learning_progress","column_name":"content_slug","data_type":"text","not_null":true,"default_expression":null},{"table_name":"learning_progress","column_name":"status","data_type":"text","not_null":true,"default_expression":"'in_progress'::text"},{"table_name":"learning_progress","column_name":"score","data_type":"numeric(5,2)","not_null":false,"default_expression":null},{"table_name":"learning_progress","column_name":"attempt_count","data_type":"integer","not_null":true,"default_expression":"0"},{"table_name":"learning_progress","column_name":"completed_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null},{"table_name":"learning_progress","column_name":"created_at","data_type":"timestamp with time zone","not_null":true,"default_expression":"now()"},{"table_name":"learning_progress","column_name":"updated_at","data_type":"timestamp with time zone","not_null":true,"default_expression":"now()"},{"table_name":"learning_project_evidence","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"learning_project_evidence","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"learning_project_evidence","column_name":"project_slug","data_type":"text","not_null":true,"default_expression":null},{"table_name":"learning_project_evidence","column_name":"evidence_type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"learning_project_evidence","column_name":"title","data_type":"text","not_null":true,"default_expression":null},{"table_name":"learning_project_evidence","column_name":"url","data_type":"text","not_null":false,"default_expression":null},{"table_name":"learning_project_evidence","column_name":"notes","data_type":"text","not_null":true,"default_expression":"''::text"},{"table_name":"learning_project_evidence","column_name":"status","data_type":"text","not_null":true,"default_expression":"'draft'::text"},{"table_name":"learning_project_evidence","column_name":"created_at","data_type":"timestamp with time zone","not_null":true,"default_expression":"now()"},{"table_name":"learning_project_evidence","column_name":"updated_at","data_type":"timestamp with time zone","not_null":true,"default_expression":"now()"},{"table_name":"learning_project_reviews","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"learning_project_reviews","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"learning_project_reviews","column_name":"reviewer_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"learning_project_reviews","column_name":"project_slug","data_type":"text","not_null":true,"default_expression":null},{"table_name":"learning_project_reviews","column_name":"reviewer_name","data_type":"text","not_null":true,"default_expression":"''::text"},{"table_name":"learning_project_reviews","column_name":"checklist","data_type":"jsonb","not_null":true,"default_expression":"'[]'::jsonb"},{"table_name":"learning_project_reviews","column_name":"decision","data_type":"text","not_null":true,"default_expression":"'draft'::text"},{"table_name":"learning_project_reviews","column_name":"review_notes","data_type":"text","not_null":true,"default_expression":"''::text"},{"table_name":"learning_project_reviews","column_name":"created_at","data_type":"timestamp with time zone","not_null":true,"default_expression":"now()"},{"table_name":"learning_project_reviews","column_name":"updated_at","data_type":"timestamp with time zone","not_null":true,"default_expression":"now()"},{"table_name":"process_diagrams","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"process_diagrams","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"process_diagrams","column_name":"project_id","data_type":"uuid","not_null":false,"default_expression":null},{"table_name":"process_diagrams","column_name":"title","data_type":"text","not_null":true,"default_expression":null},{"table_name":"process_diagrams","column_name":"description","data_type":"text","not_null":false,"default_expression":null},{"table_name":"process_diagrams","column_name":"mermaid_content","data_type":"text","not_null":true,"default_expression":null},{"table_name":"process_diagrams","column_name":"process_type","data_type":"text","not_null":false,"default_expression":null},{"table_name":"process_diagrams","column_name":"tags","data_type":"text[]","not_null":false,"default_expression":null},{"table_name":"process_diagrams","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"process_diagrams","column_name":"updated_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"process_diagrams","column_name":"deleted_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null},{"table_name":"projects","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"projects","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"projects","column_name":"name","data_type":"text","not_null":false,"default_expression":null},{"table_name":"projects","column_name":"code","data_type":"text","not_null":false,"default_expression":null},{"table_name":"projects","column_name":"description","data_type":"text","not_null":false,"default_expression":null},{"table_name":"projects","column_name":"tech_stack","data_type":"text[]","not_null":false,"default_expression":null},{"table_name":"projects","column_name":"project_type","data_type":"text","not_null":false,"default_expression":null},{"table_name":"projects","column_name":"status","data_type":"text","not_null":false,"default_expression":"'active'::text"},{"table_name":"projects","column_name":"git_url","data_type":"text","not_null":false,"default_expression":null},{"table_name":"projects","column_name":"local_path","data_type":"text","not_null":false,"default_expression":null},{"table_name":"projects","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"projects","column_name":"updated_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"projects","column_name":"deleted_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null},{"table_name":"prompt_templates","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"prompt_templates","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"prompt_templates","column_name":"project_id","data_type":"uuid","not_null":false,"default_expression":null},{"table_name":"prompt_templates","column_name":"title","data_type":"text","not_null":true,"default_expression":null},{"table_name":"prompt_templates","column_name":"content","data_type":"text","not_null":true,"default_expression":null},{"table_name":"prompt_templates","column_name":"model_scope","data_type":"text","not_null":false,"default_expression":null},{"table_name":"prompt_templates","column_name":"scene","data_type":"text","not_null":false,"default_expression":null},{"table_name":"prompt_templates","column_name":"version","data_type":"text","not_null":false,"default_expression":"'1.0'::text"},{"table_name":"prompt_templates","column_name":"rating","data_type":"integer","not_null":false,"default_expression":"0"},{"table_name":"prompt_templates","column_name":"tags","data_type":"text[]","not_null":false,"default_expression":null},{"table_name":"prompt_templates","column_name":"is_favorite","data_type":"boolean","not_null":false,"default_expression":"false"},{"table_name":"prompt_templates","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"prompt_templates","column_name":"updated_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"prompt_templates","column_name":"deleted_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null},{"table_name":"relation_links","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"relation_links","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"relation_links","column_name":"source_type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"relation_links","column_name":"source_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"relation_links","column_name":"target_type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"relation_links","column_name":"target_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"relation_links","column_name":"relation_type","data_type":"text","not_null":false,"default_expression":null},{"table_name":"relation_links","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"report_histories","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"report_histories","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"report_histories","column_name":"template_id","data_type":"uuid","not_null":false,"default_expression":null},{"table_name":"report_histories","column_name":"title","data_type":"text","not_null":true,"default_expression":null},{"table_name":"report_histories","column_name":"type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"report_histories","column_name":"date_range","data_type":"text","not_null":false,"default_expression":null},{"table_name":"report_histories","column_name":"content","data_type":"text","not_null":true,"default_expression":null},{"table_name":"report_histories","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"report_templates","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"report_templates","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"report_templates","column_name":"name","data_type":"text","not_null":true,"default_expression":null},{"table_name":"report_templates","column_name":"type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"report_templates","column_name":"content","data_type":"text","not_null":true,"default_expression":null},{"table_name":"report_templates","column_name":"is_default","data_type":"boolean","not_null":false,"default_expression":"false"},{"table_name":"report_templates","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"report_templates","column_name":"updated_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"report_templates","column_name":"deleted_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null},{"table_name":"smart_reminders","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"smart_reminders","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"smart_reminders","column_name":"reminder_type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"smart_reminders","column_name":"title","data_type":"text","not_null":true,"default_expression":null},{"table_name":"smart_reminders","column_name":"description","data_type":"text","not_null":false,"default_expression":null},{"table_name":"smart_reminders","column_name":"source_type","data_type":"text","not_null":false,"default_expression":null},{"table_name":"smart_reminders","column_name":"source_id","data_type":"uuid","not_null":false,"default_expression":null},{"table_name":"smart_reminders","column_name":"project_id","data_type":"uuid","not_null":false,"default_expression":null},{"table_name":"smart_reminders","column_name":"is_dismissed","data_type":"boolean","not_null":false,"default_expression":"false"},{"table_name":"smart_reminders","column_name":"dismissed_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null},{"table_name":"smart_reminders","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"tool_operation_logs","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"tool_operation_logs","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"tool_operation_logs","column_name":"tool_type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"tool_operation_logs","column_name":"input_file_id","data_type":"uuid","not_null":false,"default_expression":null},{"table_name":"tool_operation_logs","column_name":"input_text","data_type":"text","not_null":false,"default_expression":null},{"table_name":"tool_operation_logs","column_name":"output_text","data_type":"text","not_null":false,"default_expression":null},{"table_name":"tool_operation_logs","column_name":"status","data_type":"text","not_null":false,"default_expression":"'success'::text"},{"table_name":"tool_operation_logs","column_name":"error_message","data_type":"text","not_null":false,"default_expression":null},{"table_name":"tool_operation_logs","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"user_profiles","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"user_profiles","column_name":"display_name","data_type":"text","not_null":false,"default_expression":null},{"table_name":"user_profiles","column_name":"avatar_url","data_type":"text","not_null":false,"default_expression":null},{"table_name":"user_profiles","column_name":"bio","data_type":"text","not_null":false,"default_expression":null},{"table_name":"user_profiles","column_name":"department","data_type":"text","not_null":false,"default_expression":null},{"table_name":"user_profiles","column_name":"role_title","data_type":"text","not_null":false,"default_expression":null},{"table_name":"user_profiles","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"user_profiles","column_name":"updated_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"work_plans","column_name":"id","data_type":"uuid","not_null":true,"default_expression":"gen_random_uuid()"},{"table_name":"work_plans","column_name":"user_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"work_plans","column_name":"project_id","data_type":"uuid","not_null":true,"default_expression":null},{"table_name":"work_plans","column_name":"type","data_type":"text","not_null":true,"default_expression":null},{"table_name":"work_plans","column_name":"title","data_type":"text","not_null":true,"default_expression":null},{"table_name":"work_plans","column_name":"description","data_type":"text","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"priority","data_type":"text","not_null":false,"default_expression":"'medium'::text"},{"table_name":"work_plans","column_name":"status","data_type":"text","not_null":true,"default_expression":null},{"table_name":"work_plans","column_name":"progress","data_type":"integer","not_null":false,"default_expression":"0"},{"table_name":"work_plans","column_name":"start_date","data_type":"date","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"due_date","data_type":"date","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"completed_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"source_person","data_type":"text","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"source_department","data_type":"text","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"requirement_background","data_type":"text","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"acceptance_criteria","data_type":"text","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"bug_severity","data_type":"text","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"bug_symptom","data_type":"text","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"bug_error_message","data_type":"text","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"bug_reason","data_type":"text","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"bug_solution","data_type":"text","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"review_summary","data_type":"text","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"tags","data_type":"text[]","not_null":false,"default_expression":null},{"table_name":"work_plans","column_name":"created_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"work_plans","column_name":"updated_at","data_type":"timestamp with time zone","not_null":false,"default_expression":"now()"},{"table_name":"work_plans","column_name":"deleted_at","data_type":"timestamp with time zone","not_null":false,"default_expression":null}]$columns$::jsonb) LOOP
    SELECT format_type(a.atttypid,a.atttypmod) AS data_type,a.attnotnull AS not_null,pg_get_expr(d.adbin,d.adrelid) AS default_expression INTO v_actual
    FROM pg_catalog.pg_attribute a JOIN pg_catalog.pg_class c ON c.oid = a.attrelid JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace LEFT JOIN pg_catalog.pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
    WHERE n.nspname = 'public' AND c.relname = v_expected->>'table_name' AND a.attname = v_expected->>'column_name' AND a.attnum > 0 AND NOT a.attisdropped AND c.relrowsecurity;
    IF NOT FOUND OR v_actual.data_type IS DISTINCT FROM v_expected->>'data_type' OR v_actual.not_null IS DISTINCT FROM (v_expected->>'not_null')::boolean OR v_actual.default_expression IS DISTINCT FROM v_expected->>'default_expression' THEN RAISE EXCEPTION 'XMZ_SCHEMA_BASELINE_DRIFT: %.%',v_expected->>'table_name',v_expected->>'column_name'; END IF;
  END LOOP;
END $schema_baseline$;

-- 已存在的同名角色必须人工核验，避免将发布能力接到不明成员关系。
DO $guard$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'xmz_asset_publisher') THEN
    RAISE EXCEPTION 'XMZ_ROLE_ALREADY_EXISTS';
  END IF;
END $guard$;
CREATE ROLE xmz_asset_publisher NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOBYPASSRLS;
-- 仅平台迁移账号保留所有权维护能力，不向Auth/API角色授予成员关系。
GRANT xmz_asset_publisher TO postgres WITH INHERIT TRUE, SET TRUE;
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA private TO authenticated, xmz_asset_publisher;
GRANT USAGE ON SCHEMA public, auth TO xmz_asset_publisher;
-- 不向authenticator、authenticated、anon或工具授予发布角色成员关系或SET ROLE。
CREATE TABLE private.integration_clients (
  client_id uuid PRIMARY KEY DEFAULT gen_random_uuid(), -- 工具实例的不可变审计代号
  owner_user_id uuid NOT NULL REFERENCES auth.users(id), -- 被代理资产所属人
  actor_user_id uuid NOT NULL UNIQUE REFERENCES auth.users(id), -- 独立普通Auth执行主体
  platform text NOT NULL CHECK (platform IN ('codex_a','codex_b','workbuddy','x')), -- 已批准工具类别
  label text NOT NULL CHECK (btrim(label) <> ''), -- 脱敏用途说明
  scopes text[] NOT NULL CHECK (cardinality(scopes) > 0 AND scopes <@ ARRAY['knowledge:read','knowledge:submit','knowledge:feedback']::text[] AND array_position(scopes,NULL) IS NULL), -- 三项最小能力
  status text NOT NULL DEFAULT 'disabled' CHECK (status IN ('active','disabled','revoked')), -- 未启用即不授权
  expires_at timestamptz, -- 过期立即拒绝，空值仍检查状态
  created_by_user_id uuid NOT NULL REFERENCES auth.users(id), -- 实际登记人
  created_at timestamptz NOT NULL DEFAULT now(), -- 登记时间
  revoked_at timestamptz, -- 撤销保留墓碑
  CHECK (owner_user_id <> actor_user_id),
  CHECK ((status = 'revoked') = (revoked_at IS NOT NULL))
);
CREATE INDEX integration_clients_owner_status_idx ON private.integration_clients(owner_user_id,status);
ALTER TABLE private.integration_clients ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.integration_clients FROM PUBLIC, anon, authenticated, xmz_asset_publisher;
-- XMZADD 20261211 将已登记及服务器标记的执行主体永久识别为工具，撤销后不回退人类。
CREATE FUNCTION private.is_tool_actor() RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $fn$
  SELECT EXISTS (SELECT 1 FROM private.integration_clients c WHERE c.actor_user_id = auth.uid())
    OR EXISTS (SELECT 1 FROM auth.users u WHERE u.id = auth.uid() AND u.raw_app_meta_data ->> 'xmz_actor_class' = 'tool');
$fn$;
REVOKE ALL ON FUNCTION private.is_tool_actor() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.is_tool_actor() TO authenticated, xmz_asset_publisher;
COMMENT ON FUNCTION private.is_tool_actor() IS 'XMZADD 20261211 撤销工具仍按工具身份隔离，不信任user_metadata。';
-- XMZADD 20261211 为结构化获准字段提供统一对象白名单校验。
CREATE FUNCTION private.json_keys_allowed(p_value jsonb, p_keys text[]) RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path = '' AS $fn$
  SELECT CASE WHEN jsonb_typeof(p_value) IS DISTINCT FROM 'object' OR p_keys IS NULL THEN false ELSE NOT EXISTS (SELECT 1 FROM jsonb_object_keys(p_value) k WHERE NOT k = ANY(p_keys)) END;
$fn$;
REVOKE ALL ON FUNCTION private.json_keys_allowed(jsonb,text[]) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.json_keys_allowed(jsonb,text[]) TO authenticated, xmz_asset_publisher;
COMMENT ON FUNCTION private.json_keys_allowed(jsonb,text[]) IS 'XMZADD 20261211 拒绝未批准的结构化载荷键。';
-- XMZADD 20261211 保证包级计数仅记录非负整数，避免以字符串掩盖数量缺口。
CREATE FUNCTION private.valid_counts(p_value jsonb) RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path = '' AS $fn$
DECLARE v_value jsonb;
BEGIN
  IF jsonb_typeof(p_value) IS DISTINCT FROM 'object' THEN RETURN false; END IF;
  FOR v_value IN SELECT value FROM jsonb_each(p_value) LOOP
    IF jsonb_typeof(v_value) <> 'number' OR v_value::text !~ '^(0|[1-9][0-9]*)$' THEN RETURN false; END IF;
  END LOOP;
  RETURN true;
END $fn$;
REVOKE ALL ON FUNCTION private.valid_counts(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.valid_counts(jsonb) TO authenticated, xmz_asset_publisher;
COMMENT ON FUNCTION private.valid_counts(jsonb) IS 'XMZADD 20261211 校验获准发布清单分项计数。';
-- XMZADD 20261211 校验已批准的细分类、适用范围与辅助说明，禁止在details复制正文或执行配置。
CREATE FUNCTION private.valid_asset_shape(p_kind text, p_subtype text, p_scope jsonb, p_details jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path = '' AS $fn$
  SELECT (p_subtype IS NULL OR CASE p_kind
    WHEN 'knowledge' THEN p_subtype = ANY(ARRAY['achievement','development_experience','bug_experience','tip','summary','failure_case','shared_method','standard','mcp','skill','agent','open_source_research','technical_knowledge'])
    WHEN 'work_plan' THEN p_subtype = ANY(ARRAY['requirement','bug','custom'])
    ELSE p_subtype = p_kind END)
    AND private.json_keys_allowed(p_scope,ARRAY['environment','software','software_version','system','module','platform','valid_from','valid_until','limitations'])
    AND private.json_keys_allowed(p_details,ARRAY['purpose','prerequisites','limitations','official_url','license','tool_version','protocol','interfaces','canonical_asset_id']);
$fn$;
REVOKE ALL ON FUNCTION private.valid_asset_shape(text,text,jsonb,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.valid_asset_shape(text,text,jsonb,jsonb) TO authenticated, xmz_asset_publisher;
COMMENT ON FUNCTION private.valid_asset_shape(text,text,jsonb,jsonb) IS 'XMZADD 20261211 校验治理元数据词表和获准键。';
-- 原业务UUID保持不变；只补owner组合键，不改变原状态、正文或软删除值。
ALTER TABLE public.projects ADD CONSTRAINT projects_owner_id_uq UNIQUE (user_id,id);
ALTER TABLE public.work_plans ADD CONSTRAINT work_plans_owner_id_uq UNIQUE (user_id,id);
ALTER TABLE public.knowledge_documents ADD CONSTRAINT knowledge_documents_owner_id_uq UNIQUE (user_id,id);
ALTER TABLE public.prompt_templates ADD CONSTRAINT prompt_templates_owner_id_uq UNIQUE (user_id,id);
ALTER TABLE public.files ADD CONSTRAINT files_owner_id_uq UNIQUE (user_id,id);
ALTER TABLE public.process_diagrams ADD CONSTRAINT process_diagrams_owner_id_uq UNIQUE (user_id,id);
ALTER TABLE public.report_histories ADD CONSTRAINT report_histories_owner_id_uq UNIQUE (user_id,id);
ALTER TABLE public.relation_links ADD CONSTRAINT relation_links_owner_id_uq UNIQUE (user_id,id);
ALTER TABLE public.work_plans ADD COLUMN record_context text NOT NULL DEFAULT 'legacy_unknown' CHECK (record_context IN ('current','historical','legacy_unknown')), ADD COLUMN source_status text, ADD COLUMN status_quality text NOT NULL DEFAULT 'legacy_unassessed' CHECK (status_quality IN ('recognized','unmapped','legacy_unassessed'));
COMMENT ON COLUMN public.work_plans.record_context IS 'XMZADD 20261211 历史及未知工作项不得进入当前提醒和成果统计。';
COMMENT ON COLUMN public.work_plans.source_status IS 'XMZADD 20261211 获准保留的原始业务状态，不含来源定位。';
COMMENT ON COLUMN public.work_plans.status_quality IS 'XMZADD 20261211 区分已识别状态和历史待确认状态。';
-- NOT VALID只延期旧行扫描；新写入仍立即校验，异常只能列清单不得造项目。
ALTER TABLE public.work_plans ADD CONSTRAINT work_plans_owner_project_fk FOREIGN KEY (user_id,project_id) REFERENCES public.projects(user_id,id) ON DELETE NO ACTION NOT VALID;
ALTER TABLE public.knowledge_documents ADD CONSTRAINT knowledge_documents_owner_project_fk FOREIGN KEY (user_id,project_id) REFERENCES public.projects(user_id,id) ON DELETE NO ACTION NOT VALID;
ALTER TABLE public.prompt_templates ADD CONSTRAINT prompt_templates_owner_project_fk FOREIGN KEY (user_id,project_id) REFERENCES public.projects(user_id,id) ON DELETE NO ACTION NOT VALID;
ALTER TABLE public.files ADD CONSTRAINT files_owner_project_fk FOREIGN KEY (user_id,project_id) REFERENCES public.projects(user_id,id) ON DELETE NO ACTION NOT VALID;
ALTER TABLE public.process_diagrams ADD CONSTRAINT process_diagrams_owner_project_fk FOREIGN KEY (user_id,project_id) REFERENCES public.projects(user_id,id) ON DELETE NO ACTION NOT VALID;
ALTER TABLE public.report_histories ADD COLUMN project_id uuid, ADD COLUMN period_start timestamptz, ADD COLUMN period_end timestamptz, ADD COLUMN timezone text, ADD COLUMN data_cutoff_at timestamptz, ADD COLUMN coverage jsonb NOT NULL DEFAULT '{}'::jsonb, ADD CONSTRAINT report_histories_period_ck CHECK ((period_start IS NULL AND period_end IS NULL) OR (period_start IS NOT NULL AND period_end IS NOT NULL AND period_end > period_start)), ADD CONSTRAINT report_histories_coverage_ck CHECK (jsonb_typeof(coverage) = 'object'), ADD CONSTRAINT report_histories_owner_project_fk FOREIGN KEY (user_id,project_id) REFERENCES public.projects(user_id,id) NOT VALID;
-- 模板不改变字段；使用独立唯一索引支持报告同owner外键。
CREATE UNIQUE INDEX report_templates_owner_id_uq ON public.report_templates(user_id,id);
ALTER TABLE public.report_histories ADD CONSTRAINT report_histories_owner_template_fk FOREIGN KEY (user_id,template_id) REFERENCES public.report_templates(user_id,id) NOT VALID;
ALTER TABLE public.relation_links ADD COLUMN source_asset_id uuid, ADD COLUMN target_asset_id uuid, ADD COLUMN target_source_id uuid, ADD COLUMN governance_state text NOT NULL DEFAULT 'legacy_unassessed' CHECK (governance_state IN ('legacy_unassessed','governed','quarantined')), ADD COLUMN revoked_at timestamptz;
-- 旧关系保持原样；只有governed端点受新类型协议约束。
ALTER TABLE public.relation_links ADD CONSTRAINT relation_links_typed_endpoint_ck CHECK (governance_state <> 'governed' OR (source_asset_id IS NOT NULL AND num_nonnulls(target_asset_id,target_source_id) = 1 AND nullif(btrim(relation_type),'') IS NOT NULL AND source_type = 'asset_registry' AND source_id = source_asset_id AND ((target_asset_id IS NOT NULL AND target_type = 'asset_registry' AND target_id = target_asset_id) OR (target_source_id IS NOT NULL AND target_type = 'asset_source_catalog' AND target_id = target_source_id))));
CREATE INDEX work_plans_current_business_idx ON public.work_plans(user_id,record_context,status_quality,status,due_date) WHERE deleted_at IS NULL;
CREATE INDEX work_plans_history_idx ON public.work_plans(user_id,record_context,project_id,created_at DESC) WHERE deleted_at IS NULL;
CREATE INDEX knowledge_owner_project_updated_idx ON public.knowledge_documents(user_id,project_id,updated_at DESC) WHERE deleted_at IS NULL;
CREATE INDEX reports_owner_period_idx ON public.report_histories(user_id,project_id,period_start DESC);
-- XMZADD 20261211 asset_registry仅保存统一治理记录，正文仍归原业务表。
CREATE TABLE public.asset_registry (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), -- 治理记录不可变主键
  user_id uuid NOT NULL REFERENCES auth.users(id), -- 业务资产所属人，与执行主体分离
  entity_kind text NOT NULL CHECK (entity_kind IN ('project','work_plan','knowledge','prompt','file','diagram','report')), -- 原业务实体类别
  subtype text, -- 获准细分类
  project_id uuid, -- 七类业务实体端点，恰好一项
  work_plan_id uuid, -- 七类业务实体端点，恰好一项
  knowledge_document_id uuid, -- 七类业务实体端点，恰好一项
  prompt_template_id uuid, -- 七类业务实体端点，恰好一项
  file_id uuid, -- 七类业务实体端点，恰好一项
  process_diagram_id uuid, -- 七类业务实体端点，恰好一项
  report_history_id uuid, -- 七类业务实体端点，恰好一项
  review_state text NOT NULL DEFAULT 'legacy_unassessed' CHECK (review_state IN ('legacy_unassessed','pending','in_review','approved','rejected')), -- 注册不自动获得审核通过
  publication_state text NOT NULL DEFAULT 'legacy_unassessed' CHECK (publication_state IN ('legacy_unassessed','pending','published','archived')), -- 正式公开必须存在审核版本
  verification_state text NOT NULL DEFAULT 'unverified' CHECK (verification_state IN ('unverified','verified_scope','contradicted','stale')), -- 验证仅在明确范围内成立
  scope jsonb NOT NULL DEFAULT '{}'::jsonb, -- 获准环境和软件版本
  details jsonb NOT NULL DEFAULT '{}'::jsonb, -- 获准结构化辅助说明，禁止第二正文
  revision bigint NOT NULL DEFAULT 0 CHECK (revision >= 0), -- 零版本只表示未发布纳管基线
  content_hash text CHECK (content_hash ~ '^[0-9a-f]{64}$'), -- 正式快照SHA256，不是原始来源指纹
  origin_context text NOT NULL DEFAULT 'legacy_unknown' CHECK (origin_context IN ('current','historical','legacy_unknown')), -- 历史上下文，不猜测当前状态
  event_at timestamptz, -- 业务发生时点，未知保持空
  published_at timestamptz, -- 最近获准发布时点
  archived_at timestamptz, -- 归档墓碑时点
  created_at timestamptz NOT NULL DEFAULT now(), -- 首次纳管时点
  updated_at timestamptz NOT NULL DEFAULT now() -- 治理最近变更时点
  ,UNIQUE (user_id,id)
  ,CHECK (num_nonnulls(project_id,work_plan_id,knowledge_document_id,prompt_template_id,file_id,process_diagram_id,report_history_id) = 1)
  ,CHECK (CASE entity_kind WHEN 'project' THEN project_id IS NOT NULL WHEN 'work_plan' THEN work_plan_id IS NOT NULL WHEN 'knowledge' THEN knowledge_document_id IS NOT NULL WHEN 'prompt' THEN prompt_template_id IS NOT NULL WHEN 'file' THEN file_id IS NOT NULL WHEN 'diagram' THEN process_diagram_id IS NOT NULL WHEN 'report' THEN report_history_id IS NOT NULL ELSE false END)
  ,CHECK (private.valid_asset_shape(entity_kind,subtype,scope,details))
  ,CHECK (publication_state <> 'published' OR (revision >= 1 AND content_hash IS NOT NULL AND published_at IS NOT NULL AND review_state = 'approved'))
  ,CHECK (publication_state <> 'archived' OR archived_at IS NOT NULL)
  ,CHECK (verification_state <> 'verified_scope' OR scope <> '{}'::jsonb)
);

-- XMZADD 20261211 asset_identifiers仅保存统一治理记录，正文仍归原业务表。
CREATE TABLE public.asset_identifiers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), -- 治理记录不可变主键
  user_id uuid NOT NULL REFERENCES auth.users(id), -- 业务资产所属人，与执行主体分离
  asset_id uuid NOT NULL, -- 永久编号所归属的资产
  namespace text NOT NULL CHECK (btrim(namespace) <> ''), -- 编号台账命名空间
  permanent_id text NOT NULL CHECK (btrim(permanent_id) <> ''), -- 逐字符保留的原资产编号
  identifier_role text NOT NULL DEFAULT 'alias' CHECK (identifier_role IN ('primary','alias')), -- 主编号和历史别名并存
  created_at timestamptz NOT NULL DEFAULT now() -- 首次映射时点
  ,UNIQUE (user_id,id)
  ,UNIQUE (user_id,namespace,permanent_id)
  ,FOREIGN KEY (user_id,asset_id) REFERENCES public.asset_registry(user_id,id)
);

-- XMZADD 20261211 asset_source_catalog仅保存统一治理记录，正文仍归原业务表。
CREATE TABLE public.asset_source_catalog (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), -- 治理记录不可变主键
  user_id uuid NOT NULL REFERENCES auth.users(id), -- 业务资产所属人，与执行主体分离
  source_code text NOT NULL CHECK (btrim(source_code) <> ''), -- 独立获准的远程来源代号
  origin_type text NOT NULL CHECK (btrim(origin_type) <> ''), -- 获准来源类别
  display_label text NOT NULL CHECK (btrim(display_label) <> ''), -- 脱敏显示名
  approved_summary text, -- 获准来源摘要
  approved_at timestamptz NOT NULL, -- 来源元数据获准上云时点
  approved_by_user_id uuid NOT NULL REFERENCES auth.users(id), -- 实际许可主体
  created_at timestamptz NOT NULL DEFAULT now() -- 远程登记时点
  ,UNIQUE (user_id,id)
  ,UNIQUE (user_id,source_code)
);

-- XMZADD 20261211 asset_evidence仅保存统一治理记录，正文仍归原业务表。
CREATE TABLE public.asset_evidence (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), -- 治理记录不可变主键
  user_id uuid NOT NULL REFERENCES auth.users(id), -- 业务资产所属人，与执行主体分离
  asset_id uuid, -- 证据支持的资产，与关系二选一
  relation_link_id uuid, -- 证据支持的关系
  source_id uuid NOT NULL, -- 已获准来源目录
  evidence_code text NOT NULL CHECK (btrim(evidence_code) <> ''), -- 独立获准证据代号，不存LOC
  evidence_kind text NOT NULL CHECK (evidence_kind IN ('reported','tested','observed','counterexample','reference')), -- 证据性质不能自动推断验证成功
  summary text NOT NULL CHECK (btrim(summary) <> ''), -- 脱敏证据说明
  evidence_at timestamptz, -- 真实发生时间，未知为空
  scope jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(scope) = 'object'), -- 证据支持环境版本
  revoked_at timestamptz, -- 证据失效墓碑
  created_at timestamptz NOT NULL DEFAULT now() -- 证据登记时点
  ,UNIQUE (user_id,id)
  ,CHECK (num_nonnulls(asset_id,relation_link_id) = 1)
  ,FOREIGN KEY (user_id,asset_id) REFERENCES public.asset_registry(user_id,id)
  ,FOREIGN KEY (user_id,relation_link_id) REFERENCES public.relation_links(user_id,id)
  ,FOREIGN KEY (user_id,source_id) REFERENCES public.asset_source_catalog(user_id,id)
);

-- XMZADD 20261211 asset_proposals仅保存统一治理记录，正文仍归原业务表。
CREATE TABLE public.asset_proposals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), -- 治理记录不可变主键
  user_id uuid NOT NULL REFERENCES auth.users(id), -- 业务资产所属人，与执行主体分离
  target_asset_id uuid, -- 修订目标，新建留空
  base_revision bigint NOT NULL DEFAULT 0 CHECK (base_revision >= 0), -- 提交时的并发比较版本
  proposal_kind text NOT NULL CHECK (proposal_kind IN ('create','update','link','archive','merge')), -- 固定白名单变更动作
  entity_kind text NOT NULL CHECK (entity_kind IN ('project','work_plan','knowledge','prompt','file','diagram','report')), -- 目标原业务类别
  payload jsonb NOT NULL CHECK (jsonb_typeof(payload) = 'object'), -- 仅获准上云的候选字段
  payload_hash text NOT NULL CHECK (payload_hash ~ '^[0-9a-f]{64}$'), -- 获准载荷SHA256
  state text NOT NULL DEFAULT 'pending' CHECK (state IN ('pending','in_review','approved','rejected','conflict','applied','cancelled')), -- 待审与正式应用明确分离
  reason text NOT NULL CHECK (btrim(reason) <> ''), -- 提交业务理由
  operation_id uuid NOT NULL, -- 稳定的重试幂等号
  actor_kind text NOT NULL CHECK (actor_kind IN ('human','agent','system')), -- 经认证边界指定的执行者类别
  actor_user_id uuid REFERENCES auth.users(id), -- 实际Auth执行主体
  actor_ref text, -- 受控执行者代号，不存账号或会话定位
  reviewer_user_id uuid REFERENCES auth.users(id), -- 实际人类审核主体
  reviewed_at timestamptz, -- 实际审核时点
  review_reason text, -- 审核或拒绝依据
  applied_revision bigint, -- 正式应用版本
  created_at timestamptz NOT NULL DEFAULT now(), -- 提交时点
  updated_at timestamptz NOT NULL DEFAULT now() -- 处理时点
  ,UNIQUE (user_id,id)
  ,UNIQUE (user_id,operation_id)
  ,FOREIGN KEY (user_id,target_asset_id) REFERENCES public.asset_registry(user_id,id)
  ,CHECK (payload_hash = encode(sha256(convert_to(payload::text,'UTF8')),'hex'))
  ,CHECK ((proposal_kind = 'create' AND target_asset_id IS NULL AND base_revision = 0) OR (proposal_kind <> 'create' AND target_asset_id IS NOT NULL))
  ,CHECK (state NOT IN ('approved','rejected','conflict','applied') OR (reviewer_user_id IS NOT NULL AND reviewed_at IS NOT NULL AND nullif(btrim(review_reason),'') IS NOT NULL))
  ,CHECK (state <> 'applied' OR (applied_revision IS NOT NULL AND applied_revision >= 1))
);

-- XMZADD 20261211 asset_versions仅保存统一治理记录，正文仍归原业务表。
CREATE TABLE public.asset_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), -- 治理记录不可变主键
  user_id uuid NOT NULL REFERENCES auth.users(id), -- 业务资产所属人，与执行主体分离
  asset_id uuid NOT NULL, -- 该版本对应的统一资产
  revision bigint NOT NULL CHECK (revision >= 1), -- 正式发布从一开始
  parent_revision bigint, -- 首版空，后续必须线性衔接
  origin_proposal_id uuid, -- 审核通过的提案
  snapshot jsonb NOT NULL CHECK (jsonb_typeof(snapshot) = 'object'), -- 获准业务字段与治理信息不可变快照
  content_hash text NOT NULL CHECK (content_hash ~ '^[0-9a-f]{64}$'), -- 与registry一致的正式快照指纹
  change_reason text NOT NULL CHECK (btrim(change_reason) <> ''), -- 本次正式变更理由
  actor_kind text NOT NULL CHECK (actor_kind IN ('human','agent','system')), -- 经认证边界指定的执行者类别
  actor_user_id uuid REFERENCES auth.users(id), -- 实际Auth执行主体
  actor_ref text, -- 受控执行者代号，不存账号或会话定位
  created_at timestamptz NOT NULL DEFAULT now() -- 正式变更时点
  ,UNIQUE (user_id,id)
  ,UNIQUE (user_id,asset_id,revision)
  ,FOREIGN KEY (user_id,asset_id) REFERENCES public.asset_registry(user_id,id)
  ,FOREIGN KEY (user_id,origin_proposal_id) REFERENCES public.asset_proposals(user_id,id)
  ,FOREIGN KEY (user_id,asset_id,parent_revision) REFERENCES public.asset_versions(user_id,asset_id,revision)
  ,CHECK (content_hash = encode(sha256(convert_to(snapshot::text,'UTF8')),'hex'))
  ,CHECK ((revision = 1 AND parent_revision IS NULL) OR (revision > 1 AND parent_revision IS NOT NULL AND parent_revision = revision - 1))
);

-- XMZADD 20261211 asset_feedback仅保存统一治理记录，正文仍归原业务表。
CREATE TABLE public.asset_feedback (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), -- 治理记录不可变主键
  user_id uuid NOT NULL REFERENCES auth.users(id), -- 业务资产所属人，与执行主体分离
  asset_id uuid NOT NULL, -- 实际使用的资产
  target_revision bigint NOT NULL CHECK (target_revision >= 1), -- 反馈绑定的正式版本
  result text NOT NULL CHECK (result IN ('helpful','failed','unclear','outdated')), -- 使用结果不自动改变验证态
  scope jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(scope) = 'object'), -- 反馈环境版本
  feedback_text text, -- 获准的脱敏反馈
  evidence_id uuid, -- 支持当前资产或相关关系的证据
  operation_id uuid NOT NULL, -- 反馈幂等号
  actor_kind text NOT NULL CHECK (actor_kind IN ('human','agent','system')), -- 经认证边界指定的执行者类别
  actor_user_id uuid REFERENCES auth.users(id), -- 实际Auth执行主体
  actor_ref text, -- 受控执行者代号，不存账号或会话定位
  created_at timestamptz NOT NULL DEFAULT now() -- 反馈提交时点
  ,UNIQUE (user_id,id)
  ,UNIQUE (user_id,operation_id)
  ,FOREIGN KEY (user_id,asset_id) REFERENCES public.asset_registry(user_id,id)
  ,FOREIGN KEY (user_id,asset_id,target_revision) REFERENCES public.asset_versions(user_id,asset_id,revision)
  ,FOREIGN KEY (user_id,evidence_id) REFERENCES public.asset_evidence(user_id,id)
);

-- XMZADD 20261211 asset_ingest_batches仅保存统一治理记录，正文仍归原业务表。
CREATE TABLE public.asset_ingest_batches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), -- 治理记录不可变主键
  user_id uuid NOT NULL REFERENCES auth.users(id), -- 业务资产所属人，与执行主体分离
  operation_id uuid NOT NULL, -- 获准包的幂等号
  manifest_hash text NOT NULL CHECK (manifest_hash ~ '^[0-9a-f]{64}$'), -- 获准发布清单哈希，非私有原包哈希
  schema_version text NOT NULL CHECK (btrim(schema_version) <> ''), -- 获准包的schema版本
  state text NOT NULL DEFAULT 'received' CHECK (state IN ('received','validating','applying','applied','partial','failed','conflict')), -- 包处理状态不掩盖原子性
  expected_counts jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (private.valid_counts(expected_counts)), -- 获准包声明数量
  result_counts jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (private.valid_counts(result_counts)), -- 实际逐项回执数量
  failure_code text, -- 受控失败码，不存原异常正文
  actor_kind text NOT NULL CHECK (actor_kind IN ('human','agent','system')), -- 经认证边界指定的执行者类别
  actor_user_id uuid REFERENCES auth.users(id), -- 实际Auth执行主体
  actor_ref text, -- 受控执行者代号，不存账号或会话定位
  created_at timestamptz NOT NULL DEFAULT now(), -- 远程接收时点
  finished_at timestamptz -- 包处理结束时点
  ,UNIQUE (user_id,id)
  ,UNIQUE (user_id,operation_id)
  ,CHECK (state NOT IN ('applied','partial','failed','conflict') OR finished_at IS NOT NULL)
);

-- XMZADD 20261211 asset_ingest_items仅保存统一治理记录，正文仍归原业务表。
CREATE TABLE public.asset_ingest_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), -- 治理记录不可变主键
  user_id uuid NOT NULL REFERENCES auth.users(id), -- 业务资产所属人，与执行主体分离
  batch_id uuid NOT NULL, -- 所属获准最小批次
  item_kind text NOT NULL CHECK (item_kind IN ('asset','relation','source_reference','source')), -- 资产编号和来源引用分别核算
  item_key text NOT NULL CHECK (btrim(item_key) <> ''), -- 获准编号或远程不透明项代号
  payload_hash text NOT NULL CHECK (payload_hash ~ '^[0-9a-f]{64}$'), -- 获准单项载荷指纹
  expected_revision bigint CHECK (expected_revision >= 0), -- 已有资产的预期版本
  resolved_asset_id uuid, -- 确认的权威资产
  resolved_identifier_id uuid, -- 逐项确认的永久编号
  resolved_project_id uuid, -- 已确认项目，不自动建立默认项目
  relation_link_id uuid, -- 关系回执
  proposal_id uuid, -- 待审或冲突提案
  state text NOT NULL DEFAULT 'pending' CHECK (state IN ('pending','applied','skipped','proposal','conflict','failed','unresolved')), -- 每个原编号均须有明确结果
  result_revision bigint CHECK (result_revision >= 0), -- 成功后的版本
  result_code text, -- 受控结果码
  result_summary text, -- 脱敏结果摘要
  created_at timestamptz NOT NULL DEFAULT now(), -- 登记时点
  finished_at timestamptz -- 单项结束时点
  ,UNIQUE (user_id,id)
  ,UNIQUE (user_id,batch_id,item_kind,item_key)
  ,FOREIGN KEY (user_id,batch_id) REFERENCES public.asset_ingest_batches(user_id,id)
  ,FOREIGN KEY (user_id,resolved_asset_id) REFERENCES public.asset_registry(user_id,id)
  ,FOREIGN KEY (user_id,resolved_identifier_id) REFERENCES public.asset_identifiers(user_id,id)
  ,FOREIGN KEY (user_id,resolved_project_id) REFERENCES public.projects(user_id,id)
  ,FOREIGN KEY (user_id,relation_link_id) REFERENCES public.relation_links(user_id,id)
  ,FOREIGN KEY (user_id,proposal_id) REFERENCES public.asset_proposals(user_id,id)
  ,CHECK (state <> 'proposal' OR proposal_id IS NOT NULL)
  ,CHECK (state <> 'applied' OR (finished_at IS NOT NULL AND CASE item_kind WHEN 'asset' THEN resolved_asset_id IS NOT NULL AND resolved_identifier_id IS NOT NULL AND result_revision IS NOT NULL AND result_revision >= 1 WHEN 'relation' THEN relation_link_id IS NOT NULL WHEN 'source_reference' THEN result_code = 'evidence_registered' WHEN 'source' THEN result_code = 'source_registered' ELSE false END) IS TRUE)
);

-- XMZADD 20261211 asset_audit_events仅保存统一治理记录，正文仍归原业务表。
CREATE TABLE public.asset_audit_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), -- 治理记录不可变主键
  user_id uuid NOT NULL REFERENCES auth.users(id), -- 业务资产所属人，与执行主体分离
  change_seq bigint NOT NULL CHECK (change_seq > 0), -- owner范围按提交顺序推进的游标
  operation_id uuid NOT NULL, -- 同一次治理操作关联号
  event_ordinal integer NOT NULL DEFAULT 0 CHECK (event_ordinal >= 0), -- 同操作多事件顺序
  event_type text NOT NULL CHECK (event_type IN ('asset_published','asset_archived','asset_merged','relation_linked','relation_revoked','proposal_submitted','proposal_rejected','proposal_conflict','feedback_submitted','source_registered','evidence_registered','batch_received','batch_completed')), -- 固定治理动作词表
  asset_id uuid, -- 资产目标，来源或批次动作可空
  revision bigint, -- 实际发布版本
  details jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(details) = 'object'), -- 仅脱敏墓碑或UUID摘要，无正文密钥
  actor_kind text NOT NULL CHECK (actor_kind IN ('human','agent','system')), -- 经认证边界指定的执行者类别
  actor_user_id uuid REFERENCES auth.users(id), -- 实际Auth执行主体
  actor_ref text, -- 受控执行者代号，不存账号或会话定位
  created_at timestamptz NOT NULL DEFAULT now() -- 事务内事件产生时点
  ,UNIQUE (user_id,id)
  ,UNIQUE (user_id,change_seq)
  ,UNIQUE (user_id,operation_id,event_ordinal)
  ,FOREIGN KEY (user_id,asset_id) REFERENCES public.asset_registry(user_id,id)
  ,FOREIGN KEY (user_id,asset_id,revision) REFERENCES public.asset_versions(user_id,asset_id,revision)
  ,CHECK (revision IS NULL OR (asset_id IS NOT NULL AND revision >= 1))
);

-- 七类FK保持owner一致；不将registry.project_id同时用作任意资产的项目归属。
ALTER TABLE public.asset_registry ADD CONSTRAINT asset_registry_project_id_fk FOREIGN KEY (user_id,project_id) REFERENCES public.projects(user_id,id);
CREATE UNIQUE INDEX asset_registry_project_id_uq ON public.asset_registry(project_id) WHERE project_id IS NOT NULL;
ALTER TABLE public.asset_registry ADD CONSTRAINT asset_registry_work_plan_id_fk FOREIGN KEY (user_id,work_plan_id) REFERENCES public.work_plans(user_id,id);
CREATE UNIQUE INDEX asset_registry_work_plan_id_uq ON public.asset_registry(work_plan_id) WHERE work_plan_id IS NOT NULL;
ALTER TABLE public.asset_registry ADD CONSTRAINT asset_registry_knowledge_document_id_fk FOREIGN KEY (user_id,knowledge_document_id) REFERENCES public.knowledge_documents(user_id,id);
CREATE UNIQUE INDEX asset_registry_knowledge_document_id_uq ON public.asset_registry(knowledge_document_id) WHERE knowledge_document_id IS NOT NULL;
ALTER TABLE public.asset_registry ADD CONSTRAINT asset_registry_prompt_template_id_fk FOREIGN KEY (user_id,prompt_template_id) REFERENCES public.prompt_templates(user_id,id);
CREATE UNIQUE INDEX asset_registry_prompt_template_id_uq ON public.asset_registry(prompt_template_id) WHERE prompt_template_id IS NOT NULL;
ALTER TABLE public.asset_registry ADD CONSTRAINT asset_registry_file_id_fk FOREIGN KEY (user_id,file_id) REFERENCES public.files(user_id,id);
CREATE UNIQUE INDEX asset_registry_file_id_uq ON public.asset_registry(file_id) WHERE file_id IS NOT NULL;
ALTER TABLE public.asset_registry ADD CONSTRAINT asset_registry_process_diagram_id_fk FOREIGN KEY (user_id,process_diagram_id) REFERENCES public.process_diagrams(user_id,id);
CREATE UNIQUE INDEX asset_registry_process_diagram_id_uq ON public.asset_registry(process_diagram_id) WHERE process_diagram_id IS NOT NULL;
ALTER TABLE public.asset_registry ADD CONSTRAINT asset_registry_report_history_id_fk FOREIGN KEY (user_id,report_history_id) REFERENCES public.report_histories(user_id,id);
CREATE UNIQUE INDEX asset_registry_report_history_id_uq ON public.asset_registry(report_history_id) WHERE report_history_id IS NOT NULL;
ALTER TABLE public.relation_links ADD CONSTRAINT relation_links_owner_source_asset_fk FOREIGN KEY (user_id,source_asset_id) REFERENCES public.asset_registry(user_id,id) NOT VALID, ADD CONSTRAINT relation_links_owner_target_asset_fk FOREIGN KEY (user_id,target_asset_id) REFERENCES public.asset_registry(user_id,id) NOT VALID, ADD CONSTRAINT relation_links_owner_target_source_fk FOREIGN KEY (user_id,target_source_id) REFERENCES public.asset_source_catalog(user_id,id) NOT VALID;
CREATE UNIQUE INDEX relation_links_live_asset_uq ON public.relation_links(user_id,source_asset_id,target_asset_id,relation_type) WHERE governance_state = 'governed' AND revoked_at IS NULL AND target_asset_id IS NOT NULL;
CREATE UNIQUE INDEX relation_links_live_source_uq ON public.relation_links(user_id,source_asset_id,target_source_id,relation_type) WHERE governance_state = 'governed' AND revoked_at IS NULL AND target_source_id IS NOT NULL;
CREATE INDEX relation_links_reverse_asset_idx ON public.relation_links(user_id,target_asset_id) WHERE governance_state = 'governed' AND revoked_at IS NULL AND target_asset_id IS NOT NULL;
CREATE INDEX relation_links_reverse_source_idx ON public.relation_links(user_id,target_source_id) WHERE governance_state = 'governed' AND revoked_at IS NULL AND target_source_id IS NOT NULL;
CREATE INDEX asset_registry_kind_review_idx ON public.asset_registry(user_id,entity_kind,subtype,review_state);
CREATE INDEX asset_registry_publication_idx ON public.asset_registry(user_id,publication_state,verification_state,updated_at DESC);
CREATE INDEX asset_registry_origin_idx ON public.asset_registry(user_id,origin_context,event_at);
CREATE UNIQUE INDEX asset_identifiers_primary_uq ON public.asset_identifiers(user_id,asset_id,namespace) WHERE identifier_role = 'primary';
CREATE INDEX asset_identifiers_asset_idx ON public.asset_identifiers(user_id,asset_id);
CREATE INDEX asset_source_catalog_origin_idx ON public.asset_source_catalog(user_id,origin_type);
-- 同一证据支持多个subject合法，唯一键必须带具体subject。
CREATE UNIQUE INDEX asset_evidence_asset_uq ON public.asset_evidence(user_id,source_id,evidence_code,asset_id) WHERE asset_id IS NOT NULL;
CREATE UNIQUE INDEX asset_evidence_relation_uq ON public.asset_evidence(user_id,source_id,evidence_code,relation_link_id) WHERE relation_link_id IS NOT NULL;
CREATE INDEX asset_evidence_asset_idx ON public.asset_evidence(user_id,asset_id) WHERE asset_id IS NOT NULL;
CREATE INDEX asset_evidence_relation_idx ON public.asset_evidence(user_id,relation_link_id) WHERE relation_link_id IS NOT NULL;
CREATE INDEX asset_versions_proposal_idx ON public.asset_versions(user_id,origin_proposal_id) WHERE origin_proposal_id IS NOT NULL;
CREATE INDEX asset_proposals_queue_idx ON public.asset_proposals(user_id,state,created_at);
CREATE INDEX asset_proposals_base_idx ON public.asset_proposals(user_id,target_asset_id,base_revision);
CREATE INDEX asset_feedback_version_idx ON public.asset_feedback(user_id,asset_id,target_revision,created_at DESC);
CREATE INDEX asset_ingest_batches_queue_idx ON public.asset_ingest_batches(user_id,state,created_at DESC);
CREATE INDEX asset_ingest_items_state_idx ON public.asset_ingest_items(user_id,batch_id,state);
CREATE INDEX asset_ingest_items_asset_idx ON public.asset_ingest_items(user_id,resolved_asset_id) WHERE resolved_asset_id IS NOT NULL;
CREATE INDEX asset_ingest_items_proposal_idx ON public.asset_ingest_items(user_id,proposal_id) WHERE proposal_id IS NOT NULL;
CREATE INDEX asset_audit_events_asset_idx ON public.asset_audit_events(user_id,asset_id,change_seq DESC);
-- XMZADD 20261211 旧报告不猜时区，新填时区必须存在于服务器时区目录。
CREATE FUNCTION private.check_report_timezone() RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $fn$
BEGIN
  IF NEW.timezone IS NOT NULL AND NOT EXISTS (SELECT 1 FROM pg_catalog.pg_timezone_names z WHERE z.name = NEW.timezone) THEN RAISE EXCEPTION 'XMZ_TIMEZONE_INVALID' USING ERRCODE = '22023'; END IF;
  RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION private.check_report_timezone() FROM PUBLIC, anon, authenticated;
COMMENT ON FUNCTION private.check_report_timezone() IS 'XMZADD 20261211 阻止正式报告使用不存在的时区。';
CREATE TRIGGER report_timezone_guard BEFORE INSERT OR UPDATE OF timezone ON public.report_histories FOR EACH ROW EXECUTE FUNCTION private.check_report_timezone();
-- XMZADD 20261211 工具登记墓碑不物理删除，撤销和绑定身份均不可回退。
CREATE FUNCTION private.protect_client_tombstone() RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $fn$
BEGIN
  IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'XMZ_TOOL_TOMBSTONE_IMMUTABLE'; END IF;
  IF NEW.actor_user_id <> OLD.actor_user_id OR NEW.owner_user_id <> OLD.owner_user_id OR NEW.client_id <> OLD.client_id OR (OLD.status = 'revoked' AND NEW IS DISTINCT FROM OLD) THEN RAISE EXCEPTION 'XMZ_TOOL_BINDING_IMMUTABLE'; END IF;
  RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION private.protect_client_tombstone() FROM PUBLIC, anon, authenticated;
COMMENT ON FUNCTION private.protect_client_tombstone() IS 'XMZADD 20261211 防止撤销工具恢复为人类或改绑owner。';
CREATE TRIGGER integration_clients_tombstone BEFORE UPDATE OR DELETE ON private.integration_clients FOR EACH ROW EXECUTE FUNCTION private.protect_client_tombstone();
-- 所有新表先撤继承的默认授权，再逐表声明；普通客户端只有自己治理记录的只读能力。
ALTER TABLE public.asset_registry ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.asset_registry FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.asset_registry TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.asset_registry TO xmz_asset_publisher;
CREATE POLICY asset_registry_human_read ON public.asset_registry FOR SELECT TO authenticated USING (user_id = auth.uid() AND NOT private.is_tool_actor());
CREATE POLICY asset_registry_controlled_publish ON public.asset_registry FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
ALTER TABLE public.asset_identifiers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.asset_identifiers FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.asset_identifiers TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.asset_identifiers TO xmz_asset_publisher;
CREATE POLICY asset_identifiers_human_read ON public.asset_identifiers FOR SELECT TO authenticated USING (user_id = auth.uid() AND NOT private.is_tool_actor());
CREATE POLICY asset_identifiers_controlled_publish ON public.asset_identifiers FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
ALTER TABLE public.asset_source_catalog ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.asset_source_catalog FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.asset_source_catalog TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.asset_source_catalog TO xmz_asset_publisher;
CREATE POLICY asset_source_catalog_human_read ON public.asset_source_catalog FOR SELECT TO authenticated USING (user_id = auth.uid() AND NOT private.is_tool_actor());
CREATE POLICY asset_source_catalog_controlled_publish ON public.asset_source_catalog FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
ALTER TABLE public.asset_evidence ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.asset_evidence FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.asset_evidence TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.asset_evidence TO xmz_asset_publisher;
CREATE POLICY asset_evidence_human_read ON public.asset_evidence FOR SELECT TO authenticated USING (user_id = auth.uid() AND NOT private.is_tool_actor());
CREATE POLICY asset_evidence_controlled_publish ON public.asset_evidence FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
ALTER TABLE public.asset_versions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.asset_versions FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.asset_versions TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.asset_versions TO xmz_asset_publisher;
CREATE POLICY asset_versions_human_read ON public.asset_versions FOR SELECT TO authenticated USING (user_id = auth.uid() AND NOT private.is_tool_actor());
CREATE POLICY asset_versions_controlled_publish ON public.asset_versions FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
ALTER TABLE public.asset_proposals ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.asset_proposals FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.asset_proposals TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.asset_proposals TO xmz_asset_publisher;
CREATE POLICY asset_proposals_human_read ON public.asset_proposals FOR SELECT TO authenticated USING (user_id = auth.uid() AND NOT private.is_tool_actor());
CREATE POLICY asset_proposals_controlled_publish ON public.asset_proposals FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
ALTER TABLE public.asset_feedback ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.asset_feedback FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.asset_feedback TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.asset_feedback TO xmz_asset_publisher;
CREATE POLICY asset_feedback_human_read ON public.asset_feedback FOR SELECT TO authenticated USING (user_id = auth.uid() AND NOT private.is_tool_actor());
CREATE POLICY asset_feedback_controlled_publish ON public.asset_feedback FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
ALTER TABLE public.asset_ingest_batches ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.asset_ingest_batches FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.asset_ingest_batches TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.asset_ingest_batches TO xmz_asset_publisher;
CREATE POLICY asset_ingest_batches_human_read ON public.asset_ingest_batches FOR SELECT TO authenticated USING (user_id = auth.uid() AND NOT private.is_tool_actor());
CREATE POLICY asset_ingest_batches_controlled_publish ON public.asset_ingest_batches FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
ALTER TABLE public.asset_ingest_items ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.asset_ingest_items FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.asset_ingest_items TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.asset_ingest_items TO xmz_asset_publisher;
CREATE POLICY asset_ingest_items_human_read ON public.asset_ingest_items FOR SELECT TO authenticated USING (user_id = auth.uid() AND NOT private.is_tool_actor());
CREATE POLICY asset_ingest_items_controlled_publish ON public.asset_ingest_items FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
ALTER TABLE public.asset_audit_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.asset_audit_events FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.asset_audit_events TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.asset_audit_events TO xmz_asset_publisher;
CREATE POLICY asset_audit_events_human_read ON public.asset_audit_events FOR SELECT TO authenticated USING (user_id = auth.uid() AND NOT private.is_tool_actor());
CREATE POLICY asset_audit_events_controlled_publish ON public.asset_audit_events FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
COMMIT;
