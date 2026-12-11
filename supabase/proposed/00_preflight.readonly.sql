-- XMZADD 20261211 迁移前只读快照和异常计数；不读取凭据、Auth正文或业务正文。
BEGIN READ ONLY;
SET LOCAL statement_timeout = '60s';
SELECT current_setting('server_version') AS server_version,current_user AS migration_role,current_database() AS database_name;
-- 平台角色属性及发布角色冲突必须先核对。
SELECT rolname,rolcanlogin,rolsuper,rolbypassrls,rolcreaterole FROM pg_catalog.pg_roles WHERE rolname IN ('postgres','anon','authenticated','service_role','authenticator','xmz_asset_publisher');
-- 只提取公开schema配置，不输出可能含密钥的其他role settings。
SELECT setting FROM pg_catalog.pg_db_role_setting s CROSS JOIN LATERAL unnest(s.setconfig) setting WHERE setting LIKE 'pgrst.db_schemas=%';
SELECT n.nspname,c.relname,c.relrowsecurity,c.relforcerowsecurity,pg_get_userbyid(c.relowner) AS owner FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname IN ('public','private') AND c.relkind = 'r' ORDER BY n.nspname,c.relname;
-- 约束、策略、ACL、默认ACL结果连同schema-only备份存放受控位置。
SELECT c.relname,a.attname,format_type(a.atttypid,a.atttypmod) AS data_type,a.attnotnull,pg_get_expr(d.adbin,d.adrelid) AS default_expression FROM pg_catalog.pg_attribute a JOIN pg_catalog.pg_class c ON c.oid = a.attrelid JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace LEFT JOIN pg_catalog.pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum WHERE n.nspname = 'public' AND c.relname = ANY(ARRAY['ai_operation_logs','ai_providers','assistant_conversations','assistant_messages','files','ideas','knowledge_documents','learning_code_attempts','learning_notes','learning_progress','learning_project_evidence','learning_project_reviews','process_diagrams','projects','prompt_templates','relation_links','report_histories','report_templates','smart_reminders','tool_operation_logs','user_profiles','work_plans']) AND a.attnum > 0 AND NOT a.attisdropped ORDER BY c.relname,a.attnum;
SELECT c.relname,k.conname,k.contype,k.convalidated,pg_get_constraintdef(k.oid,true) AS definition FROM pg_catalog.pg_constraint k JOIN pg_catalog.pg_class c ON c.oid = k.conrelid JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = ANY(ARRAY['ai_operation_logs','ai_providers','assistant_conversations','assistant_messages','files','ideas','knowledge_documents','learning_code_attempts','learning_notes','learning_progress','learning_project_evidence','learning_project_reviews','process_diagrams','projects','prompt_templates','relation_links','report_histories','report_templates','smart_reminders','tool_operation_logs','user_profiles','work_plans']) ORDER BY c.relname,k.conname;
SELECT schemaname,tablename,policyname,permissive,roles,cmd,qual,with_check FROM pg_catalog.pg_policies WHERE schemaname = 'public' ORDER BY tablename,policyname;
SELECT c.relname,c.relacl FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = ANY(ARRAY['ai_operation_logs','ai_providers','assistant_conversations','assistant_messages','files','ideas','knowledge_documents','learning_code_attempts','learning_notes','learning_progress','learning_project_evidence','learning_project_reviews','process_diagrams','projects','prompt_templates','relation_links','report_histories','report_templates','smart_reminders','tool_operation_logs','user_profiles','work_plans']) ORDER BY c.relname;
SELECT pg_get_userbyid(d.defaclrole) AS creator,n.nspname,d.defaclobjtype,d.defaclacl FROM pg_catalog.pg_default_acl d LEFT JOIN pg_catalog.pg_namespace n ON n.oid = d.defaclnamespace WHERE d.defaclrole = 'postgres'::regrole ORDER BY n.nspname,d.defaclobjtype;
-- 仅计数，任何异常不自动修复、不造数据、不删除重复关系。
SELECT 'work_plans.project_id'::text AS check_name,count(*)::bigint AS violations FROM public.work_plans b LEFT JOIN public.projects p ON p.id = b.project_id AND p.user_id = b.user_id WHERE b.project_id IS NOT NULL AND p.id IS NULL
UNION ALL
SELECT 'knowledge_documents.project_id'::text AS check_name,count(*)::bigint AS violations FROM public.knowledge_documents b LEFT JOIN public.projects p ON p.id = b.project_id AND p.user_id = b.user_id WHERE b.project_id IS NOT NULL AND p.id IS NULL
UNION ALL
SELECT 'prompt_templates.project_id'::text AS check_name,count(*)::bigint AS violations FROM public.prompt_templates b LEFT JOIN public.projects p ON p.id = b.project_id AND p.user_id = b.user_id WHERE b.project_id IS NOT NULL AND p.id IS NULL
UNION ALL
SELECT 'files.project_id'::text AS check_name,count(*)::bigint AS violations FROM public.files b LEFT JOIN public.projects p ON p.id = b.project_id AND p.user_id = b.user_id WHERE b.project_id IS NOT NULL AND p.id IS NULL
UNION ALL
SELECT 'process_diagrams.project_id'::text AS check_name,count(*)::bigint AS violations FROM public.process_diagrams b LEFT JOIN public.projects p ON p.id = b.project_id AND p.user_id = b.user_id WHERE b.project_id IS NOT NULL AND p.id IS NULL
UNION ALL
SELECT 'report_histories.template_id'::text,count(*)::bigint FROM public.report_histories b LEFT JOIN public.report_templates p ON p.id = b.template_id AND p.user_id = b.user_id WHERE b.template_id IS NOT NULL AND p.id IS NULL;
-- 这是迁移登记证据，不据此重跑、repair或篡改仅SELECT 1的004占位记录。
SELECT version,name FROM supabase_migrations.schema_migrations ORDER BY version;
ROLLBACK;
