-- XMZADD 20261211 记录当前应用完整结构基线，不假称原001至004已执行。
-- 已有正式库只读核验后登记；新空Supabase项目才重建应用对象。平台Auth/Storage内部对象不重建。
BEGIN;
SET LOCAL lock_timeout='5s';
DO $baseline$
DECLARE v_count integer;v_fingerprint text;
BEGIN
  SELECT count(*) INTO v_count FROM pg_tables WHERE schemaname='public';
  IF v_count=22 THEN
    WITH baseline AS (SELECT jsonb_build_object(
'captured_at',statement_timestamp(),'server_version',current_setting('server_version'),
'tables',(SELECT jsonb_agg(jsonb_build_object('table_name',c.relname,'owner',pg_get_userbyid(c.relowner),'rls',c.relrowsecurity,'force_rls',c.relforcerowsecurity,'acl',c.relacl::text) ORDER BY c.relname) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind='r'),
'columns',(SELECT jsonb_agg(jsonb_build_object('table_name',c.relname,'ordinal',a.attnum,'name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'not_null',a.attnotnull,'default',pg_get_expr(d.adbin,d.adrelid)) ORDER BY c.relname,a.attnum) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace JOIN pg_attribute a ON a.attrelid=c.oid LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum WHERE n.nspname='public' AND c.relkind='r' AND a.attnum>0 AND NOT a.attisdropped),
'constraints',(SELECT jsonb_agg(jsonb_build_object('table_name',c.relname,'name',x.conname,'type',x.contype,'definition',pg_get_constraintdef(x.oid,true),'validated',x.convalidated) ORDER BY c.relname,x.conname) FROM pg_constraint x JOIN pg_class c ON c.oid=x.conrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public'),
'indexes',(SELECT jsonb_agg(to_jsonb(i) ORDER BY i.tablename,i.indexname) FROM pg_indexes i WHERE schemaname='public'),
'policies',(SELECT jsonb_agg(to_jsonb(p) ORDER BY p.tablename,p.policyname) FROM pg_policies p WHERE schemaname IN ('public','storage')),
'functions',(SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'owner',pg_get_userbyid(p.proowner),'acl',p.proacl::text,'definition',pg_get_functiondef(p.oid)) ORDER BY p.oid) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.prokind IN ('f','p')),
'triggers',(SELECT jsonb_agg(jsonb_build_object('table_name',c.relname,'definition',pg_get_triggerdef(t.oid,true))) FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND NOT t.tgisinternal),
'event_triggers',(SELECT jsonb_agg(jsonb_build_object('name',evtname,'event',evtevent,'enabled',evtenabled,'tags',evttags,'function',evtfoid::regprocedure::text)) FROM pg_event_trigger),
'default_acls',(SELECT jsonb_agg(jsonb_build_object('creator',pg_get_userbyid(d.defaclrole),'schema',n.nspname,'kind',d.defaclobjtype,'acl',d.defaclacl::text)) FROM pg_default_acl d LEFT JOIN pg_namespace n ON n.oid=d.defaclnamespace),
'roles',(SELECT jsonb_agg(jsonb_build_object('name',rolname,'login',rolcanlogin,'superuser',rolsuper,'bypass_rls',rolbypassrls,'create_role',rolcreaterole,'create_database',rolcreatedb,'inherit',rolinherit)) FROM pg_roles),
'memberships',(SELECT jsonb_agg(jsonb_build_object('role',r.rolname,'member',m.rolname,'admin',a.admin_option,'inherit',a.inherit_option,'set',a.set_option)) FROM pg_auth_members a JOIN pg_roles r ON r.oid=a.roleid JOIN pg_roles m ON m.oid=a.member),
'schemas',(SELECT jsonb_agg(jsonb_build_object('name',nspname,'owner',pg_get_userbyid(nspowner),'acl',nspacl::text)) FROM pg_namespace WHERE nspname IN ('public','storage','auth')),
'extensions',(SELECT jsonb_agg(jsonb_build_object('name',e.extname,'version',e.extversion,'schema',n.nspname)) FROM pg_extension e JOIN pg_namespace n ON n.oid=e.extnamespace),
'migrations',(SELECT jsonb_agg(to_jsonb(m)) FROM supabase_migrations.schema_migrations m)) AS catalog) SELECT encode(sha256(convert_to((catalog - ARRAY['captured_at','server_version','roles','memberships','extensions','migrations'])::text,'UTF8')),'hex') INTO v_fingerprint FROM baseline;
    IF v_fingerprint<>'dbeb8d3c6eedef7792d5822f34ceba281625b255b6fcfd4e6d5f377914d8fff3' THEN RAISE EXCEPTION 'XMZ_BASELINE_CATALOG_DRIFT'; END IF;
    -- 既有库严禁执行历史建表语句，保留原004 no-op登记。
  ELSIF v_count=0 THEN
    PERFORM set_config('search_path','public,extensions,pg_catalog',true); -- 仅空库重建需要固定解析路径，已有库指纹保持原会话目录显示规则。
    EXECUTE 'CREATE TABLE public."ai_operation_logs" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "provider_id" uuid, "operation" text NOT NULL, "model_used" text, "input_tokens" integer, "output_tokens" integer, "prompt_text" text, "response_text" text, "status" text DEFAULT ''success''::text, "error_message" text, "created_at" timestamp with time zone DEFAULT now())';
    EXECUTE 'CREATE TABLE public."ai_providers" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "provider_name" text NOT NULL, "provider_type" text NOT NULL, "base_url" text NOT NULL, "api_key" text NOT NULL, "default_model" text, "is_enabled" boolean DEFAULT true, "created_at" timestamp with time zone DEFAULT now(), "updated_at" timestamp with time zone DEFAULT now(), "deleted_at" timestamp with time zone)';
    EXECUTE 'CREATE TABLE public."assistant_conversations" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "title" text DEFAULT ''新的对话''::text NOT NULL, "created_at" timestamp with time zone DEFAULT now(), "updated_at" timestamp with time zone DEFAULT now(), "deleted_at" timestamp with time zone)';
    EXECUTE 'CREATE TABLE public."assistant_messages" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "conversation_id" uuid NOT NULL, "user_id" uuid NOT NULL, "role" text NOT NULL, "content" text NOT NULL, "attachments" jsonb DEFAULT ''[]''::jsonb NOT NULL, "created_at" timestamp with time zone DEFAULT now())';
    EXECUTE 'CREATE TABLE public."files" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "project_id" uuid, "file_name" text NOT NULL, "file_type" text NOT NULL, "file_size" bigint, "storage_path" text NOT NULL, "remark" text, "created_at" timestamp with time zone DEFAULT now(), "updated_at" timestamp with time zone DEFAULT now(), "deleted_at" timestamp with time zone)';
    EXECUTE 'CREATE TABLE public."ideas" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "project_id" uuid, "title" text NOT NULL, "content" text, "category" text DEFAULT ''功能想法''::text, "status" text DEFAULT ''未整理''::text, "tags" text[], "created_at" timestamp with time zone DEFAULT now(), "updated_at" timestamp with time zone DEFAULT now(), "deleted_at" timestamp with time zone)';
    EXECUTE 'CREATE TABLE public."knowledge_documents" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "project_id" uuid, "title" text NOT NULL, "content" text, "category" text, "tags" text[], "source" text, "created_at" timestamp with time zone DEFAULT now(), "updated_at" timestamp with time zone DEFAULT now(), "deleted_at" timestamp with time zone)';
    EXECUTE 'CREATE TABLE public."learning_code_attempts" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "content_type" text NOT NULL, "content_slug" text NOT NULL, "code" text NOT NULL, "output" text DEFAULT ''''::text NOT NULL, "passed" boolean DEFAULT false NOT NULL, "created_at" timestamp with time zone DEFAULT now() NOT NULL)';
    EXECUTE 'CREATE TABLE public."learning_notes" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "target_type" text NOT NULL, "target_slug" text NOT NULL, "content" text DEFAULT ''''::text NOT NULL, "created_at" timestamp with time zone DEFAULT now() NOT NULL, "updated_at" timestamp with time zone DEFAULT now() NOT NULL)';
    EXECUTE 'CREATE TABLE public."learning_progress" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "content_type" text NOT NULL, "content_slug" text NOT NULL, "status" text DEFAULT ''in_progress''::text NOT NULL, "score" numeric(5,2), "attempt_count" integer DEFAULT 0 NOT NULL, "completed_at" timestamp with time zone, "created_at" timestamp with time zone DEFAULT now() NOT NULL, "updated_at" timestamp with time zone DEFAULT now() NOT NULL)';
    EXECUTE 'CREATE TABLE public."learning_project_evidence" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "project_slug" text NOT NULL, "evidence_type" text NOT NULL, "title" text NOT NULL, "url" text, "notes" text DEFAULT ''''::text NOT NULL, "status" text DEFAULT ''draft''::text NOT NULL, "created_at" timestamp with time zone DEFAULT now() NOT NULL, "updated_at" timestamp with time zone DEFAULT now() NOT NULL)';
    EXECUTE 'CREATE TABLE public."learning_project_reviews" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "reviewer_id" uuid NOT NULL, "project_slug" text NOT NULL, "reviewer_name" text DEFAULT ''''::text NOT NULL, "checklist" jsonb DEFAULT ''[]''::jsonb NOT NULL, "decision" text DEFAULT ''draft''::text NOT NULL, "review_notes" text DEFAULT ''''::text NOT NULL, "created_at" timestamp with time zone DEFAULT now() NOT NULL, "updated_at" timestamp with time zone DEFAULT now() NOT NULL)';
    EXECUTE 'CREATE TABLE public."process_diagrams" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "project_id" uuid, "title" text NOT NULL, "description" text, "mermaid_content" text NOT NULL, "process_type" text, "tags" text[], "created_at" timestamp with time zone DEFAULT now(), "updated_at" timestamp with time zone DEFAULT now(), "deleted_at" timestamp with time zone)';
    EXECUTE 'CREATE TABLE public."projects" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "name" text, "code" text, "description" text, "tech_stack" text[], "project_type" text, "status" text DEFAULT ''active''::text, "git_url" text, "local_path" text, "created_at" timestamp with time zone DEFAULT now(), "updated_at" timestamp with time zone DEFAULT now(), "deleted_at" timestamp with time zone)';
    EXECUTE 'CREATE TABLE public."prompt_templates" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "project_id" uuid, "title" text NOT NULL, "content" text NOT NULL, "model_scope" text, "scene" text, "version" text DEFAULT ''1.0''::text, "rating" integer DEFAULT 0, "tags" text[], "is_favorite" boolean DEFAULT false, "created_at" timestamp with time zone DEFAULT now(), "updated_at" timestamp with time zone DEFAULT now(), "deleted_at" timestamp with time zone)';
    EXECUTE 'CREATE TABLE public."relation_links" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "source_type" text NOT NULL, "source_id" uuid NOT NULL, "target_type" text NOT NULL, "target_id" uuid NOT NULL, "relation_type" text, "created_at" timestamp with time zone DEFAULT now())';
    EXECUTE 'CREATE TABLE public."report_histories" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "template_id" uuid, "title" text NOT NULL, "type" text NOT NULL, "date_range" text, "content" text NOT NULL, "created_at" timestamp with time zone DEFAULT now())';
    EXECUTE 'CREATE TABLE public."report_templates" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "name" text NOT NULL, "type" text NOT NULL, "content" text NOT NULL, "is_default" boolean DEFAULT false, "created_at" timestamp with time zone DEFAULT now(), "updated_at" timestamp with time zone DEFAULT now(), "deleted_at" timestamp with time zone)';
    EXECUTE 'CREATE TABLE public."smart_reminders" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "reminder_type" text NOT NULL, "title" text NOT NULL, "description" text, "source_type" text, "source_id" uuid, "project_id" uuid, "is_dismissed" boolean DEFAULT false, "dismissed_at" timestamp with time zone, "created_at" timestamp with time zone DEFAULT now())';
    EXECUTE 'CREATE TABLE public."tool_operation_logs" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "tool_type" text NOT NULL, "input_file_id" uuid, "input_text" text, "output_text" text, "status" text DEFAULT ''success''::text, "error_message" text, "created_at" timestamp with time zone DEFAULT now())';
    EXECUTE 'CREATE TABLE public."user_profiles" ("user_id" uuid NOT NULL, "display_name" text, "avatar_url" text, "bio" text, "department" text, "role_title" text, "created_at" timestamp with time zone DEFAULT now(), "updated_at" timestamp with time zone DEFAULT now())';
    EXECUTE 'CREATE TABLE public."work_plans" ("id" uuid DEFAULT gen_random_uuid() NOT NULL, "user_id" uuid NOT NULL, "project_id" uuid NOT NULL, "type" text NOT NULL, "title" text NOT NULL, "description" text, "priority" text DEFAULT ''medium''::text, "status" text NOT NULL, "progress" integer DEFAULT 0, "start_date" date, "due_date" date, "completed_at" timestamp with time zone, "source_person" text, "source_department" text, "requirement_background" text, "acceptance_criteria" text, "bug_severity" text, "bug_symptom" text, "bug_error_message" text, "bug_reason" text, "bug_solution" text, "review_summary" text, "tags" text[], "created_at" timestamp with time zone DEFAULT now(), "updated_at" timestamp with time zone DEFAULT now(), "deleted_at" timestamp with time zone)';
    EXECUTE 'ALTER TABLE public."ai_operation_logs" ADD CONSTRAINT "ai_operation_logs_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."ai_providers" ADD CONSTRAINT "ai_providers_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."ai_providers" ADD CONSTRAINT "ai_providers_provider_type_check" CHECK (provider_type = ANY (ARRAY[''openai''::text, ''deepseek''::text, ''claude''::text, ''qwen''::text, ''custom''::text]))';
    EXECUTE 'ALTER TABLE public."assistant_conversations" ADD CONSTRAINT "assistant_conversations_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."assistant_messages" ADD CONSTRAINT "assistant_messages_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."assistant_messages" ADD CONSTRAINT "assistant_messages_role_check" CHECK (role = ANY (ARRAY[''user''::text, ''assistant''::text]))';
    EXECUTE 'ALTER TABLE public."files" ADD CONSTRAINT "files_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."ideas" ADD CONSTRAINT "ideas_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."knowledge_documents" ADD CONSTRAINT "knowledge_documents_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."learning_code_attempts" ADD CONSTRAINT "learning_code_attempts_content_type_check" CHECK (content_type = ANY (ARRAY[''lesson''::text, ''practice''::text]))';
    EXECUTE 'ALTER TABLE public."learning_code_attempts" ADD CONSTRAINT "learning_code_attempts_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."learning_notes" ADD CONSTRAINT "learning_notes_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."learning_notes" ADD CONSTRAINT "learning_notes_target_type_check" CHECK (target_type = ANY (ARRAY[''lesson''::text, ''practice''::text, ''project''::text]))';
    EXECUTE 'ALTER TABLE public."learning_notes" ADD CONSTRAINT "learning_notes_user_id_target_type_target_slug_key" UNIQUE (user_id, target_type, target_slug)';
    EXECUTE 'ALTER TABLE public."learning_progress" ADD CONSTRAINT "learning_progress_attempt_count_check" CHECK (attempt_count >= 0)';
    EXECUTE 'ALTER TABLE public."learning_progress" ADD CONSTRAINT "learning_progress_content_type_check" CHECK (content_type = ANY (ARRAY[''lesson''::text, ''practice''::text, ''project''::text]))';
    EXECUTE 'ALTER TABLE public."learning_progress" ADD CONSTRAINT "learning_progress_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."learning_progress" ADD CONSTRAINT "learning_progress_status_check" CHECK (status = ANY (ARRAY[''in_progress''::text, ''completed''::text, ''accepted''::text]))';
    EXECUTE 'ALTER TABLE public."learning_progress" ADD CONSTRAINT "learning_progress_user_id_content_type_content_slug_key" UNIQUE (user_id, content_type, content_slug)';
    EXECUTE 'ALTER TABLE public."learning_project_evidence" ADD CONSTRAINT "learning_project_evidence_evidence_type_check" CHECK (evidence_type = ANY (ARRAY[''repository''::text, ''deployment''::text, ''screenshot''::text, ''test_result''::text, ''retrospective''::text]))';
    EXECUTE 'ALTER TABLE public."learning_project_evidence" ADD CONSTRAINT "learning_project_evidence_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."learning_project_evidence" ADD CONSTRAINT "learning_project_evidence_status_check" CHECK (status = ANY (ARRAY[''draft''::text, ''submitted''::text, ''accepted''::text]))';
    EXECUTE 'ALTER TABLE public."learning_project_reviews" ADD CONSTRAINT "learning_project_reviews_decision_check" CHECK (decision = ANY (ARRAY[''draft''::text, ''changes_requested''::text, ''accepted''::text]))';
    EXECUTE 'ALTER TABLE public."learning_project_reviews" ADD CONSTRAINT "learning_project_reviews_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."learning_project_reviews" ADD CONSTRAINT "learning_project_reviews_user_id_project_slug_reviewer_id_key" UNIQUE (user_id, project_slug, reviewer_id)';
    EXECUTE 'ALTER TABLE public."process_diagrams" ADD CONSTRAINT "process_diagrams_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."projects" ADD CONSTRAINT "projects_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."prompt_templates" ADD CONSTRAINT "prompt_templates_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."relation_links" ADD CONSTRAINT "relation_links_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."report_histories" ADD CONSTRAINT "report_histories_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."report_templates" ADD CONSTRAINT "report_templates_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."smart_reminders" ADD CONSTRAINT "smart_reminders_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."tool_operation_logs" ADD CONSTRAINT "tool_operation_logs_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."user_profiles" ADD CONSTRAINT "user_profiles_pkey" PRIMARY KEY (user_id)';
    EXECUTE 'ALTER TABLE public."work_plans" ADD CONSTRAINT "work_plans_pkey" PRIMARY KEY (id)';
    EXECUTE 'ALTER TABLE public."work_plans" ADD CONSTRAINT "work_plans_type_check" CHECK (type = ANY (ARRAY[''requirement''::text, ''bug''::text, ''custom''::text]))';
    EXECUTE 'ALTER TABLE public."ai_operation_logs" ADD CONSTRAINT "ai_operation_logs_provider_id_fkey" FOREIGN KEY (provider_id) REFERENCES ai_providers(id) ON DELETE SET NULL';
    EXECUTE 'ALTER TABLE public."ai_operation_logs" ADD CONSTRAINT "ai_operation_logs_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."ai_providers" ADD CONSTRAINT "ai_providers_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."assistant_conversations" ADD CONSTRAINT "assistant_conversations_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."assistant_messages" ADD CONSTRAINT "assistant_messages_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES assistant_conversations(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."assistant_messages" ADD CONSTRAINT "assistant_messages_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."files" ADD CONSTRAINT "files_project_id_fkey" FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE SET NULL';
    EXECUTE 'ALTER TABLE public."files" ADD CONSTRAINT "files_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."ideas" ADD CONSTRAINT "ideas_project_id_fkey" FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE SET NULL';
    EXECUTE 'ALTER TABLE public."ideas" ADD CONSTRAINT "ideas_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."knowledge_documents" ADD CONSTRAINT "knowledge_documents_project_id_fkey" FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE SET NULL';
    EXECUTE 'ALTER TABLE public."knowledge_documents" ADD CONSTRAINT "knowledge_documents_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."learning_code_attempts" ADD CONSTRAINT "learning_code_attempts_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."learning_notes" ADD CONSTRAINT "learning_notes_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."learning_progress" ADD CONSTRAINT "learning_progress_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."learning_project_evidence" ADD CONSTRAINT "learning_project_evidence_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."learning_project_reviews" ADD CONSTRAINT "learning_project_reviews_reviewer_id_fkey" FOREIGN KEY (reviewer_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."learning_project_reviews" ADD CONSTRAINT "learning_project_reviews_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."process_diagrams" ADD CONSTRAINT "process_diagrams_project_id_fkey" FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE SET NULL';
    EXECUTE 'ALTER TABLE public."process_diagrams" ADD CONSTRAINT "process_diagrams_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."projects" ADD CONSTRAINT "projects_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."prompt_templates" ADD CONSTRAINT "prompt_templates_project_id_fkey" FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE SET NULL';
    EXECUTE 'ALTER TABLE public."prompt_templates" ADD CONSTRAINT "prompt_templates_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."relation_links" ADD CONSTRAINT "relation_links_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."report_histories" ADD CONSTRAINT "report_histories_template_id_fkey" FOREIGN KEY (template_id) REFERENCES report_templates(id) ON DELETE SET NULL';
    EXECUTE 'ALTER TABLE public."report_histories" ADD CONSTRAINT "report_histories_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."report_templates" ADD CONSTRAINT "report_templates_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."smart_reminders" ADD CONSTRAINT "smart_reminders_project_id_fkey" FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE SET NULL';
    EXECUTE 'ALTER TABLE public."smart_reminders" ADD CONSTRAINT "smart_reminders_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."tool_operation_logs" ADD CONSTRAINT "tool_operation_logs_input_file_id_fkey" FOREIGN KEY (input_file_id) REFERENCES files(id) ON DELETE SET NULL';
    EXECUTE 'ALTER TABLE public."tool_operation_logs" ADD CONSTRAINT "tool_operation_logs_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."user_profiles" ADD CONSTRAINT "user_profiles_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."work_plans" ADD CONSTRAINT "work_plans_project_id_fkey" FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE CASCADE';
    EXECUTE 'ALTER TABLE public."work_plans" ADD CONSTRAINT "work_plans_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE';
    EXECUTE 'CREATE INDEX idx_ai_logs_created_at ON public.ai_operation_logs USING btree (created_at)';
    EXECUTE 'CREATE INDEX idx_ai_logs_user_id ON public.ai_operation_logs USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_ai_providers_deleted_at ON public.ai_providers USING btree (deleted_at)';
    EXECUTE 'CREATE INDEX idx_ai_providers_user_id ON public.ai_providers USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_assistant_conversations_deleted_at ON public.assistant_conversations USING btree (deleted_at)';
    EXECUTE 'CREATE INDEX idx_assistant_conversations_updated_at ON public.assistant_conversations USING btree (updated_at)';
    EXECUTE 'CREATE INDEX idx_assistant_conversations_user_id ON public.assistant_conversations USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_assistant_messages_conversation_id ON public.assistant_messages USING btree (conversation_id)';
    EXECUTE 'CREATE INDEX idx_assistant_messages_created_at ON public.assistant_messages USING btree (created_at)';
    EXECUTE 'CREATE INDEX idx_assistant_messages_user_id ON public.assistant_messages USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_files_deleted_at ON public.files USING btree (deleted_at)';
    EXECUTE 'CREATE INDEX idx_files_project_id ON public.files USING btree (project_id)';
    EXECUTE 'CREATE INDEX idx_files_user_id ON public.files USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_ideas_deleted_at ON public.ideas USING btree (deleted_at)';
    EXECUTE 'CREATE INDEX idx_ideas_project_id ON public.ideas USING btree (project_id)';
    EXECUTE 'CREATE INDEX idx_ideas_user_id ON public.ideas USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_knowledge_deleted_at ON public.knowledge_documents USING btree (deleted_at)';
    EXECUTE 'CREATE INDEX idx_knowledge_project_id ON public.knowledge_documents USING btree (project_id)';
    EXECUTE 'CREATE INDEX idx_knowledge_user_id ON public.knowledge_documents USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_learning_code_attempts_user_content ON public.learning_code_attempts USING btree (user_id, content_type, content_slug, passed, created_at DESC)';
    EXECUTE 'CREATE INDEX idx_learning_notes_user_target ON public.learning_notes USING btree (user_id, target_type, target_slug)';
    EXECUTE 'CREATE INDEX idx_learning_progress_user_content ON public.learning_progress USING btree (user_id, content_type, content_slug)';
    EXECUTE 'CREATE INDEX idx_learning_progress_user_status ON public.learning_progress USING btree (user_id, status)';
    EXECUTE 'CREATE INDEX idx_learning_project_evidence_user_project ON public.learning_project_evidence USING btree (user_id, project_slug, created_at DESC)';
    EXECUTE 'CREATE INDEX idx_learning_project_reviews_user_project ON public.learning_project_reviews USING btree (user_id, project_slug, updated_at DESC)';
    EXECUTE 'CREATE INDEX idx_diagrams_deleted_at ON public.process_diagrams USING btree (deleted_at)';
    EXECUTE 'CREATE INDEX idx_diagrams_project_id ON public.process_diagrams USING btree (project_id)';
    EXECUTE 'CREATE INDEX idx_diagrams_user_id ON public.process_diagrams USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_projects_deleted_at ON public.projects USING btree (deleted_at)';
    EXECUTE 'CREATE INDEX idx_projects_user_id ON public.projects USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_prompts_deleted_at ON public.prompt_templates USING btree (deleted_at)';
    EXECUTE 'CREATE INDEX idx_prompts_project_id ON public.prompt_templates USING btree (project_id)';
    EXECUTE 'CREATE INDEX idx_prompts_user_id ON public.prompt_templates USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_relations_source ON public.relation_links USING btree (source_type, source_id)';
    EXECUTE 'CREATE INDEX idx_relations_target ON public.relation_links USING btree (target_type, target_id)';
    EXECUTE 'CREATE INDEX idx_relations_user_id ON public.relation_links USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_report_histories_created_at ON public.report_histories USING btree (created_at)';
    EXECUTE 'CREATE INDEX idx_report_histories_user_id ON public.report_histories USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_report_templates_deleted_at ON public.report_templates USING btree (deleted_at)';
    EXECUTE 'CREATE INDEX idx_report_templates_user_id ON public.report_templates USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_reminders_created_at ON public.smart_reminders USING btree (created_at)';
    EXECUTE 'CREATE INDEX idx_reminders_is_dismissed ON public.smart_reminders USING btree (is_dismissed)';
    EXECUTE 'CREATE INDEX idx_reminders_user_id ON public.smart_reminders USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_tool_logs_created_at ON public.tool_operation_logs USING btree (created_at)';
    EXECUTE 'CREATE INDEX idx_tool_logs_user_id ON public.tool_operation_logs USING btree (user_id)';
    EXECUTE 'CREATE INDEX idx_user_profiles_updated_at ON public.user_profiles USING btree (updated_at)';
    EXECUTE 'CREATE INDEX idx_work_plans_bug_severity ON public.work_plans USING btree (bug_severity) WHERE (type = ''bug''::text)';
    EXECUTE 'CREATE INDEX idx_work_plans_deleted_at ON public.work_plans USING btree (deleted_at)';
    EXECUTE 'CREATE INDEX idx_work_plans_due_date ON public.work_plans USING btree (due_date)';
    EXECUTE 'CREATE INDEX idx_work_plans_priority ON public.work_plans USING btree (priority)';
    EXECUTE 'CREATE INDEX idx_work_plans_project_id ON public.work_plans USING btree (project_id)';
    EXECUTE 'CREATE INDEX idx_work_plans_status ON public.work_plans USING btree (status)';
    EXECUTE 'CREATE INDEX idx_work_plans_type ON public.work_plans USING btree (type)';
    EXECUTE 'CREATE INDEX idx_work_plans_user_id ON public.work_plans USING btree (user_id)';
    EXECUTE 'ALTER TABLE public."ai_operation_logs" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."ai_operation_logs" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."ai_operation_logs" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."ai_providers" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."ai_providers" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."ai_providers" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."assistant_conversations" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."assistant_conversations" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."assistant_conversations" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."assistant_messages" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."assistant_messages" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."assistant_messages" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."files" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."files" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."files" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."ideas" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."ideas" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."ideas" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."knowledge_documents" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."knowledge_documents" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."knowledge_documents" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."learning_code_attempts" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."learning_code_attempts" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."learning_code_attempts" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."learning_notes" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."learning_notes" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."learning_notes" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."learning_progress" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."learning_progress" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."learning_progress" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."learning_project_evidence" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."learning_project_evidence" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."learning_project_evidence" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."learning_project_reviews" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."learning_project_reviews" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."learning_project_reviews" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."process_diagrams" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."process_diagrams" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."process_diagrams" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."projects" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."projects" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."projects" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."prompt_templates" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."prompt_templates" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."prompt_templates" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."relation_links" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."relation_links" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."relation_links" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."report_histories" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."report_histories" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."report_histories" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."report_templates" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."report_templates" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."report_templates" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."smart_reminders" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."smart_reminders" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."smart_reminders" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."tool_operation_logs" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."tool_operation_logs" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."tool_operation_logs" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."user_profiles" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."user_profiles" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."user_profiles" TO anon,authenticated,service_role';
    EXECUTE 'ALTER TABLE public."work_plans" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."work_plans" FROM PUBLIC,anon,authenticated,service_role';
    EXECUTE 'GRANT SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN ON TABLE public."work_plans" TO anon,authenticated,service_role';
    EXECUTE 'CREATE POLICY "用户只能访问自己的AI日志" ON public."ai_operation_logs" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的AI配置" ON public."ai_providers" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的小美对话" ON public."assistant_conversations" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的小美消息" ON public."assistant_messages" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的文件" ON public."files" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的灵感" ON public."ideas" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的知识库" ON public."knowledge_documents" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的代码练习" ON public."learning_code_attempts" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的学习笔记" ON public."learning_notes" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "reviewer accepts graduation projects" ON public."learning_progress" AS PERMISSIVE FOR INSERT TO PUBLIC WITH CHECK (((((auth.jwt() -> ''app_metadata''::text) ->> ''learning_reviewer''::text) = ''true''::text) AND (user_id <> auth.uid()) AND (content_type = ''project''::text) AND (status = ANY (ARRAY[''completed''::text, ''accepted''::text]))))';
    EXECUTE 'CREATE POLICY "reviewer reads learning progress" ON public."learning_progress" AS PERMISSIVE FOR SELECT TO PUBLIC USING ((((auth.jwt() -> ''app_metadata''::text) ->> ''learning_reviewer''::text) = ''true''::text))';
    EXECUTE 'CREATE POLICY "reviewer updates graduation projects" ON public."learning_progress" AS PERMISSIVE FOR UPDATE TO PUBLIC USING (((((auth.jwt() -> ''app_metadata''::text) ->> ''learning_reviewer''::text) = ''true''::text) AND (user_id <> auth.uid()) AND (content_type = ''project''::text))) WITH CHECK (((((auth.jwt() -> ''app_metadata''::text) ->> ''learning_reviewer''::text) = ''true''::text) AND (user_id <> auth.uid()) AND (content_type = ''project''::text) AND (status = ANY (ARRAY[''completed''::text, ''accepted''::text]))))';
    EXECUTE 'CREATE POLICY "用户删除自己的学习进度" ON public."learning_progress" AS PERMISSIVE FOR DELETE TO PUBLIC USING ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户新增自己的学习进度" ON public."learning_progress" AS PERMISSIVE FOR INSERT TO PUBLIC WITH CHECK (((auth.uid() = user_id) AND (status = ANY (ARRAY[''in_progress''::text, ''completed''::text]))))';
    EXECUTE 'CREATE POLICY "用户更新自己的学习进度" ON public."learning_progress" AS PERMISSIVE FOR UPDATE TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK (((auth.uid() = user_id) AND (status = ANY (ARRAY[''in_progress''::text, ''completed''::text]))))';
    EXECUTE 'CREATE POLICY "用户读取自己的学习进度" ON public."learning_progress" AS PERMISSIVE FOR SELECT TO PUBLIC USING ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "reviewer reads project evidence" ON public."learning_project_evidence" AS PERMISSIVE FOR SELECT TO PUBLIC USING ((((auth.jwt() -> ''app_metadata''::text) ->> ''learning_reviewer''::text) = ''true''::text))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的项目证据" ON public."learning_project_evidence" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "reviewer manages project reviews" ON public."learning_project_reviews" AS PERMISSIVE FOR ALL TO PUBLIC USING ((((auth.jwt() -> ''app_metadata''::text) ->> ''learning_reviewer''::text) = ''true''::text)) WITH CHECK (((((auth.jwt() -> ''app_metadata''::text) ->> ''learning_reviewer''::text) = ''true''::text) AND (reviewer_id = auth.uid())))';
    EXECUTE 'CREATE POLICY "用户读取自己的项目评审" ON public."learning_project_reviews" AS PERMISSIVE FOR SELECT TO PUBLIC USING ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的流程图" ON public."process_diagrams" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的项目" ON public."projects" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的Prompt" ON public."prompt_templates" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的关系" ON public."relation_links" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的报表历史" ON public."report_histories" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的报表模板" ON public."report_templates" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的提醒" ON public."smart_reminders" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的工具日志" ON public."tool_operation_logs" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的个人资料" ON public."user_profiles" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE POLICY "用户只能访问自己的工作计划" ON public."work_plans" AS PERMISSIVE FOR ALL TO PUBLIC USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id))';
    EXECUTE 'CREATE OR REPLACE FUNCTION public.rls_auto_enable()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''pg_catalog''
AS $function$
DECLARE
  cmd record;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN (''CREATE TABLE'', ''CREATE TABLE AS'', ''SELECT INTO'')
      AND object_type IN (''table'',''partitioned table'')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN (''public'') AND cmd.schema_name NOT IN (''pg_catalog'',''information_schema'') AND cmd.schema_name NOT LIKE ''pg_toast%'' AND cmd.schema_name NOT LIKE ''pg_temp%'' THEN
      BEGIN
        EXECUTE format(''alter table if exists %s enable row level security'', cmd.object_identity);
        RAISE LOG ''rls_auto_enable: enabled RLS on %'', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG ''rls_auto_enable: failed to enable RLS on %'', cmd.object_identity;
      END;
     ELSE
        RAISE LOG ''rls_auto_enable: skip % (either system schema or not in enforced list: %.)'', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$function$';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.rls_auto_enable() TO PUBLIC,anon,authenticated,service_role';
    IF NOT EXISTS (SELECT 1 FROM pg_event_trigger WHERE evtname='ensure_rls') THEN EXECUTE 'CREATE EVENT TRIGGER ensure_rls ON ddl_command_end WHEN TAG IN (''CREATE TABLE'',''CREATE TABLE AS'',''SELECT INTO'') EXECUTE FUNCTION public.rls_auto_enable()'; END IF;
  ELSE RAISE EXCEPTION 'XMZ_BASELINE_PARTIAL_APPLICATION';
  END IF;
END $baseline$;
COMMIT;
