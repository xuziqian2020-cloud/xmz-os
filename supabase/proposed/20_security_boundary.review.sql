-- XMZADD 20261211 仅收紧应用22表权限和现有30策略，平台管理角色及其他函数不改。
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';
-- 逐条比较原策略的命令、角色和布尔表达式；线上漂移时整笔回滚。
DO $policy_guard$ DECLARE v_expected jsonb; v_actual record; v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM pg_catalog.pg_policies WHERE schemaname = 'public' AND tablename = ANY(ARRAY['ai_operation_logs','ai_providers','assistant_conversations','assistant_messages','files','ideas','knowledge_documents','learning_code_attempts','learning_notes','learning_progress','learning_project_evidence','learning_project_reviews','process_diagrams','projects','prompt_templates','relation_links','report_histories','report_templates','smart_reminders','tool_operation_logs','user_profiles','work_plans']);
  IF v_count <> 30 THEN RAISE EXCEPTION 'XMZ_POLICY_BASELINE_COUNT'; END IF;
  FOR v_expected IN SELECT value FROM jsonb_array_elements($baseline$[{"schemaname":"public","tablename":"ai_operation_logs","policyname":"用户只能访问自己的AI日志","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"ai_providers","policyname":"用户只能访问自己的AI配置","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"assistant_conversations","policyname":"用户只能访问自己的小美对话","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"assistant_messages","policyname":"用户只能访问自己的小美消息","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"files","policyname":"用户只能访问自己的文件","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"ideas","policyname":"用户只能访问自己的灵感","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"knowledge_documents","policyname":"用户只能访问自己的知识库","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"learning_code_attempts","policyname":"用户只能访问自己的代码练习","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"learning_notes","policyname":"用户只能访问自己的学习笔记","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"learning_progress","policyname":"reviewer accepts graduation projects","permissive":"PERMISSIVE","roles":"{public}","cmd":"INSERT","qual":null,"with_check":"((((auth.jwt() -> 'app_metadata'::text) ->> 'learning_reviewer'::text) = 'true'::text) AND (user_id <> auth.uid()) AND (content_type = 'project'::text) AND (status = ANY (ARRAY['completed'::text, 'accepted'::text])))"},{"schemaname":"public","tablename":"learning_progress","policyname":"reviewer reads learning progress","permissive":"PERMISSIVE","roles":"{public}","cmd":"SELECT","qual":"(((auth.jwt() -> 'app_metadata'::text) ->> 'learning_reviewer'::text) = 'true'::text)","with_check":null},{"schemaname":"public","tablename":"learning_progress","policyname":"reviewer updates graduation projects","permissive":"PERMISSIVE","roles":"{public}","cmd":"UPDATE","qual":"((((auth.jwt() -> 'app_metadata'::text) ->> 'learning_reviewer'::text) = 'true'::text) AND (user_id <> auth.uid()) AND (content_type = 'project'::text))","with_check":"((((auth.jwt() -> 'app_metadata'::text) ->> 'learning_reviewer'::text) = 'true'::text) AND (user_id <> auth.uid()) AND (content_type = 'project'::text) AND (status = ANY (ARRAY['completed'::text, 'accepted'::text])))"},{"schemaname":"public","tablename":"learning_progress","policyname":"用户删除自己的学习进度","permissive":"PERMISSIVE","roles":"{public}","cmd":"DELETE","qual":"(auth.uid() = user_id)","with_check":null},{"schemaname":"public","tablename":"learning_progress","policyname":"用户新增自己的学习进度","permissive":"PERMISSIVE","roles":"{public}","cmd":"INSERT","qual":null,"with_check":"((auth.uid() = user_id) AND (status = ANY (ARRAY['in_progress'::text, 'completed'::text])))"},{"schemaname":"public","tablename":"learning_progress","policyname":"用户更新自己的学习进度","permissive":"PERMISSIVE","roles":"{public}","cmd":"UPDATE","qual":"(auth.uid() = user_id)","with_check":"((auth.uid() = user_id) AND (status = ANY (ARRAY['in_progress'::text, 'completed'::text])))"},{"schemaname":"public","tablename":"learning_progress","policyname":"用户读取自己的学习进度","permissive":"PERMISSIVE","roles":"{public}","cmd":"SELECT","qual":"(auth.uid() = user_id)","with_check":null},{"schemaname":"public","tablename":"learning_project_evidence","policyname":"reviewer reads project evidence","permissive":"PERMISSIVE","roles":"{public}","cmd":"SELECT","qual":"(((auth.jwt() -> 'app_metadata'::text) ->> 'learning_reviewer'::text) = 'true'::text)","with_check":null},{"schemaname":"public","tablename":"learning_project_evidence","policyname":"用户只能访问自己的项目证据","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"learning_project_reviews","policyname":"reviewer manages project reviews","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(((auth.jwt() -> 'app_metadata'::text) ->> 'learning_reviewer'::text) = 'true'::text)","with_check":"((((auth.jwt() -> 'app_metadata'::text) ->> 'learning_reviewer'::text) = 'true'::text) AND (reviewer_id = auth.uid()))"},{"schemaname":"public","tablename":"learning_project_reviews","policyname":"用户读取自己的项目评审","permissive":"PERMISSIVE","roles":"{public}","cmd":"SELECT","qual":"(auth.uid() = user_id)","with_check":null},{"schemaname":"public","tablename":"process_diagrams","policyname":"用户只能访问自己的流程图","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"projects","policyname":"用户只能访问自己的项目","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"prompt_templates","policyname":"用户只能访问自己的Prompt","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"relation_links","policyname":"用户只能访问自己的关系","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"report_histories","policyname":"用户只能访问自己的报表历史","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"report_templates","policyname":"用户只能访问自己的报表模板","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"smart_reminders","policyname":"用户只能访问自己的提醒","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"tool_operation_logs","policyname":"用户只能访问自己的工具日志","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"user_profiles","policyname":"用户只能访问自己的个人资料","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"},{"schemaname":"public","tablename":"work_plans","policyname":"用户只能访问自己的工作计划","permissive":"PERMISSIVE","roles":"{public}","cmd":"ALL","qual":"(auth.uid() = user_id)","with_check":"(auth.uid() = user_id)"}]$baseline$::jsonb) LOOP
    SELECT * INTO v_actual FROM pg_catalog.pg_policies WHERE schemaname = 'public' AND tablename = v_expected->>'tablename' AND policyname = v_expected->>'policyname';
    IF NOT FOUND OR v_actual.cmd IS DISTINCT FROM v_expected->>'cmd' OR v_actual.permissive IS DISTINCT FROM v_expected->>'permissive' OR v_actual.roles::text IS DISTINCT FROM v_expected->>'roles' OR v_actual.qual IS DISTINCT FROM v_expected->>'qual' OR v_actual.with_check IS DISTINCT FROM v_expected->>'with_check' THEN RAISE EXCEPTION 'XMZ_POLICY_BASELINE_DRIFT'; END IF;
    EXECUTE format('ALTER POLICY %I ON public.%I TO authenticated%s%s',v_expected->>'policyname',v_expected->>'tablename',CASE WHEN v_actual.qual IS NOT NULL THEN format(' USING ((%s) AND NOT private.is_tool_actor())',v_actual.qual) ELSE '' END,CASE WHEN v_actual.with_check IS NOT NULL THEN format(' WITH CHECK ((%s) AND NOT private.is_tool_actor())',v_actual.with_check) ELSE '' END);
  END LOOP;
END $policy_guard$;
REVOKE ALL ON public.ai_operation_logs FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.ai_operation_logs FROM authenticated;
REVOKE ALL ON public.ai_providers FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.ai_providers FROM authenticated;
REVOKE ALL ON public.assistant_conversations FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.assistant_conversations FROM authenticated;
REVOKE ALL ON public.assistant_messages FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.assistant_messages FROM authenticated;
REVOKE ALL ON public.files FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.files FROM authenticated;
REVOKE ALL ON public.ideas FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.ideas FROM authenticated;
REVOKE ALL ON public.knowledge_documents FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.knowledge_documents FROM authenticated;
REVOKE ALL ON public.learning_code_attempts FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.learning_code_attempts FROM authenticated;
REVOKE ALL ON public.learning_notes FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.learning_notes FROM authenticated;
REVOKE ALL ON public.learning_progress FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.learning_progress FROM authenticated;
REVOKE ALL ON public.learning_project_evidence FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.learning_project_evidence FROM authenticated;
REVOKE ALL ON public.learning_project_reviews FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.learning_project_reviews FROM authenticated;
REVOKE ALL ON public.process_diagrams FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.process_diagrams FROM authenticated;
REVOKE ALL ON public.projects FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.projects FROM authenticated;
REVOKE ALL ON public.prompt_templates FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.prompt_templates FROM authenticated;
REVOKE ALL ON public.relation_links FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.relation_links FROM authenticated;
REVOKE ALL ON public.report_histories FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.report_histories FROM authenticated;
REVOKE ALL ON public.report_templates FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.report_templates FROM authenticated;
REVOKE ALL ON public.smart_reminders FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.smart_reminders FROM authenticated;
REVOKE ALL ON public.tool_operation_logs FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.tool_operation_logs FROM authenticated;
REVOKE ALL ON public.user_profiles FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.user_profiles FROM authenticated;
REVOKE ALL ON public.work_plans FROM anon;
REVOKE TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON public.work_plans FROM authenticated;
-- 只收回唯一的应用事件函数，不影响ensure_rls触发器或平台其他函数。
REVOKE ALL ON FUNCTION public.rls_auto_enable() FROM PUBLIC,anon,authenticated;
-- schema级默认撤销不抵消全局PUBLIC函数EXECUTE；每个函数仍逐一显式REVOKE。
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ON TABLES FROM anon,authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ON SEQUENCES FROM anon,authenticated;
COMMIT;
