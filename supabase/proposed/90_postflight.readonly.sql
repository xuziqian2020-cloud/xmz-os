-- XMZADD 20261211 迁移后仅核验目录、ACL与异常计数；不能代替Auth/RLS/并发运行测试。
BEGIN READ ONLY;
SET LOCAL statement_timeout = '60s';
-- 必须看到NOLOGIN/NOBYPASSRLS，并且只有平台postgres可维护发布角色。
SELECT rolname,rolcanlogin,rolsuper,rolbypassrls,rolcreaterole FROM pg_catalog.pg_roles WHERE rolname = 'xmz_asset_publisher';
SELECT pg_get_userbyid(m.roleid) AS granted_role,pg_get_userbyid(m.member) AS member,m.admin_option,m.inherit_option,m.set_option FROM pg_catalog.pg_auth_members m WHERE m.roleid = 'xmz_asset_publisher'::regrole;
-- private不能列入PostgREST暴露schema；此目录设置未显示时还须核对平台API配置。
SELECT setting FROM pg_catalog.pg_db_role_setting s CROSS JOIN LATERAL unnest(s.setconfig) setting WHERE setting LIKE 'pgrst.db_schemas=%';
SELECT n.nspname,c.relname,c.relrowsecurity,c.relforcerowsecurity,pg_get_userbyid(c.relowner) AS owner,c.relacl FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace WHERE (n.nspname = 'public' AND c.relname LIKE 'asset_%') OR (n.nspname = 'private' AND c.relname = 'integration_clients') ORDER BY n.nspname,c.relname;
SELECT n.nspname,c.relname,k.conname,k.contype,k.convalidated,pg_get_constraintdef(k.oid,true) AS definition FROM pg_catalog.pg_constraint k JOIN pg_catalog.pg_class c ON c.oid = k.conrelid JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname IN ('public','private') ORDER BY n.nspname,c.relname,k.conname;
SELECT schemaname,tablename,policyname,permissive,roles,cmd,qual,with_check FROM pg_catalog.pg_policies WHERE schemaname IN ('public','private') ORDER BY schemaname,tablename,policyname;
-- 此结果不能出现anon的任意表权限或authenticated四项高权。
SELECT c.relname,r.role_name,p.privilege FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace CROSS JOIN (VALUES('anon'),('authenticated')) r(role_name) CROSS JOIN (VALUES('SELECT'),('INSERT'),('UPDATE'),('DELETE'),('TRUNCATE'),('REFERENCES'),('TRIGGER'),('MAINTAIN')) p(privilege) WHERE n.nspname = 'public' AND c.relname = ANY(ARRAY['ai_operation_logs','ai_providers','assistant_conversations','assistant_messages','files','ideas','knowledge_documents','learning_code_attempts','learning_notes','learning_progress','learning_project_evidence','learning_project_reviews','process_diagrams','projects','prompt_templates','relation_links','report_histories','report_templates','smart_reminders','tool_operation_logs','user_profiles','work_plans']) AND (r.role_name = 'anon' OR p.privilege IN ('TRUNCATE','REFERENCES','TRIGGER','MAINTAIN')) AND has_table_privilege(r.role_name,c.oid,p.privilege);
-- 所有新函数都须显示固定search_path；public七RPC owner是受控发布角色。
SELECT n.nspname,p.proname,pg_get_function_identity_arguments(p.oid) AS signature,pg_get_userbyid(p.proowner) AS owner,p.prosecdef,p.proconfig,p.proacl,has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute,has_function_privilege('authenticated',p.oid,'EXECUTE') AS auth_execute FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'private' OR (n.nspname = 'public' AND (p.proname LIKE 'xmz_%' OR p.proname = 'rls_auto_enable')) ORDER BY n.nspname,p.proname;
SELECT schemaname,tablename,indexname,indexdef FROM pg_catalog.pg_indexes WHERE schemaname IN ('public','private') AND (tablename LIKE 'asset_%' OR tablename IN ('relation_links','integration_clients','work_plans','report_histories')) ORDER BY schemaname,tablename,indexname;
-- 跨owner异常必须为0；NOT VALID的convalidated=false是本阶段明确待验收状态。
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
SELECT 'report_histories.template_id'::text,count(*)::bigint FROM public.report_histories b LEFT JOIN public.report_templates p ON p.id = b.template_id AND p.user_id = b.user_id WHERE b.template_id IS NOT NULL AND p.id IS NULL
UNION ALL
SELECT 'report_histories.project_id'::text,count(*)::bigint FROM public.report_histories b LEFT JOIN public.projects p ON p.id = b.project_id AND p.user_id = b.user_id WHERE b.project_id IS NOT NULL AND p.id IS NULL
UNION ALL
SELECT 'relation_links.source_asset_id'::text,count(*)::bigint FROM public.relation_links b LEFT JOIN public.asset_registry p ON p.id = b.source_asset_id AND p.user_id = b.user_id WHERE b.source_asset_id IS NOT NULL AND p.id IS NULL
UNION ALL
SELECT 'relation_links.target_asset_id'::text,count(*)::bigint FROM public.relation_links b LEFT JOIN public.asset_registry p ON p.id = b.target_asset_id AND p.user_id = b.user_id WHERE b.target_asset_id IS NOT NULL AND p.id IS NULL
UNION ALL
SELECT 'relation_links.target_source_id'::text,count(*)::bigint FROM public.relation_links b LEFT JOIN public.asset_source_catalog p ON p.id = b.target_source_id AND p.user_id = b.user_id WHERE b.target_source_id IS NOT NULL AND p.id IS NULL;
-- 仅新表的结构一致性计数，不输出正式内容或源定位。
SELECT 'registry_current_version' AS check_name,count(*) AS violations FROM public.asset_registry r LEFT JOIN public.asset_versions v ON v.user_id = r.user_id AND v.asset_id = r.id AND v.revision = r.revision WHERE r.revision > 0 AND (v.id IS NULL OR v.content_hash <> r.content_hash OR v.snapshot->>'publication_state' IS DISTINCT FROM r.publication_state)
UNION ALL SELECT 'applied_proposal_missing_version_or_audit',count(*) FROM public.asset_proposals p WHERE p.state = 'applied' AND (NOT EXISTS (SELECT 1 FROM public.asset_versions v WHERE v.user_id = p.user_id AND v.origin_proposal_id = p.id AND v.revision = p.applied_revision) OR NOT EXISTS (SELECT 1 FROM public.asset_audit_events a WHERE a.user_id = p.user_id AND a.operation_id = p.operation_id AND a.revision = p.applied_revision))
UNION ALL SELECT 'verified_without_scope_evidence',count(*) FROM public.asset_registry r WHERE r.verification_state = 'verified_scope' AND NOT EXISTS (SELECT 1 FROM public.asset_evidence e WHERE e.user_id = r.user_id AND e.asset_id = r.id AND e.revoked_at IS NULL AND e.evidence_kind IN ('tested','observed') AND e.scope @> r.scope);
ROLLBACK;
