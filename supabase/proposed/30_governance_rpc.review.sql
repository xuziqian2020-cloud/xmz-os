-- XMZADD 20261211 固定签名的知识治理RPC；所有写入随函数调用事务提交或整体回滚。
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';
-- PG17转移函数所有权要求新owner有临时CREATE，安装完成即收回。
GRANT CREATE ON SCHEMA public TO xmz_asset_publisher;
-- XMZADD 20261211 每次请求从实时Auth和私有登记反查owner及scope，绝不接受请求体owner。
CREATE FUNCTION private.request_context(p_scope text, p_publish boolean DEFAULT false) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE v_uid uuid := auth.uid(); v_client private.integration_clients%ROWTYPE; v_publisher boolean;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'XMZ_AUTH_REQUIRED' USING ERRCODE = '42501'; END IF;
  IF p_scope NOT IN ('knowledge:read','knowledge:submit','knowledge:feedback') THEN RAISE EXCEPTION 'XMZ_SCOPE_INVALID' USING ERRCODE = '42501'; END IF;
  IF private.is_tool_actor() THEN
    IF p_publish THEN RAISE EXCEPTION 'XMZ_HUMAN_REVIEW_REQUIRED' USING ERRCODE = '42501'; END IF;
    SELECT * INTO v_client FROM private.integration_clients WHERE actor_user_id = v_uid AND status = 'active' AND (expires_at IS NULL OR expires_at > statement_timestamp()) AND p_scope = ANY(scopes);
    IF NOT FOUND THEN RAISE EXCEPTION 'XMZ_TOOL_SCOPE_DENIED' USING ERRCODE = '42501'; END IF;
    RETURN jsonb_build_object('owner_user_id',v_client.owner_user_id,'actor_user_id',v_uid,'actor_kind','agent','actor_ref',v_client.client_id::text);
  END IF;
  SELECT coalesce(u.raw_app_meta_data ->> 'xmz_knowledge_publisher' = 'true',false) INTO v_publisher FROM auth.users u WHERE u.id = v_uid;
  IF NOT FOUND OR (p_publish AND NOT coalesce(v_publisher,false)) THEN RAISE EXCEPTION 'XMZ_PUBLISHER_REQUIRED' USING ERRCODE = '42501'; END IF;
  RETURN jsonb_build_object('owner_user_id',v_uid,'actor_user_id',v_uid,'actor_kind','human','actor_ref',NULL,'publisher',coalesce(v_publisher,false));
END $fn$;
REVOKE ALL ON FUNCTION private.request_context(text,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.request_context(text,boolean) TO xmz_asset_publisher;
COMMENT ON FUNCTION private.request_context(text,boolean) IS 'XMZADD 20261211 实时认证工具scope与人类发布资格。';
-- XMZADD 20261211 对获准JSONB快照计算SHA256，避免依赖未批准extension。
CREATE FUNCTION private.approved_hash(p_value jsonb) RETURNS text LANGUAGE sql IMMUTABLE SET search_path = '' AS $fn$
  SELECT encode(sha256(convert_to(p_value::text,'UTF8')),'hex');
$fn$;
REVOKE ALL ON FUNCTION private.approved_hash(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.approved_hash(jsonb) TO xmz_asset_publisher;
COMMENT ON FUNCTION private.approved_hash(jsonb) IS 'XMZADD 20261211 仅散列获准快照，不接受原始来源指纹。';
-- XMZADD 20261211 所有治理事件共用owner事务锁，使游标分配顺序等于提交顺序。
CREATE FUNCTION private.append_event(p_context jsonb, p_operation_id uuid, p_type text, p_asset_id uuid, p_revision bigint, p_details jsonb DEFAULT '{}'::jsonb) RETURNS bigint LANGUAGE plpgsql SET search_path = '' AS $fn$
DECLARE v_owner uuid := (p_context->>'owner_user_id')::uuid; v_seq bigint; v_ordinal integer;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('xmz-governance:' || v_owner::text,0));
  SELECT coalesce(max(change_seq),0) + 1 INTO v_seq FROM public.asset_audit_events WHERE user_id = v_owner;
  SELECT coalesce(max(event_ordinal),-1) + 1 INTO v_ordinal FROM public.asset_audit_events WHERE user_id = v_owner AND operation_id = p_operation_id;
  INSERT INTO public.asset_audit_events(user_id,change_seq,operation_id,event_ordinal,event_type,asset_id,revision,details,actor_kind,actor_user_id,actor_ref) VALUES(v_owner,v_seq,p_operation_id,v_ordinal,p_type,p_asset_id,p_revision,p_details,p_context->>'actor_kind',(p_context->>'actor_user_id')::uuid,p_context->>'actor_ref');
  RETURN v_seq;
END $fn$;
REVOKE ALL ON FUNCTION private.append_event(jsonb,uuid,text,uuid,bigint,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.append_event(jsonb,uuid,text,uuid,bigint,jsonb) TO xmz_asset_publisher;
COMMENT ON FUNCTION private.append_event(jsonb,uuid,text,uuid,bigint,jsonb) IS 'XMZADD 20261211 按owner事务锁追加不可变有序事件。';
-- XMZADD 20261211 索引化判断旧业务行是否已纳管，触发器不能因调用方RLS看不到registry而漏保护。
CREATE FUNCTION private.is_managed(p_kind text, p_id uuid) RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $fn$
BEGIN
  CASE p_kind
    WHEN 'project' THEN RETURN EXISTS (SELECT 1 FROM public.asset_registry WHERE project_id = p_id);
    WHEN 'work_plan' THEN RETURN EXISTS (SELECT 1 FROM public.asset_registry WHERE work_plan_id = p_id);
    WHEN 'knowledge' THEN RETURN EXISTS (SELECT 1 FROM public.asset_registry WHERE knowledge_document_id = p_id);
    WHEN 'prompt' THEN RETURN EXISTS (SELECT 1 FROM public.asset_registry WHERE prompt_template_id = p_id);
    WHEN 'file' THEN RETURN EXISTS (SELECT 1 FROM public.asset_registry WHERE file_id = p_id);
    WHEN 'diagram' THEN RETURN EXISTS (SELECT 1 FROM public.asset_registry WHERE process_diagram_id = p_id);
    WHEN 'report' THEN RETURN EXISTS (SELECT 1 FROM public.asset_registry WHERE report_history_id = p_id);
    ELSE RETURN false;
  END CASE;
END $fn$;
REVOKE ALL ON FUNCTION private.is_managed(text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.is_managed(text,uuid) TO authenticated,xmz_asset_publisher;
COMMENT ON FUNCTION private.is_managed(text,uuid) IS 'XMZADD 20261211 跨RLS可靠识别受版本治理的旧业务行。';
-- XMZADD 20261211 已纳管原文只能由可信发布current_user变更，拒绝session flag绕过。
CREATE FUNCTION private.protect_managed_body() RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $fn$
BEGIN
  IF current_user <> 'xmz_asset_publisher' AND private.is_managed(TG_ARGV[0],OLD.id) THEN
    -- 本人私有定位/人员备注不进入正式快照，保留原页面维护能力但不允许顺带改正文或owner。
    IF TG_OP='UPDATE' AND auth.uid()=OLD.user_id AND NOT private.is_tool_actor() THEN
      IF TG_ARGV[0]='project' AND (to_jsonb(NEW)-ARRAY['git_url','local_path','updated_at'])=(to_jsonb(OLD)-ARRAY['git_url','local_path','updated_at']) THEN RETURN NEW; END IF;
      IF TG_ARGV[0]='work_plan' AND (to_jsonb(NEW)-ARRAY['source_person','source_department','updated_at'])=(to_jsonb(OLD)-ARRAY['source_person','source_department','updated_at']) THEN RETURN NEW; END IF;
    END IF;
    RAISE EXCEPTION 'XMZ_MANAGED_ASSET_REQUIRES_PROPOSAL' USING ERRCODE = '42501';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION private.protect_managed_body() FROM PUBLIC,anon,authenticated;
COMMENT ON FUNCTION private.protect_managed_body() IS 'XMZADD 20261211 原表已纳管正文强制经过提案和审核。';
-- XMZADD 20261211 治理关系必须随审核事务维护，旧未纳管关系保留原写入能力。
CREATE FUNCTION private.protect_governed_relation() RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $fn$
BEGIN
  IF current_user <> 'xmz_asset_publisher' AND ((TG_OP <> 'INSERT' AND (OLD.governance_state = 'governed' OR OLD.source_asset_id IS NOT NULL OR OLD.target_asset_id IS NOT NULL OR OLD.target_source_id IS NOT NULL)) OR (TG_OP <> 'DELETE' AND (NEW.governance_state = 'governed' OR NEW.source_asset_id IS NOT NULL OR NEW.target_asset_id IS NOT NULL OR NEW.target_source_id IS NOT NULL))) THEN RAISE EXCEPTION 'XMZ_GOVERNED_RELATION_REQUIRES_PROPOSAL' USING ERRCODE = '42501'; END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END $fn$;
REVOKE ALL ON FUNCTION private.protect_governed_relation() FROM PUBLIC,anon,authenticated;
COMMENT ON FUNCTION private.protect_governed_relation() IS 'XMZADD 20261211 保护纳管关系端点和撤销墓碑。';
-- XMZADD 20261211 正式版本、永久编号和审计记录只能追加，发布角色也不可回写历史。
CREATE FUNCTION private.reject_history_mutation() RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $fn$
BEGIN RAISE EXCEPTION 'XMZ_APPEND_ONLY_HISTORY' USING ERRCODE = '42501'; END $fn$;
REVOKE ALL ON FUNCTION private.reject_history_mutation() FROM PUBLIC,anon,authenticated;
COMMENT ON FUNCTION private.reject_history_mutation() IS 'XMZADD 20261211 永久保留版本、编号、来源许可、反馈与审计历史。';
-- XMZADD 20261211 在事务结束检查当前版本指纹及有效范围证据，阻止只改registry的假发布。
CREATE FUNCTION private.check_published_consistency() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE v_asset public.asset_registry%ROWTYPE;
BEGIN
  SELECT * INTO v_asset FROM public.asset_registry WHERE id = NEW.id;
  IF v_asset.revision > 0 AND NOT EXISTS (SELECT 1 FROM public.asset_versions v WHERE v.user_id = v_asset.user_id AND v.asset_id = v_asset.id AND v.revision = v_asset.revision AND v.content_hash = v_asset.content_hash AND v.snapshot->>'review_state' = v_asset.review_state AND v.snapshot->>'publication_state' = v_asset.publication_state) THEN RAISE EXCEPTION 'XMZ_CURRENT_VERSION_MISMATCH'; END IF;
  IF v_asset.verification_state = 'verified_scope' AND NOT EXISTS (SELECT 1 FROM public.asset_evidence e WHERE e.user_id = v_asset.user_id AND e.asset_id = v_asset.id AND e.revoked_at IS NULL AND e.evidence_kind IN ('tested','observed') AND e.scope @> v_asset.scope) THEN RAISE EXCEPTION 'XMZ_SCOPE_EVIDENCE_REQUIRED'; END IF;
  RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION private.check_published_consistency() FROM PUBLIC,anon,authenticated;
COMMENT ON FUNCTION private.check_published_consistency() IS 'XMZADD 20261211 发布快照和验证证据必须在同一事务成立。';
CREATE CONSTRAINT TRIGGER asset_registry_consistency AFTER INSERT OR UPDATE ON public.asset_registry DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.check_published_consistency();
CREATE TRIGGER projects_managed_guard BEFORE UPDATE OR DELETE ON public.projects FOR EACH ROW EXECUTE FUNCTION private.protect_managed_body('project');
GRANT SELECT,INSERT,UPDATE ON public.projects TO xmz_asset_publisher;
CREATE POLICY projects_controlled_publish ON public.projects FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
CREATE TRIGGER work_plans_managed_guard BEFORE UPDATE OR DELETE ON public.work_plans FOR EACH ROW EXECUTE FUNCTION private.protect_managed_body('work_plan');
GRANT SELECT,INSERT,UPDATE ON public.work_plans TO xmz_asset_publisher;
CREATE POLICY work_plans_controlled_publish ON public.work_plans FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
CREATE TRIGGER knowledge_documents_managed_guard BEFORE UPDATE OR DELETE ON public.knowledge_documents FOR EACH ROW EXECUTE FUNCTION private.protect_managed_body('knowledge');
GRANT SELECT,INSERT,UPDATE ON public.knowledge_documents TO xmz_asset_publisher;
CREATE POLICY knowledge_documents_controlled_publish ON public.knowledge_documents FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
CREATE TRIGGER prompt_templates_managed_guard BEFORE UPDATE OR DELETE ON public.prompt_templates FOR EACH ROW EXECUTE FUNCTION private.protect_managed_body('prompt');
GRANT SELECT,INSERT,UPDATE ON public.prompt_templates TO xmz_asset_publisher;
CREATE POLICY prompt_templates_controlled_publish ON public.prompt_templates FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
CREATE TRIGGER files_managed_guard BEFORE UPDATE OR DELETE ON public.files FOR EACH ROW EXECUTE FUNCTION private.protect_managed_body('file');
GRANT SELECT,INSERT,UPDATE ON public.files TO xmz_asset_publisher;
CREATE POLICY files_controlled_publish ON public.files FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
CREATE TRIGGER process_diagrams_managed_guard BEFORE UPDATE OR DELETE ON public.process_diagrams FOR EACH ROW EXECUTE FUNCTION private.protect_managed_body('diagram');
GRANT SELECT,INSERT,UPDATE ON public.process_diagrams TO xmz_asset_publisher;
CREATE POLICY process_diagrams_controlled_publish ON public.process_diagrams FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
CREATE TRIGGER report_histories_managed_guard BEFORE UPDATE OR DELETE ON public.report_histories FOR EACH ROW EXECUTE FUNCTION private.protect_managed_body('report');
GRANT SELECT,INSERT,UPDATE ON public.report_histories TO xmz_asset_publisher;
CREATE POLICY report_histories_controlled_publish ON public.report_histories FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
GRANT SELECT,INSERT,UPDATE ON public.relation_links TO xmz_asset_publisher;
CREATE POLICY relation_links_controlled_publish ON public.relation_links FOR ALL TO xmz_asset_publisher USING (true) WITH CHECK (true);
CREATE TRIGGER relation_links_governed_guard BEFORE INSERT OR UPDATE OR DELETE ON public.relation_links FOR EACH ROW EXECUTE FUNCTION private.protect_governed_relation();
CREATE TRIGGER asset_versions_append_only BEFORE UPDATE OR DELETE ON public.asset_versions FOR EACH ROW EXECUTE FUNCTION private.reject_history_mutation();
CREATE TRIGGER asset_identifiers_append_only BEFORE UPDATE OR DELETE ON public.asset_identifiers FOR EACH ROW EXECUTE FUNCTION private.reject_history_mutation();
CREATE TRIGGER asset_source_catalog_append_only BEFORE UPDATE OR DELETE ON public.asset_source_catalog FOR EACH ROW EXECUTE FUNCTION private.reject_history_mutation();
CREATE TRIGGER asset_audit_events_append_only BEFORE UPDATE OR DELETE ON public.asset_audit_events FOR EACH ROW EXECUTE FUNCTION private.reject_history_mutation();
CREATE TRIGGER asset_feedback_append_only BEFORE UPDATE OR DELETE ON public.asset_feedback FOR EACH ROW EXECUTE FUNCTION private.reject_history_mutation();

-- XMZADD 20261211 所有正式读取共用字段白名单，避免通过详情猜UUID读取待审数据。
CREATE FUNCTION private.asset_dto(p_owner uuid, p_asset_id uuid, p_revision bigint, p_content boolean) RETURNS jsonb LANGUAGE sql STABLE SET search_path = '' AS $fn$
  SELECT jsonb_build_object(
    'asset_id',r.id,'entity_kind',r.entity_kind,'subtype',v.snapshot->>'subtype',
    'identifiers',coalesce((SELECT jsonb_agg(jsonb_build_object('namespace',i.namespace,'permanent_id',i.permanent_id,'identifier_role',i.identifier_role) ORDER BY i.namespace,i.permanent_id) FROM public.asset_identifiers i WHERE i.user_id = p_owner AND i.asset_id = r.id),'[]'::jsonb),
    'title',coalesce(v.snapshot->'body'->>'title',v.snapshot->'body'->>'name',v.snapshot->'body'->>'file_name',''),
    'summary',left(coalesce(v.snapshot->'body'->>'content',v.snapshot->'body'->>'description',v.snapshot->'body'->>'remark',v.snapshot->'body'->>'bug_symptom',''),400),
    'category',v.snapshot->'body'->'category','tags',coalesce(v.snapshot->'body'->'tags','[]'::jsonb),
    'project_id',v.snapshot->'body'->'project_id','review_state',v.snapshot->>'review_state','publication_state',v.snapshot->>'publication_state',
    'verification_state',v.snapshot->>'verification_state','scope',v.snapshot->'scope','details',v.snapshot->'details',
    'revision',v.revision,'content_hash',v.content_hash,'published_at',v.snapshot->'published_at','origin_context',v.snapshot->'origin_context','event_at',v.snapshot->'event_at',
    'sources',coalesce((SELECT jsonb_agg(jsonb_build_object('source_code',s.source_code,'display_label',s.display_label,'approved_summary',s.approved_summary,'evidence_code',e.evidence_code,'evidence_kind',e.evidence_kind,'summary',e.summary,'scope',e.scope) ORDER BY e.created_at,e.id) FROM public.asset_evidence e JOIN public.asset_source_catalog s ON s.user_id = e.user_id AND s.id = e.source_id WHERE e.user_id = p_owner AND e.asset_id = r.id AND e.revoked_at IS NULL AND (v.snapshot->'evidence_ids') @> jsonb_build_array(e.id)),'[]'::jsonb),
    'source','remote')
    || CASE WHEN p_content THEN jsonb_build_object('content',coalesce(v.snapshot->'body'->>'content',v.snapshot->'body'->>'description',v.snapshot->'body'->>'mermaid_content',v.snapshot->'body'->>'remark',''),'approved_fields',(v.snapshot->'body') - ARRAY['storage_path','local_path','git_url','source_person','source_department']) ELSE '{}'::jsonb END
  FROM public.asset_registry r JOIN public.asset_versions v ON v.user_id = r.user_id AND v.asset_id = r.id AND v.revision = coalesce(p_revision,r.revision)
  WHERE r.user_id = p_owner AND r.id = p_asset_id AND r.review_state = 'approved' AND r.publication_state = 'published'
    AND v.snapshot->>'review_state' = 'approved' AND v.snapshot->>'publication_state' = 'published';
$fn$;
REVOKE ALL ON FUNCTION private.asset_dto(uuid,uuid,bigint,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.asset_dto(uuid,uuid,bigint,boolean) TO xmz_asset_publisher;
COMMENT ON FUNCTION private.asset_dto(uuid,uuid,bigint,boolean) IS 'XMZADD 20261211 正式资产统一脱敏DTO白名单。';
-- XMZADD 20261211 跨七类正式资产提供字面量AND检索，中文短词与百分号均按原字匹配。
CREATE FUNCTION public.xmz_knowledge_search(p_query jsonb DEFAULT '{}'::jsonb) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE v_context jsonb := private.request_context('knowledge:read'); v_owner uuid := (v_context->>'owner_user_id')::uuid; v_keyword text; v_tokens text[]; v_limit integer; v_offset integer; v_content boolean; v_items jsonb; v_total bigint; v_key text; v_filter_project uuid; v_filter_asset uuid;
BEGIN
  IF NOT private.json_keys_allowed(p_query,ARRAY['keyword','entity_kind','subtype','category','project_id','software','software_version','verification_state','limit','offset','view','permanent_id','asset_id','literal']) OR octet_length(p_query::text) > 4096 THEN RAISE EXCEPTION 'XMZ_QUERY_INVALID' USING ERRCODE = '22023'; END IF;
  -- 文本筛选只接受JSON字符串，不能把对象、数组或null悄悄转成查询词。
  FOREACH v_key IN ARRAY ARRAY['keyword','entity_kind','subtype','category','project_id','software','software_version','verification_state','view','permanent_id','asset_id'] LOOP
    IF p_query ? v_key AND jsonb_typeof(p_query->v_key) IS DISTINCT FROM 'string' THEN RAISE EXCEPTION 'XMZ_QUERY_TEXT_TYPE_INVALID' USING ERRCODE = '22023'; END IF;
  END LOOP;
  -- 分页只接受有界JSON整数，拒绝字符串、小数和超过integer范围的输入。
  FOREACH v_key IN ARRAY ARRAY['limit','offset'] LOOP
    IF p_query ? v_key THEN
      IF jsonb_typeof(p_query->v_key) IS DISTINCT FROM 'number' OR (p_query->v_key)::text !~ '^(0|[1-9][0-9]*)$' THEN RAISE EXCEPTION 'XMZ_PAGE_TYPE_INVALID' USING ERRCODE = '22023'; END IF;
      IF (p_query->>v_key)::numeric < (CASE WHEN v_key = 'limit' THEN 1 ELSE 0 END) OR (p_query->>v_key)::numeric > (CASE WHEN v_key = 'limit' THEN 100 ELSE 10000 END) THEN RAISE EXCEPTION 'XMZ_PAGE_INVALID' USING ERRCODE = '22023'; END IF;
    END IF;
  END LOOP;
  -- UUID先经过字符串类型检查，再统一转换，错误不回显未经校验的载荷。
  BEGIN
    IF p_query ? 'project_id' THEN v_filter_project := (p_query->>'project_id')::uuid; END IF;
    IF p_query ? 'asset_id' THEN v_filter_asset := (p_query->>'asset_id')::uuid; END IF;
  EXCEPTION WHEN invalid_text_representation THEN RAISE EXCEPTION 'XMZ_QUERY_UUID_INVALID' USING ERRCODE = '22023';
  END;
  v_keyword := btrim(coalesce(p_query->>'keyword',''));
  IF length(v_keyword) > 256 THEN RAISE EXCEPTION 'XMZ_QUERY_INVALID' USING ERRCODE = '22023'; END IF;
  IF p_query ? 'literal' AND jsonb_typeof(p_query->'literal') IS DISTINCT FROM 'boolean' THEN RAISE EXCEPTION 'XMZ_LITERAL_INVALID' USING ERRCODE = '22023'; END IF;
  IF p_query ? 'view' AND p_query->>'view' NOT IN ('summary','content') THEN RAISE EXCEPTION 'XMZ_VIEW_INVALID' USING ERRCODE = '22023'; END IF;
  v_limit := coalesce((p_query->>'limit')::integer,30); v_offset := coalesce((p_query->>'offset')::integer,0); v_content := coalesce(p_query->>'view','summary') = 'content';
  IF v_limit < 1 OR v_limit > 100 OR v_offset < 0 OR v_offset > 10000 THEN RAISE EXCEPTION 'XMZ_PAGE_INVALID' USING ERRCODE = '22023'; END IF;
  v_tokens := CASE WHEN v_keyword = '' THEN ARRAY[]::text[] WHEN coalesce((p_query->>'literal')::boolean,false) THEN ARRAY[lower(v_keyword)] ELSE regexp_split_to_array(lower(v_keyword),'\s+') END;
  WITH candidates AS (
    SELECT r.*,v.snapshot,coalesce(v.snapshot->'body'->>'title',v.snapshot->'body'->>'name',v.snapshot->'body'->>'file_name','') AS title,
      coalesce(v.snapshot->'body'->>'content','') || ' ' || coalesce(v.snapshot->'body'->>'description','') || ' ' || coalesce(v.snapshot->'body'->>'bug_symptom','') || ' ' || coalesce(v.snapshot->'body'->>'bug_reason','') || ' ' || coalesce(v.snapshot->'body'->>'bug_solution','') || ' ' || coalesce(v.snapshot->'body'->>'mermaid_content','') || ' ' || coalesce(v.snapshot->'body'->>'remark','') AS approved_content,
      coalesce(v.snapshot->'body'->'tags','[]'::jsonb)::text AS tags_text,
      coalesce((SELECT string_agg(e.summary || ' ' || s.display_label || ' ' || coalesce(s.approved_summary,''),' ') FROM public.asset_evidence e JOIN public.asset_source_catalog s ON s.user_id = e.user_id AND s.id = e.source_id WHERE e.user_id = r.user_id AND e.asset_id = r.id AND e.revoked_at IS NULL),'') AS evidence_text,
      EXISTS(SELECT 1 FROM public.asset_identifiers i WHERE i.user_id = r.user_id AND i.asset_id = r.id AND i.permanent_id = v_keyword) AS exact_identifier
    FROM public.asset_registry r JOIN public.asset_versions v ON v.user_id = r.user_id AND v.asset_id = r.id AND v.revision = r.revision
    WHERE r.user_id = v_owner AND r.review_state = 'approved' AND r.publication_state = 'published' AND v.snapshot->>'review_state' = 'approved' AND v.snapshot->>'publication_state' = 'published'
      AND (NOT p_query ? 'asset_id' OR r.id = v_filter_asset)
      AND (NOT p_query ? 'entity_kind' OR r.entity_kind = p_query->>'entity_kind')
      AND (NOT p_query ? 'subtype' OR r.subtype = p_query->>'subtype')
      AND (NOT p_query ? 'category' OR v.snapshot->'body'->>'category' = p_query->>'category')
      AND (NOT p_query ? 'project_id' OR v.snapshot->'body'->>'project_id' = v_filter_project::text)
      AND (NOT p_query ? 'software' OR r.scope->>'software' = p_query->>'software')
      AND (NOT p_query ? 'software_version' OR r.scope->>'software_version' = p_query->>'software_version')
      AND (NOT p_query ? 'verification_state' OR r.verification_state = p_query->>'verification_state')
      AND (NOT p_query ? 'permanent_id' OR EXISTS (SELECT 1 FROM public.asset_identifiers i WHERE i.user_id = r.user_id AND i.asset_id = r.id AND i.permanent_id = p_query->>'permanent_id'))
  ), matched AS (
    SELECT c.*,
      CASE WHEN c.id::text = lower(v_keyword) OR c.exact_identifier THEN 1000 ELSE 0 END
      + CASE WHEN v_keyword <> '' AND strpos(lower(c.title),lower(v_keyword)) > 0 THEN 100 ELSE 0 END
      + CASE WHEN v_keyword <> '' AND strpos(lower(c.tags_text),lower(v_keyword)) > 0 THEN 80 ELSE 0 END
      + CASE WHEN v_keyword <> '' AND strpos(lower(c.approved_content),lower(v_keyword)) > 0 THEN 30 ELSE 0 END
      + CASE WHEN v_keyword <> '' AND strpos(lower(c.evidence_text),lower(v_keyword)) > 0 THEN 10 ELSE 0 END
      + CASE WHEN v_keyword <> '' AND strpos(lower(c.scope::text),lower(v_keyword)) > 0 THEN 5 ELSE 0 END
      + CASE WHEN c.verification_state = 'verified_scope' THEN 20 ELSE 0 END AS match_score
    FROM candidates c WHERE c.id::text = lower(v_keyword) OR c.exact_identifier OR NOT EXISTS (
      SELECT 1 FROM unnest(v_tokens) token WHERE strpos(lower(c.title || ' ' || c.tags_text || ' ' || c.approved_content || ' ' || c.evidence_text || ' ' || c.scope::text),token) = 0)
  ), page AS (SELECT * FROM matched ORDER BY match_score DESC,updated_at DESC,id LIMIT v_limit OFFSET v_offset)
  SELECT coalesce((SELECT jsonb_agg(private.asset_dto(v_owner,p.id,NULL,v_content) || jsonb_build_object('match_score',p.match_score,'match_reason',CASE WHEN p.exact_identifier OR p.id::text = lower(v_keyword) THEN 'exact_identifier' WHEN v_keyword = '' THEN 'approved_listing' WHEN coalesce((p_query->>'literal')::boolean,false) THEN 'literal' ELSE 'literal_and' END) ORDER BY p.match_score DESC,p.updated_at DESC,p.id) FROM page p),'[]'::jsonb),(SELECT count(*) FROM matched) INTO v_items,v_total;
  RETURN jsonb_build_object('items',v_items,'meta',jsonb_build_object('source','remote','query_mode',CASE WHEN coalesce((p_query->>'literal')::boolean,false) THEN 'literal' ELSE 'literal_and' END,'limit',v_limit,'offset',v_offset,'total',v_total,'has_more',v_offset + jsonb_array_length(v_items) < v_total,'view',CASE WHEN v_content THEN 'content' ELSE 'summary' END));
END $fn$;
ALTER FUNCTION public.xmz_knowledge_search(jsonb) OWNER TO xmz_asset_publisher;
REVOKE ALL ON FUNCTION public.xmz_knowledge_search(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.xmz_knowledge_search(jsonb) TO authenticated;
COMMENT ON FUNCTION public.xmz_knowledge_search(jsonb) IS 'XMZADD 20261211 owner范围正式资产字面量检索，统一白名单items/meta。';
-- XMZADD 20261211 指定版本仍须满足当前资产正式可见规则，归档资产不通过历史版绕过。
CREATE FUNCTION public.xmz_asset_detail(p_asset_id uuid, p_revision bigint DEFAULT NULL) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE v_context jsonb := private.request_context('knowledge:read'); v_result jsonb;
BEGIN
  IF p_revision IS NOT NULL AND p_revision < 1 THEN RAISE EXCEPTION 'XMZ_REVISION_INVALID' USING ERRCODE = '22023'; END IF;
  v_result := private.asset_dto((v_context->>'owner_user_id')::uuid,p_asset_id,p_revision,true);
  IF v_result IS NULL THEN RAISE EXCEPTION 'XMZ_ASSET_NOT_VISIBLE' USING ERRCODE = '42501'; END IF;
  RETURN jsonb_build_object('item',v_result,'meta',jsonb_build_object('source','remote'));
END $fn$;
ALTER FUNCTION public.xmz_asset_detail(uuid,bigint) OWNER TO xmz_asset_publisher;
REVOKE ALL ON FUNCTION public.xmz_asset_detail(uuid,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.xmz_asset_detail(uuid,bigint) TO authenticated;
COMMENT ON FUNCTION public.xmz_asset_detail(uuid,bigint) IS 'XMZADD 20261211 正式资产指定版本详情与搜索共用可见性。';

-- XMZADD 20261211 固定实体字段白名单，防止提交者注入owner、审核人和正式发布状态。
CREATE FUNCTION private.body_keys(p_kind text) RETURNS text[] LANGUAGE sql IMMUTABLE SET search_path = '' AS $fn$
  SELECT CASE p_kind
    WHEN 'project' THEN ARRAY['name','code','description','tech_stack','project_type','status']
    WHEN 'work_plan' THEN ARRAY['project_id','type','title','description','priority','status','progress','start_date','due_date','completed_at','requirement_background','acceptance_criteria','bug_severity','bug_symptom','bug_error_message','bug_reason','bug_solution','review_summary','tags','record_context','source_status','status_quality']
    WHEN 'knowledge' THEN ARRAY['project_id','title','content','category','tags','source']
    WHEN 'prompt' THEN ARRAY['project_id','title','content','model_scope','scene','version','rating','tags','is_favorite']
    WHEN 'file' THEN ARRAY['project_id','file_name','file_type','file_size','storage_path','remark']
    WHEN 'diagram' THEN ARRAY['project_id','title','description','mermaid_content','process_type','tags']
    WHEN 'report' THEN ARRAY['template_id','title','type','date_range','content','project_id','period_start','period_end','timezone','data_cutoff_at','coverage']
    ELSE NULL::text[] END;
$fn$;
REVOKE ALL ON FUNCTION private.body_keys(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.body_keys(text) TO xmz_asset_publisher;
COMMENT ON FUNCTION private.body_keys(text) IS 'XMZADD 20261211 七类原业务写入字段白名单。';

-- XMZUPDATE 20261211 严格核验JSON标量，永久编号和审核理由不得被隐式转为文本。
CREATE FUNCTION private.assert_payload_types(p_object jsonb, p_required text[], p_optional text[], p_nullable text[], p_integers text[]) RETURNS void LANGUAGE plpgsql SET search_path='' AS $fn$
DECLARE v_key text;
BEGIN
  IF jsonb_typeof(p_object) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'XMZ_OBJECT_TYPE_INVALID' USING ERRCODE='22023'; END IF;
  FOREACH v_key IN ARRAY p_required LOOP
    IF jsonb_typeof(p_object->v_key) IS DISTINCT FROM 'string' THEN RAISE EXCEPTION 'XMZ_TEXT_TYPE_INVALID' USING ERRCODE='22023'; END IF;
  END LOOP;
  FOREACH v_key IN ARRAY p_optional LOOP
    IF p_object ? v_key AND jsonb_typeof(p_object->v_key) IS DISTINCT FROM 'string' THEN RAISE EXCEPTION 'XMZ_TEXT_TYPE_INVALID' USING ERRCODE='22023'; END IF;
  END LOOP;
  FOREACH v_key IN ARRAY p_nullable LOOP
    IF p_object ? v_key AND jsonb_typeof(p_object->v_key) NOT IN ('string','null') THEN RAISE EXCEPTION 'XMZ_TEXT_TYPE_INVALID' USING ERRCODE='22023'; END IF;
  END LOOP;
  FOREACH v_key IN ARRAY p_integers LOOP
    IF p_object ? v_key AND (jsonb_typeof(p_object->v_key) IS DISTINCT FROM 'number' OR (p_object->v_key)::text !~ '^(0|[1-9][0-9]*)$' OR (p_object->>v_key)::numeric>9007199254740991) THEN RAISE EXCEPTION 'XMZ_INTEGER_TYPE_INVALID' USING ERRCODE='22023'; END IF;
  END LOOP;
END $fn$;
REVOKE ALL ON FUNCTION private.assert_payload_types(jsonb,text[],text[],text[],text[]) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.assert_payload_types(jsonb,text[],text[],text[],text[]) TO xmz_asset_publisher;
COMMENT ON FUNCTION private.assert_payload_types(jsonb,text[],text[],text[],text[]) IS 'XMZADD 20261211 拒绝JSON标量隐式转换与超出安全整数范围的版本。';

-- XMZADD 20261211 校验候选载荷边界，来源证据仅用获准摘要。
CREATE FUNCTION private.validate_proposal_payload(p_payload jsonb) RETURNS void LANGUAGE plpgsql SET search_path = '' AS $fn$
DECLARE v_kind text := p_payload->>'entity_kind'; v_action text := p_payload->>'proposal_kind'; v_item jsonb; v_pair record; v_body jsonb := coalesce(p_payload->'body','{}'::jsonb); v_governance jsonb := coalesce(p_payload->'governance','{}'::jsonb);
BEGIN
  PERFORM private.assert_payload_types(p_payload,ARRAY['proposal_kind','entity_kind','reason'],ARRAY['target_asset_id','existing_entity_id'],ARRAY[]::text[],ARRAY['base_revision']);
  IF NOT private.json_keys_allowed(p_payload,ARRAY['proposal_kind','entity_kind','target_asset_id','base_revision','existing_entity_id','reason','body','governance','identifiers','evidence','link','merge']) OR octet_length(p_payload::text) > 65536 OR nullif(btrim(p_payload->>'reason'),'') IS NULL OR length(p_payload->>'reason') > 2000 OR private.body_keys(v_kind) IS NULL OR v_action NOT IN ('create','update','archive','link','merge') THEN RAISE EXCEPTION 'XMZ_PROPOSAL_INVALID' USING ERRCODE = '22023'; END IF;
  IF v_action = 'create' THEN
    IF nullif(p_payload->>'target_asset_id','') IS NOT NULL OR coalesce((p_payload->>'base_revision')::bigint,0) <> 0 THEN RAISE EXCEPTION 'XMZ_CREATE_TARGET_INVALID'; END IF;
  ELSIF nullif(p_payload->>'target_asset_id','') IS NULL OR p_payload->>'base_revision' IS NULL OR (p_payload->>'base_revision')::bigint < 0 OR p_payload ? 'existing_entity_id' THEN RAISE EXCEPTION 'XMZ_TARGET_REVISION_REQUIRED'; END IF;
  IF NOT private.json_keys_allowed(v_body,private.body_keys(v_kind)) OR NOT private.json_keys_allowed(v_governance,ARRAY['subtype','scope','details','origin_context','event_at','verification_request']) OR NOT private.valid_asset_shape(v_kind,v_governance->>'subtype',coalesce(v_governance->'scope','{}'::jsonb),coalesce(v_governance->'details','{}'::jsonb)) THEN RAISE EXCEPTION 'XMZ_FIELD_NOT_ALLOWED'; END IF;
  PERFORM private.assert_payload_types(v_governance,ARRAY[]::text[],ARRAY['origin_context','verification_request'],ARRAY['subtype','event_at'],ARRAY[]::text[]);
  IF coalesce(v_governance->'details','{}'::jsonb) ? 'canonical_asset_id' THEN RAISE EXCEPTION 'XMZ_CANONICAL_LINK_REQUIRES_MERGE'; END IF;
  IF v_governance ? 'origin_context' AND v_governance->>'origin_context' NOT IN ('current','historical','legacy_unknown') THEN RAISE EXCEPTION 'XMZ_CONTEXT_INVALID'; END IF;
  IF v_governance ? 'verification_request' AND v_governance->>'verification_request' NOT IN ('unverified','verified_scope','contradicted','stale') THEN RAISE EXCEPTION 'XMZ_VERIFICATION_REQUEST_INVALID'; END IF;
  IF v_action NOT IN ('create','update') AND (v_body <> '{}'::jsonb OR v_governance <> '{}'::jsonb OR p_payload ? 'identifiers' OR p_payload ? 'evidence') THEN RAISE EXCEPTION 'XMZ_ACTION_FIELDS_INVALID'; END IF;
  IF v_action <> 'link' AND p_payload ? 'link' OR v_action <> 'merge' AND p_payload ? 'merge' THEN RAISE EXCEPTION 'XMZ_ACTION_PAYLOAD_INVALID'; END IF;
  FOR v_pair IN SELECT key,value FROM jsonb_each(v_body) LOOP
    IF v_pair.value = 'null'::jsonb THEN CONTINUE; END IF;
    IF v_pair.key IN ('tags','tech_stack') THEN
      IF jsonb_typeof(v_pair.value) <> 'array' THEN RAISE EXCEPTION 'XMZ_ARRAY_INVALID'; END IF;
      IF jsonb_array_length(v_pair.value) > 200 OR EXISTS (SELECT 1 FROM jsonb_array_elements(v_pair.value) a WHERE jsonb_typeof(a) <> 'string') THEN RAISE EXCEPTION 'XMZ_ARRAY_INVALID'; END IF;
    ELSIF v_pair.key IN ('progress','rating','file_size') THEN
      IF jsonb_typeof(v_pair.value) <> 'number' OR v_pair.value::text !~ '^(0|[1-9][0-9]*)$' THEN RAISE EXCEPTION 'XMZ_NUMBER_INVALID'; END IF;
    ELSIF v_pair.key = 'is_favorite' THEN
      IF jsonb_typeof(v_pair.value) <> 'boolean' THEN RAISE EXCEPTION 'XMZ_BOOLEAN_INVALID'; END IF;
    ELSIF v_pair.key = 'coverage' THEN
      IF jsonb_typeof(v_pair.value) <> 'object' THEN RAISE EXCEPTION 'XMZ_COVERAGE_INVALID'; END IF;
    ELSIF jsonb_typeof(v_pair.value) <> 'string' THEN RAISE EXCEPTION 'XMZ_TEXT_INVALID'; END IF;
  END LOOP;
  IF p_payload ? 'identifiers' THEN
    IF jsonb_typeof(p_payload->'identifiers') <> 'array' THEN RAISE EXCEPTION 'XMZ_IDENTIFIERS_INVALID'; END IF;
    IF jsonb_array_length(p_payload->'identifiers') > 50 THEN RAISE EXCEPTION 'XMZ_IDENTIFIERS_LIMIT'; END IF;
    FOR v_item IN SELECT value FROM jsonb_array_elements(p_payload->'identifiers') LOOP
      PERFORM private.assert_payload_types(v_item,ARRAY['namespace','permanent_id'],ARRAY['identifier_role'],ARRAY[]::text[],ARRAY[]::text[]);
      IF NOT private.json_keys_allowed(v_item,ARRAY['namespace','permanent_id','identifier_role']) OR nullif(btrim(v_item->>'namespace'),'') IS NULL OR nullif(btrim(v_item->>'permanent_id'),'') IS NULL OR v_item->>'permanent_id' ~* '^(SRC|LOC)-' OR length(v_item->>'permanent_id') > 200 OR length(v_item->>'namespace') > 100 OR coalesce(v_item->>'identifier_role','alias') NOT IN ('primary','alias') THEN RAISE EXCEPTION 'XMZ_IDENTIFIER_INVALID'; END IF;
    END LOOP;
  END IF;
  IF p_payload ? 'evidence' THEN
    IF jsonb_typeof(p_payload->'evidence') <> 'array' THEN RAISE EXCEPTION 'XMZ_EVIDENCE_INVALID'; END IF;
    IF jsonb_array_length(p_payload->'evidence') > 50 THEN RAISE EXCEPTION 'XMZ_EVIDENCE_LIMIT'; END IF;
    FOR v_item IN SELECT value FROM jsonb_array_elements(p_payload->'evidence') LOOP
      PERFORM private.assert_payload_types(v_item,ARRAY['source_id','evidence_code','evidence_kind','summary'],ARRAY[]::text[],ARRAY['evidence_at'],ARRAY[]::text[]);
      IF NOT private.json_keys_allowed(v_item,ARRAY['source_id','evidence_code','evidence_kind','summary','evidence_at','scope']) OR nullif(btrim(v_item->>'evidence_code'),'') IS NULL OR v_item->>'evidence_code' ~* '^(SRC|LOC)-' OR nullif(btrim(v_item->>'summary'),'') IS NULL OR v_item->>'source_id' IS NULL OR v_item->>'evidence_kind' NOT IN ('reported','tested','observed','counterexample','reference') OR NOT private.valid_asset_shape(v_kind,NULL,coalesce(v_item->'scope','{}'::jsonb),'{}'::jsonb) THEN RAISE EXCEPTION 'XMZ_EVIDENCE_INVALID'; END IF;
    END LOOP;
  END IF;
  IF v_action = 'link' THEN
    v_item := p_payload->'link';
    PERFORM private.assert_payload_types(v_item,ARRAY[]::text[],ARRAY['target_asset_id','target_source_id','relation_type','revoked_relation_id'],ARRAY[]::text[],ARRAY[]::text[]);
    IF v_item IS NULL OR NOT private.json_keys_allowed(v_item,ARRAY['target_asset_id','target_source_id','relation_type','revoked_relation_id']) OR (v_item ? 'revoked_relation_id' AND num_nonnulls(v_item->>'target_asset_id',v_item->>'target_source_id',v_item->>'relation_type') <> 0) OR (NOT v_item ? 'revoked_relation_id' AND (num_nonnulls(v_item->>'target_asset_id',v_item->>'target_source_id') <> 1 OR coalesce(v_item->>'relation_type','') NOT IN ('related_to','depends_on','derived_from','supports','contradicts','documents','uses','references'))) THEN RAISE EXCEPTION 'XMZ_LINK_INVALID'; END IF;
  END IF;
  IF v_action='merge' THEN PERFORM private.assert_payload_types(p_payload->'merge',ARRAY['target_asset_id'],ARRAY[]::text[],ARRAY[]::text[],ARRAY[]::text[]); END IF;
  IF v_action = 'merge' AND (NOT private.json_keys_allowed(p_payload->'merge',ARRAY['target_asset_id']) OR p_payload->'merge'->>'target_asset_id' IS NULL) THEN RAISE EXCEPTION 'XMZ_MERGE_TARGET_REQUIRED'; END IF;
END $fn$;
REVOKE ALL ON FUNCTION private.validate_proposal_payload(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.validate_proposal_payload(jsonb) TO xmz_asset_publisher;
COMMENT ON FUNCTION private.validate_proposal_payload(jsonb) IS 'XMZADD 20261211 拒绝越界字段、系统状态、超限正文与原始来源定位。';
-- XMZADD 20261211 从原业务表读取受控字段，不将私有项目路径或人员信息复制进正式版本。
CREATE FUNCTION private.read_business_body(p_kind text, p_owner uuid, p_id uuid) RETURNS jsonb LANGUAGE plpgsql SET search_path = '' AS $fn$
DECLARE v_body jsonb;
BEGIN
  CASE p_kind
    WHEN 'project' THEN SELECT jsonb_build_object('name',b.name,'code',b.code,'description',b.description,'tech_stack',b.tech_stack,'project_type',b.project_type,'status',b.status) INTO v_body FROM public.projects b WHERE b.user_id = p_owner AND b.id = p_id FOR UPDATE;
    WHEN 'work_plan' THEN SELECT jsonb_build_object('project_id',b.project_id,'type',b.type,'title',b.title,'description',b.description,'priority',b.priority,'status',b.status,'progress',b.progress,'start_date',b.start_date,'due_date',b.due_date,'completed_at',b.completed_at,'requirement_background',b.requirement_background,'acceptance_criteria',b.acceptance_criteria,'bug_severity',b.bug_severity,'bug_symptom',b.bug_symptom,'bug_error_message',b.bug_error_message,'bug_reason',b.bug_reason,'bug_solution',b.bug_solution,'review_summary',b.review_summary,'tags',b.tags,'record_context',b.record_context,'source_status',b.source_status,'status_quality',b.status_quality) INTO v_body FROM public.work_plans b WHERE b.user_id = p_owner AND b.id = p_id FOR UPDATE;
    WHEN 'knowledge' THEN SELECT jsonb_build_object('project_id',b.project_id,'title',b.title,'content',b.content,'category',b.category,'tags',b.tags,'source',b.source) INTO v_body FROM public.knowledge_documents b WHERE b.user_id = p_owner AND b.id = p_id FOR UPDATE;
    WHEN 'prompt' THEN SELECT jsonb_build_object('project_id',b.project_id,'title',b.title,'content',b.content,'model_scope',b.model_scope,'scene',b.scene,'version',b.version,'rating',b.rating,'tags',b.tags,'is_favorite',b.is_favorite) INTO v_body FROM public.prompt_templates b WHERE b.user_id = p_owner AND b.id = p_id FOR UPDATE;
    WHEN 'file' THEN SELECT jsonb_build_object('project_id',b.project_id,'file_name',b.file_name,'file_type',b.file_type,'file_size',b.file_size,'storage_path',b.storage_path,'remark',b.remark) INTO v_body FROM public.files b WHERE b.user_id = p_owner AND b.id = p_id FOR UPDATE;
    WHEN 'diagram' THEN SELECT jsonb_build_object('project_id',b.project_id,'title',b.title,'description',b.description,'mermaid_content',b.mermaid_content,'process_type',b.process_type,'tags',b.tags) INTO v_body FROM public.process_diagrams b WHERE b.user_id = p_owner AND b.id = p_id FOR UPDATE;
    WHEN 'report' THEN SELECT jsonb_build_object('template_id',b.template_id,'title',b.title,'type',b.type,'date_range',b.date_range,'content',b.content,'project_id',b.project_id,'period_start',b.period_start,'period_end',b.period_end,'timezone',b.timezone,'data_cutoff_at',b.data_cutoff_at,'coverage',b.coverage) INTO v_body FROM public.report_histories b WHERE b.user_id = p_owner AND b.id = p_id FOR UPDATE;
    ELSE RAISE EXCEPTION 'XMZ_ENTITY_KIND_INVALID';
  END CASE;
  IF v_body IS NULL THEN RAISE EXCEPTION 'XMZ_ENTITY_NOT_OWNED' USING ERRCODE = '42501'; END IF;
  RETURN v_body;
END $fn$;
REVOKE ALL ON FUNCTION private.read_business_body(text,uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.read_business_body(text,uuid,uuid) TO xmz_asset_publisher;
COMMENT ON FUNCTION private.read_business_body(text,uuid,uuid) IS 'XMZADD 20261211 锁定原业务行并读取获准字段。';

-- XMZADD 20261211 代理及人类提交只形成pending提案，同operation载荷不一致时拒绝覆盖。
CREATE FUNCTION public.xmz_submit_proposal(p_payload jsonb, p_operation_id uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE v_context jsonb := private.request_context('knowledge:submit'); v_owner uuid := (v_context->>'owner_user_id')::uuid; v_hash text; v_proposal public.asset_proposals%ROWTYPE; v_asset public.asset_registry%ROWTYPE; v_target uuid := nullif(p_payload->>'target_asset_id','')::uuid;
BEGIN
  IF p_operation_id IS NULL THEN RAISE EXCEPTION 'XMZ_OPERATION_ID_REQUIRED' USING ERRCODE = '22023'; END IF;
  PERFORM private.validate_proposal_payload(p_payload);
  IF v_context->>'actor_kind' = 'agent' AND p_payload ? 'existing_entity_id' THEN RAISE EXCEPTION 'XMZ_HUMAN_REGISTRATION_REQUIRED' USING ERRCODE = '42501'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('xmz-governance:' || v_owner::text,0));
  v_hash := private.approved_hash(p_payload);
  SELECT * INTO v_proposal FROM public.asset_proposals WHERE user_id = v_owner AND operation_id = p_operation_id;
  IF FOUND THEN
    IF v_proposal.payload_hash <> v_hash THEN RAISE EXCEPTION 'XMZ_OPERATION_PAYLOAD_CONFLICT' USING ERRCODE = '23505'; END IF;
    RETURN jsonb_build_object('proposal_id',v_proposal.id,'state',v_proposal.state,'base_revision',v_proposal.base_revision,'applied_revision',v_proposal.applied_revision,'idempotent',true);
  END IF;
  IF v_target IS NOT NULL THEN
    SELECT * INTO v_asset FROM public.asset_registry WHERE user_id = v_owner AND id = v_target;
    IF NOT FOUND OR v_asset.entity_kind <> p_payload->>'entity_kind' OR (v_context->>'actor_kind' = 'agent' AND (v_asset.review_state <> 'approved' OR v_asset.publication_state <> 'published')) THEN RAISE EXCEPTION 'XMZ_TARGET_NOT_VISIBLE' USING ERRCODE = '42501'; END IF;
  END IF;
  INSERT INTO public.asset_proposals(user_id,target_asset_id,base_revision,proposal_kind,entity_kind,payload,payload_hash,reason,operation_id,actor_kind,actor_user_id,actor_ref) VALUES(v_owner,v_target,coalesce((p_payload->>'base_revision')::bigint,0),p_payload->>'proposal_kind',p_payload->>'entity_kind',p_payload,v_hash,p_payload->>'reason',p_operation_id,v_context->>'actor_kind',(v_context->>'actor_user_id')::uuid,v_context->>'actor_ref') RETURNING * INTO v_proposal;
  PERFORM private.append_event(v_context,p_operation_id,'proposal_submitted',v_target,NULL,jsonb_build_object('proposal_id',v_proposal.id));
  RETURN jsonb_build_object('proposal_id',v_proposal.id,'state','pending','base_revision',v_proposal.base_revision,'applied_revision',NULL,'idempotent',false);
END $fn$;
ALTER FUNCTION public.xmz_submit_proposal(jsonb,uuid) OWNER TO xmz_asset_publisher;
REVOKE ALL ON FUNCTION public.xmz_submit_proposal(jsonb,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.xmz_submit_proposal(jsonb,uuid) TO authenticated;
COMMENT ON FUNCTION public.xmz_submit_proposal(jsonb,uuid) IS 'XMZADD 20261211 幂等接收获准候选，普通工具永远不能直接发布。';

-- XMZADD 20261211 仅通过静态CASE更新七类原表，不接受表名、列名或任意SQL参数。
CREATE FUNCTION private.write_business_body(p_kind text, p_owner uuid, p_id uuid, p_body jsonb, p_new boolean, p_archive boolean) RETURNS void LANGUAGE plpgsql SET search_path = '' AS $fn$
BEGIN
  CASE p_kind
    WHEN 'project' THEN
      IF p_new THEN
        INSERT INTO public.projects(id,user_id,name,code,description,tech_stack,project_type,status,created_at,updated_at) VALUES(p_id,p_owner,p_body->>'name',p_body->>'code',p_body->>'description',CASE WHEN p_body->'tech_stack' IS NULL OR p_body->'tech_stack' = 'null'::jsonb THEN NULL ELSE ARRAY(SELECT jsonb_array_elements_text(p_body->'tech_stack')) END,p_body->>'project_type',p_body->>'status',clock_timestamp(),clock_timestamp());
      ELSE
        UPDATE public.projects SET name = p_body->>'name',code = p_body->>'code',description = p_body->>'description',tech_stack = CASE WHEN p_body->'tech_stack' IS NULL OR p_body->'tech_stack' = 'null'::jsonb THEN NULL ELSE ARRAY(SELECT jsonb_array_elements_text(p_body->'tech_stack')) END,project_type = p_body->>'project_type',status = p_body->>'status',updated_at = clock_timestamp(),deleted_at = CASE WHEN p_archive THEN clock_timestamp() ELSE NULL END WHERE user_id = p_owner AND id = p_id;
        IF NOT FOUND THEN RAISE EXCEPTION 'XMZ_ENTITY_NOT_OWNED'; END IF;
      END IF;
    WHEN 'work_plan' THEN
      IF p_new THEN
        INSERT INTO public.work_plans(id,user_id,project_id,type,title,description,priority,status,progress,start_date,due_date,completed_at,requirement_background,acceptance_criteria,bug_severity,bug_symptom,bug_error_message,bug_reason,bug_solution,review_summary,tags,record_context,source_status,status_quality,created_at,updated_at) VALUES(p_id,p_owner,nullif(p_body->>'project_id','')::uuid,p_body->>'type',p_body->>'title',p_body->>'description',p_body->>'priority',p_body->>'status',nullif(p_body->>'progress','')::integer,nullif(p_body->>'start_date','')::date,nullif(p_body->>'due_date','')::date,nullif(p_body->>'completed_at','')::timestamptz,p_body->>'requirement_background',p_body->>'acceptance_criteria',p_body->>'bug_severity',p_body->>'bug_symptom',p_body->>'bug_error_message',p_body->>'bug_reason',p_body->>'bug_solution',p_body->>'review_summary',CASE WHEN p_body->'tags' IS NULL OR p_body->'tags' = 'null'::jsonb THEN NULL ELSE ARRAY(SELECT jsonb_array_elements_text(p_body->'tags')) END,p_body->>'record_context',p_body->>'source_status',p_body->>'status_quality',clock_timestamp(),clock_timestamp());
      ELSE
        UPDATE public.work_plans SET project_id = nullif(p_body->>'project_id','')::uuid,type = p_body->>'type',title = p_body->>'title',description = p_body->>'description',priority = p_body->>'priority',status = p_body->>'status',progress = nullif(p_body->>'progress','')::integer,start_date = nullif(p_body->>'start_date','')::date,due_date = nullif(p_body->>'due_date','')::date,completed_at = nullif(p_body->>'completed_at','')::timestamptz,requirement_background = p_body->>'requirement_background',acceptance_criteria = p_body->>'acceptance_criteria',bug_severity = p_body->>'bug_severity',bug_symptom = p_body->>'bug_symptom',bug_error_message = p_body->>'bug_error_message',bug_reason = p_body->>'bug_reason',bug_solution = p_body->>'bug_solution',review_summary = p_body->>'review_summary',tags = CASE WHEN p_body->'tags' IS NULL OR p_body->'tags' = 'null'::jsonb THEN NULL ELSE ARRAY(SELECT jsonb_array_elements_text(p_body->'tags')) END,record_context = p_body->>'record_context',source_status = p_body->>'source_status',status_quality = p_body->>'status_quality',updated_at = clock_timestamp(),deleted_at = CASE WHEN p_archive THEN clock_timestamp() ELSE NULL END WHERE user_id = p_owner AND id = p_id;
        IF NOT FOUND THEN RAISE EXCEPTION 'XMZ_ENTITY_NOT_OWNED'; END IF;
      END IF;
    WHEN 'knowledge' THEN
      IF p_new THEN
        INSERT INTO public.knowledge_documents(id,user_id,project_id,title,content,category,tags,source,created_at,updated_at) VALUES(p_id,p_owner,nullif(p_body->>'project_id','')::uuid,p_body->>'title',p_body->>'content',p_body->>'category',CASE WHEN p_body->'tags' IS NULL OR p_body->'tags' = 'null'::jsonb THEN NULL ELSE ARRAY(SELECT jsonb_array_elements_text(p_body->'tags')) END,p_body->>'source',clock_timestamp(),clock_timestamp());
      ELSE
        UPDATE public.knowledge_documents SET project_id = nullif(p_body->>'project_id','')::uuid,title = p_body->>'title',content = p_body->>'content',category = p_body->>'category',tags = CASE WHEN p_body->'tags' IS NULL OR p_body->'tags' = 'null'::jsonb THEN NULL ELSE ARRAY(SELECT jsonb_array_elements_text(p_body->'tags')) END,source = p_body->>'source',updated_at = clock_timestamp(),deleted_at = CASE WHEN p_archive THEN clock_timestamp() ELSE NULL END WHERE user_id = p_owner AND id = p_id;
        IF NOT FOUND THEN RAISE EXCEPTION 'XMZ_ENTITY_NOT_OWNED'; END IF;
      END IF;
    WHEN 'prompt' THEN
      IF p_new THEN
        INSERT INTO public.prompt_templates(id,user_id,project_id,title,content,model_scope,scene,version,rating,tags,is_favorite,created_at,updated_at) VALUES(p_id,p_owner,nullif(p_body->>'project_id','')::uuid,p_body->>'title',p_body->>'content',p_body->>'model_scope',p_body->>'scene',p_body->>'version',nullif(p_body->>'rating','')::integer,CASE WHEN p_body->'tags' IS NULL OR p_body->'tags' = 'null'::jsonb THEN NULL ELSE ARRAY(SELECT jsonb_array_elements_text(p_body->'tags')) END,nullif(p_body->>'is_favorite','')::boolean,clock_timestamp(),clock_timestamp());
      ELSE
        UPDATE public.prompt_templates SET project_id = nullif(p_body->>'project_id','')::uuid,title = p_body->>'title',content = p_body->>'content',model_scope = p_body->>'model_scope',scene = p_body->>'scene',version = p_body->>'version',rating = nullif(p_body->>'rating','')::integer,tags = CASE WHEN p_body->'tags' IS NULL OR p_body->'tags' = 'null'::jsonb THEN NULL ELSE ARRAY(SELECT jsonb_array_elements_text(p_body->'tags')) END,is_favorite = nullif(p_body->>'is_favorite','')::boolean,updated_at = clock_timestamp(),deleted_at = CASE WHEN p_archive THEN clock_timestamp() ELSE NULL END WHERE user_id = p_owner AND id = p_id;
        IF NOT FOUND THEN RAISE EXCEPTION 'XMZ_ENTITY_NOT_OWNED'; END IF;
      END IF;
    WHEN 'file' THEN
      IF p_new THEN
        INSERT INTO public.files(id,user_id,project_id,file_name,file_type,file_size,storage_path,remark,created_at,updated_at) VALUES(p_id,p_owner,nullif(p_body->>'project_id','')::uuid,p_body->>'file_name',p_body->>'file_type',nullif(p_body->>'file_size','')::bigint,p_body->>'storage_path',p_body->>'remark',clock_timestamp(),clock_timestamp());
      ELSE
        UPDATE public.files SET project_id = nullif(p_body->>'project_id','')::uuid,file_name = p_body->>'file_name',file_type = p_body->>'file_type',file_size = nullif(p_body->>'file_size','')::bigint,storage_path = p_body->>'storage_path',remark = p_body->>'remark',updated_at = clock_timestamp(),deleted_at = CASE WHEN p_archive THEN clock_timestamp() ELSE NULL END WHERE user_id = p_owner AND id = p_id;
        IF NOT FOUND THEN RAISE EXCEPTION 'XMZ_ENTITY_NOT_OWNED'; END IF;
      END IF;
    WHEN 'diagram' THEN
      IF p_new THEN
        INSERT INTO public.process_diagrams(id,user_id,project_id,title,description,mermaid_content,process_type,tags,created_at,updated_at) VALUES(p_id,p_owner,nullif(p_body->>'project_id','')::uuid,p_body->>'title',p_body->>'description',p_body->>'mermaid_content',p_body->>'process_type',CASE WHEN p_body->'tags' IS NULL OR p_body->'tags' = 'null'::jsonb THEN NULL ELSE ARRAY(SELECT jsonb_array_elements_text(p_body->'tags')) END,clock_timestamp(),clock_timestamp());
      ELSE
        UPDATE public.process_diagrams SET project_id = nullif(p_body->>'project_id','')::uuid,title = p_body->>'title',description = p_body->>'description',mermaid_content = p_body->>'mermaid_content',process_type = p_body->>'process_type',tags = CASE WHEN p_body->'tags' IS NULL OR p_body->'tags' = 'null'::jsonb THEN NULL ELSE ARRAY(SELECT jsonb_array_elements_text(p_body->'tags')) END,updated_at = clock_timestamp(),deleted_at = CASE WHEN p_archive THEN clock_timestamp() ELSE NULL END WHERE user_id = p_owner AND id = p_id;
        IF NOT FOUND THEN RAISE EXCEPTION 'XMZ_ENTITY_NOT_OWNED'; END IF;
      END IF;
    WHEN 'report' THEN
      IF p_new THEN
        INSERT INTO public.report_histories(id,user_id,template_id,title,type,date_range,content,project_id,period_start,period_end,timezone,data_cutoff_at,coverage) VALUES(p_id,p_owner,nullif(p_body->>'template_id','')::uuid,p_body->>'title',p_body->>'type',p_body->>'date_range',p_body->>'content',nullif(p_body->>'project_id','')::uuid,nullif(p_body->>'period_start','')::timestamptz,nullif(p_body->>'period_end','')::timestamptz,p_body->>'timezone',nullif(p_body->>'data_cutoff_at','')::timestamptz,p_body->'coverage');
      ELSE
        UPDATE public.report_histories SET template_id = nullif(p_body->>'template_id','')::uuid,title = p_body->>'title',type = p_body->>'type',date_range = p_body->>'date_range',content = p_body->>'content',project_id = nullif(p_body->>'project_id','')::uuid,period_start = nullif(p_body->>'period_start','')::timestamptz,period_end = nullif(p_body->>'period_end','')::timestamptz,timezone = p_body->>'timezone',data_cutoff_at = nullif(p_body->>'data_cutoff_at','')::timestamptz,coverage = p_body->'coverage' WHERE user_id = p_owner AND id = p_id;
        IF NOT FOUND THEN RAISE EXCEPTION 'XMZ_ENTITY_NOT_OWNED'; END IF;
      END IF;
    ELSE RAISE EXCEPTION 'XMZ_ENTITY_KIND_INVALID';
  END CASE;
END $fn$;
REVOKE ALL ON FUNCTION private.write_business_body(text,uuid,uuid,jsonb,boolean,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.write_business_body(text,uuid,uuid,jsonb,boolean,boolean) TO xmz_asset_publisher;
COMMENT ON FUNCTION private.write_business_body(text,uuid,uuid,jsonb,boolean,boolean) IS 'XMZADD 20261211 在受控发布事务写原表正文并保留UUID。';

-- XMZADD 20261211 审核批准将原表、版本、编号、关系、证据和审计原子发布，版本过期留conflict回执。
CREATE FUNCTION public.xmz_review_proposal(p_proposal_id uuid, p_decision text, p_reason text, p_expected_revision bigint) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE v_context jsonb := private.request_context('knowledge:submit',true); v_owner uuid := (v_context->>'owner_user_id')::uuid; v_proposal public.asset_proposals%ROWTYPE; v_asset public.asset_registry%ROWTYPE; v_merge public.asset_registry%ROWTYPE; v_asset_id uuid; v_entity_id uuid; v_is_new boolean := false; v_body jsonb; v_old_body jsonb; v_governance jsonb; v_scope jsonb; v_details jsonb; v_subtype text; v_origin text; v_verification text; v_event_at timestamptz; v_revision bigint; v_snapshot jsonb; v_hash text; v_item jsonb; v_identifier public.asset_identifiers%ROWTYPE; v_evidence public.asset_evidence%ROWTYPE; v_relation_id uuid; v_target_asset uuid; v_target_source uuid; v_relation_type text; v_event_type text := 'asset_published'; v_now timestamptz := clock_timestamp(); v_required text; v_link jsonb; v_replay jsonb;
BEGIN
  IF p_decision IS NULL OR p_decision NOT IN ('approve','reject') OR nullif(btrim(p_reason),'') IS NULL OR length(p_reason) > 2000 OR p_expected_revision IS NULL OR p_expected_revision < 0 THEN RAISE EXCEPTION 'XMZ_REVIEW_INVALID' USING ERRCODE = '22023'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('xmz-governance:' || v_owner::text,0));
  SELECT * INTO v_proposal FROM public.asset_proposals WHERE user_id = v_owner AND id = p_proposal_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'XMZ_PROPOSAL_NOT_OWNED' USING ERRCODE = '42501'; END IF;
  IF (v_proposal.state = 'applied' AND p_decision = 'approve') OR (v_proposal.state = 'rejected' AND p_decision = 'reject') OR v_proposal.state = 'conflict' THEN
    IF v_proposal.state='applied' THEN
      SELECT asset_id INTO v_asset_id FROM public.asset_versions WHERE user_id = v_owner AND origin_proposal_id = p_proposal_id ORDER BY revision DESC LIMIT 1;
      RETURN jsonb_build_object('proposal_id',p_proposal_id,'state','applied','asset_id',v_asset_id,'revision',v_proposal.applied_revision,'idempotent',true);
    END IF;
    IF v_proposal.state='conflict' THEN
      SELECT details INTO v_replay FROM public.asset_audit_events WHERE user_id=v_owner AND operation_id=v_proposal.operation_id AND event_type='proposal_conflict' AND details->>'proposal_id'=p_proposal_id::text ORDER BY change_seq DESC LIMIT 1;
      RETURN jsonb_build_object('proposal_id',p_proposal_id,'state','conflict','asset_id',v_proposal.target_asset_id,'revision',NULL,'current_revision',(v_replay->>'current_revision')::bigint,'idempotent',true);
    END IF;
    RETURN jsonb_build_object('proposal_id',p_proposal_id,'state','rejected','asset_id',v_proposal.target_asset_id,'revision',NULL,'idempotent',true);
  END IF;
  IF v_proposal.state NOT IN ('pending','in_review') THEN RAISE EXCEPTION 'XMZ_PROPOSAL_NOT_REVIEWABLE'; END IF;
  PERFORM private.validate_proposal_payload(v_proposal.payload);
  IF p_decision = 'reject' THEN
    UPDATE public.asset_proposals SET state = 'rejected',reviewer_user_id = (v_context->>'actor_user_id')::uuid,reviewed_at = v_now,review_reason = p_reason,updated_at = v_now WHERE id = p_proposal_id;
    PERFORM private.append_event(v_context,v_proposal.operation_id,'proposal_rejected',v_proposal.target_asset_id,NULL,jsonb_build_object('proposal_id',p_proposal_id));
    RETURN jsonb_build_object('proposal_id',p_proposal_id,'state','rejected','asset_id',v_proposal.target_asset_id,'revision',NULL,'idempotent',false);
  END IF;
  IF v_proposal.target_asset_id IS NOT NULL THEN
    SELECT * INTO v_asset FROM public.asset_registry WHERE user_id = v_owner AND id = v_proposal.target_asset_id FOR UPDATE;
    IF NOT FOUND OR v_asset.entity_kind <> v_proposal.entity_kind THEN RAISE EXCEPTION 'XMZ_TARGET_NOT_OWNED'; END IF;
  END IF;
  IF p_expected_revision <> v_proposal.base_revision OR (v_proposal.target_asset_id IS NOT NULL AND v_asset.revision <> v_proposal.base_revision) THEN
    UPDATE public.asset_proposals SET state = 'conflict',reviewer_user_id = (v_context->>'actor_user_id')::uuid,reviewed_at = v_now,review_reason = '版本已变化，请基于最新版本重新提交。',updated_at = v_now WHERE id = p_proposal_id;
    PERFORM private.append_event(v_context,v_proposal.operation_id,'proposal_conflict',v_proposal.target_asset_id,NULL,jsonb_build_object('proposal_id',p_proposal_id,'current_revision',coalesce(v_asset.revision,0)));
    RETURN jsonb_build_object('proposal_id',p_proposal_id,'state','conflict','asset_id',v_proposal.target_asset_id,'current_revision',coalesce(v_asset.revision,0),'revision',NULL,'idempotent',false);
  END IF;
  v_governance := coalesce(v_proposal.payload->'governance','{}'::jsonb);
  IF v_proposal.proposal_kind = 'create' THEN
    v_entity_id := nullif(v_proposal.payload->>'existing_entity_id','')::uuid;
    v_is_new := v_entity_id IS NULL;
    IF v_is_new THEN
      v_entity_id := gen_random_uuid();
      v_old_body := CASE v_proposal.entity_kind WHEN 'work_plan' THEN '{"record_context":"legacy_unknown","status_quality":"legacy_unassessed","progress":null}'::jsonb WHEN 'prompt' THEN '{"version":"1.0","rating":0,"is_favorite":false}'::jsonb ELSE '{}'::jsonb END;
    ELSE
      IF private.is_managed(v_proposal.entity_kind,v_entity_id) THEN RAISE EXCEPTION 'XMZ_ENTITY_ALREADY_MANAGED'; END IF;
      v_old_body := private.read_business_body(v_proposal.entity_kind,v_owner,v_entity_id);
      -- 首次纳管必须显式审核完整获准字段，不能把旧source等未核对内容顺带带入版本。
      FOREACH v_required IN ARRAY private.body_keys(v_proposal.entity_kind) LOOP IF NOT coalesce(v_proposal.payload->'body','{}'::jsonb) ? v_required THEN RAISE EXCEPTION 'XMZ_REGISTRATION_FULL_BODY_REQUIRED'; END IF; END LOOP;
    END IF;
    v_asset_id := gen_random_uuid();
    -- 先落原表后建registry，避免类型化FK引用尚不存在的业务实体。
  ELSE
    v_asset_id := v_asset.id;
    v_entity_id := coalesce(v_asset.project_id,v_asset.work_plan_id,v_asset.knowledge_document_id,v_asset.prompt_template_id,v_asset.file_id,v_asset.process_diagram_id,v_asset.report_history_id);
    v_old_body := private.read_business_body(v_proposal.entity_kind,v_owner,v_entity_id);
  END IF;
  v_body := v_old_body || coalesce(v_proposal.payload->'body','{}'::jsonb);
  v_subtype := CASE WHEN v_governance ? 'subtype' THEN v_governance->>'subtype' ELSE v_asset.subtype END;
  v_scope := coalesce(v_governance->'scope',v_asset.scope,'{}'::jsonb);
  v_details := coalesce(v_governance->'details',v_asset.details,'{}'::jsonb);
  v_origin := coalesce(v_governance->>'origin_context',CASE WHEN v_proposal.entity_kind = 'work_plan' THEN v_body->>'record_context' END,v_asset.origin_context,'legacy_unknown');
  v_event_at := CASE WHEN v_governance ? 'event_at' THEN nullif(v_governance->>'event_at','')::timestamptz ELSE v_asset.event_at END;
  v_verification := coalesce(v_governance->>'verification_request',CASE WHEN v_proposal.proposal_kind IN ('create','update') AND v_body IS DISTINCT FROM v_old_body THEN 'unverified' ELSE v_asset.verification_state END,'unverified');
  IF NOT private.valid_asset_shape(v_proposal.entity_kind,v_subtype,v_scope,v_details) THEN RAISE EXCEPTION 'XMZ_GOVERNANCE_INVALID'; END IF;
  CASE v_proposal.entity_kind
    WHEN 'project' THEN FOREACH v_required IN ARRAY ARRAY['name'] LOOP IF v_body->>v_required IS NULL OR (jsonb_typeof(v_body->v_required) = 'string' AND btrim(v_body->>v_required) = '') THEN RAISE EXCEPTION 'XMZ_REQUIRED_FIELD: %',v_required; END IF; END LOOP;
    WHEN 'work_plan' THEN FOREACH v_required IN ARRAY ARRAY['project_id','type','title','status','record_context','status_quality'] LOOP IF v_body->>v_required IS NULL OR (jsonb_typeof(v_body->v_required) = 'string' AND btrim(v_body->>v_required) = '') THEN RAISE EXCEPTION 'XMZ_REQUIRED_FIELD: %',v_required; END IF; END LOOP;
    WHEN 'knowledge' THEN FOREACH v_required IN ARRAY ARRAY['title'] LOOP IF v_body->>v_required IS NULL OR (jsonb_typeof(v_body->v_required) = 'string' AND btrim(v_body->>v_required) = '') THEN RAISE EXCEPTION 'XMZ_REQUIRED_FIELD: %',v_required; END IF; END LOOP;
    WHEN 'prompt' THEN FOREACH v_required IN ARRAY ARRAY['title','content'] LOOP IF v_body->>v_required IS NULL OR (jsonb_typeof(v_body->v_required) = 'string' AND btrim(v_body->>v_required) = '') THEN RAISE EXCEPTION 'XMZ_REQUIRED_FIELD: %',v_required; END IF; END LOOP;
    WHEN 'file' THEN FOREACH v_required IN ARRAY ARRAY['file_name','file_type','storage_path'] LOOP IF v_body->>v_required IS NULL OR (jsonb_typeof(v_body->v_required) = 'string' AND btrim(v_body->>v_required) = '') THEN RAISE EXCEPTION 'XMZ_REQUIRED_FIELD: %',v_required; END IF; END LOOP;
    WHEN 'diagram' THEN FOREACH v_required IN ARRAY ARRAY['title','mermaid_content'] LOOP IF v_body->>v_required IS NULL OR (jsonb_typeof(v_body->v_required) = 'string' AND btrim(v_body->>v_required) = '') THEN RAISE EXCEPTION 'XMZ_REQUIRED_FIELD: %',v_required; END IF; END LOOP;
    WHEN 'report' THEN FOREACH v_required IN ARRAY ARRAY['title','type','content','period_start','period_end','timezone','data_cutoff_at','coverage'] LOOP IF v_body->>v_required IS NULL OR (jsonb_typeof(v_body->v_required) = 'string' AND btrim(v_body->>v_required) = '') THEN RAISE EXCEPTION 'XMZ_REQUIRED_FIELD: %',v_required; END IF; END LOOP;

    ELSE RAISE EXCEPTION 'XMZ_ENTITY_KIND_INVALID';
  END CASE;
  IF v_proposal.entity_kind = 'work_plan' THEN
    IF (v_subtype IS NOT NULL AND v_subtype <> v_body->>'type') OR v_body->>'record_context' IS DISTINCT FROM v_origin OR (v_origin = 'current' AND v_body->>'status_quality' <> 'recognized') OR (v_body->>'status_quality' = 'recognized' AND v_body->>'status' NOT IN ('进行中','已完成','已拒绝')) OR (v_body->>'status_quality' = 'unmapped' AND (v_body->>'status' <> '待确认' OR v_body->>'progress' IS NOT NULL OR v_body->>'completed_at' IS NOT NULL)) OR (v_body->>'progress')::integer NOT BETWEEN 0 AND 100 THEN RAISE EXCEPTION 'XMZ_WORK_HISTORY_SEMANTICS_INVALID'; END IF;
  END IF;
  -- 旧URL/data/local引用保持原样；未显式提供规范定位符的历史文件不能首次正式发布。
  IF v_proposal.entity_kind = 'file' AND (v_body->>'storage_path' !~ ('^storage:user-files/' || v_owner::text || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')) THEN RAISE EXCEPTION 'XMZ_STORAGE_REFERENCE_REQUIRES_CANONICAL_LOCATOR'; END IF;
  IF v_proposal.entity_kind = 'report' AND ((v_body->>'period_end')::timestamptz <= (v_body->>'period_start')::timestamptz OR NOT private.json_keys_allowed(v_body->'coverage',ARRAY['total_count','fetched_count','truncated','rules_version','filters','notes']) OR jsonb_typeof(v_body->'coverage'->'truncated') IS DISTINCT FROM 'boolean' OR nullif(btrim(v_body->'coverage'->>'rules_version'),'') IS NULL OR NOT private.valid_counts(jsonb_build_object('total_count',v_body->'coverage'->'total_count','fetched_count',v_body->'coverage'->'fetched_count')) OR (v_body->'coverage'->>'fetched_count')::numeric > (v_body->'coverage'->>'total_count')::numeric) THEN RAISE EXCEPTION 'XMZ_REPORT_COVERAGE_INVALID'; END IF;
  PERFORM private.write_business_body(v_proposal.entity_kind,v_owner,v_entity_id,v_body,v_is_new,v_proposal.proposal_kind IN ('archive','merge'));
  v_body := private.read_business_body(v_proposal.entity_kind,v_owner,v_entity_id);
  IF v_proposal.proposal_kind = 'create' THEN
    INSERT INTO public.asset_registry(id,user_id,entity_kind,subtype,project_id,work_plan_id,knowledge_document_id,prompt_template_id,file_id,process_diagram_id,report_history_id) VALUES(v_asset_id,v_owner,v_proposal.entity_kind,v_subtype,CASE WHEN v_proposal.entity_kind = 'project' THEN v_entity_id END,CASE WHEN v_proposal.entity_kind = 'work_plan' THEN v_entity_id END,CASE WHEN v_proposal.entity_kind = 'knowledge' THEN v_entity_id END,CASE WHEN v_proposal.entity_kind = 'prompt' THEN v_entity_id END,CASE WHEN v_proposal.entity_kind = 'file' THEN v_entity_id END,CASE WHEN v_proposal.entity_kind = 'diagram' THEN v_entity_id END,CASE WHEN v_proposal.entity_kind = 'report' THEN v_entity_id END) RETURNING * INTO v_asset;
  END IF;
  FOR v_item IN SELECT value FROM jsonb_array_elements(coalesce(v_proposal.payload->'identifiers','[]'::jsonb)) LOOP
    INSERT INTO public.asset_identifiers(user_id,asset_id,namespace,permanent_id,identifier_role) VALUES(v_owner,v_asset_id,v_item->>'namespace',v_item->>'permanent_id',coalesce(v_item->>'identifier_role','alias')) ON CONFLICT (user_id,namespace,permanent_id) DO NOTHING;
    SELECT * INTO v_identifier FROM public.asset_identifiers WHERE user_id = v_owner AND namespace = v_item->>'namespace' AND permanent_id = v_item->>'permanent_id';
    IF v_identifier.asset_id <> v_asset_id OR v_identifier.identifier_role <> coalesce(v_item->>'identifier_role','alias') THEN RAISE EXCEPTION 'XMZ_PERMANENT_IDENTIFIER_CONFLICT'; END IF;
  END LOOP;
  FOR v_item IN SELECT value FROM jsonb_array_elements(coalesce(v_proposal.payload->'evidence','[]'::jsonb)) LOOP
    INSERT INTO public.asset_evidence(user_id,asset_id,source_id,evidence_code,evidence_kind,summary,evidence_at,scope) VALUES(v_owner,v_asset_id,(v_item->>'source_id')::uuid,v_item->>'evidence_code',v_item->>'evidence_kind',v_item->>'summary',nullif(v_item->>'evidence_at','')::timestamptz,coalesce(v_item->'scope','{}'::jsonb)) ON CONFLICT (user_id,source_id,evidence_code,asset_id) WHERE asset_id IS NOT NULL DO NOTHING;
    SELECT * INTO v_evidence FROM public.asset_evidence WHERE user_id = v_owner AND asset_id = v_asset_id AND source_id = (v_item->>'source_id')::uuid AND evidence_code = v_item->>'evidence_code';
    IF v_evidence.revoked_at IS NOT NULL OR v_evidence.evidence_kind <> v_item->>'evidence_kind' OR v_evidence.summary <> v_item->>'summary' OR v_evidence.scope <> coalesce(v_item->'scope','{}'::jsonb) OR v_evidence.evidence_at IS DISTINCT FROM nullif(v_item->>'evidence_at','')::timestamptz THEN RAISE EXCEPTION 'XMZ_EVIDENCE_CONFLICT'; END IF;
  END LOOP;
  IF v_verification = 'verified_scope' AND (v_scope = '{}'::jsonb OR NOT EXISTS (SELECT 1 FROM public.asset_evidence e WHERE e.user_id = v_owner AND e.asset_id = v_asset_id AND e.revoked_at IS NULL AND e.evidence_kind IN ('tested','observed') AND e.scope @> v_scope)) THEN RAISE EXCEPTION 'XMZ_SCOPE_EVIDENCE_REQUIRED'; END IF;
  IF v_proposal.proposal_kind = 'link' THEN
    v_link := v_proposal.payload->'link';
    IF v_link ? 'revoked_relation_id' THEN
      UPDATE public.relation_links SET revoked_at = coalesce(revoked_at,v_now) WHERE user_id = v_owner AND id = (v_link->>'revoked_relation_id')::uuid AND source_asset_id = v_asset_id AND governance_state = 'governed' RETURNING id INTO v_relation_id;
      IF NOT FOUND THEN RAISE EXCEPTION 'XMZ_RELATION_NOT_OWNED'; END IF;
      v_event_type := 'relation_revoked';
    ELSE
      v_target_asset := nullif(v_link->>'target_asset_id','')::uuid; v_target_source := nullif(v_link->>'target_source_id','')::uuid; v_relation_type := v_link->>'relation_type';
      IF v_target_asset = v_asset_id OR (v_target_asset IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.asset_registry r WHERE r.user_id = v_owner AND r.id = v_target_asset AND r.review_state = 'approved' AND r.publication_state = 'published')) THEN RAISE EXCEPTION 'XMZ_LINK_TARGET_NOT_PUBLISHED'; END IF;
      IF v_target_source IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.asset_source_catalog s WHERE s.user_id = v_owner AND s.id = v_target_source) THEN RAISE EXCEPTION 'XMZ_SOURCE_NOT_APPROVED'; END IF;
      SELECT id INTO v_relation_id FROM public.relation_links WHERE user_id = v_owner AND source_asset_id = v_asset_id AND target_asset_id IS NOT DISTINCT FROM v_target_asset AND target_source_id IS NOT DISTINCT FROM v_target_source AND relation_type = v_relation_type AND governance_state = 'governed' AND revoked_at IS NULL;
      IF NOT FOUND THEN
        INSERT INTO public.relation_links(user_id,source_type,source_id,target_type,target_id,relation_type,source_asset_id,target_asset_id,target_source_id,governance_state) VALUES(v_owner,'asset_registry',v_asset_id,CASE WHEN v_target_asset IS NOT NULL THEN 'asset_registry' ELSE 'asset_source_catalog' END,coalesce(v_target_asset,v_target_source),v_relation_type,v_asset_id,v_target_asset,v_target_source,'governed') RETURNING id INTO v_relation_id;
      END IF;
      v_event_type := 'relation_linked';
    END IF;
  ELSIF v_proposal.proposal_kind = 'merge' THEN
    v_target_asset := (v_proposal.payload->'merge'->>'target_asset_id')::uuid;
    SELECT * INTO v_merge FROM public.asset_registry WHERE user_id = v_owner AND id = v_target_asset AND entity_kind = v_asset.entity_kind AND review_state = 'approved' AND publication_state = 'published' FOR UPDATE;
    IF NOT FOUND OR v_target_asset = v_asset_id THEN RAISE EXCEPTION 'XMZ_MERGE_TARGET_INVALID'; END IF;
    -- 合并保留原实体、永久编号和版本；通过墓碑与canonical UUID表达人工判定。
    v_details := v_details || jsonb_build_object('canonical_asset_id',v_target_asset);
    INSERT INTO public.relation_links(user_id,source_type,source_id,target_type,target_id,relation_type,source_asset_id,target_asset_id,governance_state) VALUES(v_owner,'asset_registry',v_asset_id,'asset_registry',v_target_asset,'merged_into',v_asset_id,v_target_asset,'governed') RETURNING id INTO v_relation_id;
    v_event_type := 'asset_merged';
  ELSIF v_proposal.proposal_kind = 'archive' THEN v_event_type := 'asset_archived';
  END IF;
  v_revision := v_asset.revision + 1;
  v_snapshot := jsonb_build_object('entity_kind',v_asset.entity_kind,'subtype',v_subtype,'body',v_body,'review_state','approved','publication_state',CASE WHEN v_proposal.proposal_kind IN ('archive','merge') THEN 'archived' ELSE 'published' END,'verification_state',v_verification,'scope',v_scope,'details',v_details,'origin_context',v_origin,'event_at',v_event_at,'published_at',v_now,'archived_at',CASE WHEN v_proposal.proposal_kind IN ('archive','merge') THEN v_now END,'evidence_ids',coalesce((SELECT jsonb_agg(e.id ORDER BY e.id) FROM public.asset_evidence e WHERE e.user_id = v_owner AND e.asset_id = v_asset_id AND e.revoked_at IS NULL),'[]'::jsonb));
  v_hash := private.approved_hash(v_snapshot);
  INSERT INTO public.asset_versions(user_id,asset_id,revision,parent_revision,origin_proposal_id,snapshot,content_hash,change_reason,actor_kind,actor_user_id,actor_ref) VALUES(v_owner,v_asset_id,v_revision,CASE WHEN v_revision > 1 THEN v_revision - 1 END,p_proposal_id,v_snapshot,v_hash,p_reason,'human',(v_context->>'actor_user_id')::uuid,NULL);
  UPDATE public.asset_registry SET subtype = v_subtype,review_state = 'approved',publication_state = v_snapshot->>'publication_state',verification_state = v_verification,scope = v_scope,details = v_details,revision = v_revision,content_hash = v_hash,origin_context = v_origin,event_at = v_event_at,published_at = v_now,archived_at = CASE WHEN v_proposal.proposal_kind IN ('archive','merge') THEN v_now END,updated_at = v_now WHERE user_id = v_owner AND id = v_asset_id;
  UPDATE public.asset_proposals SET state = 'applied',reviewer_user_id = (v_context->>'actor_user_id')::uuid,reviewed_at = v_now,review_reason = p_reason,applied_revision = v_revision,updated_at = v_now WHERE id = p_proposal_id;
  PERFORM private.append_event(v_context,v_proposal.operation_id,v_event_type,v_asset_id,v_revision,jsonb_strip_nulls(jsonb_build_object('proposal_id',p_proposal_id,'relation_id',v_relation_id,'target_asset_id',v_target_asset,'target_source_id',v_target_source,'publication_state',v_snapshot->>'publication_state')));
  RETURN jsonb_build_object('proposal_id',p_proposal_id,'state','applied','asset_id',v_asset_id,'entity_id',v_entity_id,'revision',v_revision,'idempotent',false);
END $fn$;
ALTER FUNCTION public.xmz_review_proposal(uuid,text,text,bigint) OWNER TO xmz_asset_publisher;
REVOKE ALL ON FUNCTION public.xmz_review_proposal(uuid,text,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.xmz_review_proposal(uuid,text,text,bigint) TO authenticated;
COMMENT ON FUNCTION public.xmz_review_proposal(uuid,text,text,bigint) IS 'XMZADD 20261211 人类发布资格、owner事务锁和乐观版本共同保护正式发布。';

-- XMZADD 20261211 反馈绑定可见的正式版本，证据须实际支持该资产或其有效关系。
CREATE FUNCTION public.xmz_submit_feedback(p_payload jsonb, p_operation_id uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE v_context jsonb := private.request_context('knowledge:feedback'); v_owner uuid := (v_context->>'owner_user_id')::uuid; v_asset_id uuid := nullif(p_payload->>'asset_id','')::uuid; v_revision bigint := (p_payload->>'target_revision')::bigint; v_evidence_id uuid := nullif(p_payload->>'evidence_id','')::uuid; v_existing public.asset_feedback%ROWTYPE; v_id uuid; v_canonical jsonb; v_previous jsonb;
BEGIN
  PERFORM private.assert_payload_types(p_payload,ARRAY['asset_id','result'],ARRAY[]::text[],ARRAY['feedback_text','evidence_id'],ARRAY['target_revision']);
  IF p_operation_id IS NULL OR NOT private.json_keys_allowed(p_payload,ARRAY['asset_id','target_revision','result','scope','feedback_text','evidence_id']) OR octet_length(p_payload::text) > 16384 OR v_asset_id IS NULL OR v_revision IS NULL OR v_revision < 1 OR coalesce(p_payload->>'result','') NOT IN ('helpful','failed','unclear','outdated') OR NOT private.valid_asset_shape('knowledge',NULL,coalesce(p_payload->'scope','{}'::jsonb),'{}'::jsonb) OR (p_payload ? 'feedback_text' AND jsonb_typeof(p_payload->'feedback_text') NOT IN ('string','null')) THEN RAISE EXCEPTION 'XMZ_FEEDBACK_INVALID' USING ERRCODE = '22023'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('xmz-governance:' || v_owner::text,0));
  v_canonical := jsonb_build_object('asset_id',v_asset_id,'target_revision',v_revision,'result',p_payload->>'result','scope',coalesce(p_payload->'scope','{}'::jsonb),'feedback_text',p_payload->>'feedback_text','evidence_id',v_evidence_id);
  SELECT * INTO v_existing FROM public.asset_feedback WHERE user_id = v_owner AND operation_id = p_operation_id;
  IF FOUND THEN
    v_previous := jsonb_build_object('asset_id',v_existing.asset_id,'target_revision',v_existing.target_revision,'result',v_existing.result,'scope',v_existing.scope,'feedback_text',v_existing.feedback_text,'evidence_id',v_existing.evidence_id);
    IF v_previous <> v_canonical THEN RAISE EXCEPTION 'XMZ_OPERATION_PAYLOAD_CONFLICT' USING ERRCODE = '23505'; END IF;
    RETURN jsonb_build_object('feedback_id',v_existing.id,'asset_id',v_existing.asset_id,'target_revision',v_existing.target_revision,'idempotent',true);
  END IF;
  IF private.asset_dto(v_owner,v_asset_id,v_revision,false) IS NULL THEN RAISE EXCEPTION 'XMZ_ASSET_NOT_VISIBLE' USING ERRCODE = '42501'; END IF;
  IF v_evidence_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.asset_evidence e LEFT JOIN public.relation_links l ON l.user_id = e.user_id AND l.id = e.relation_link_id WHERE e.user_id = v_owner AND e.id = v_evidence_id AND e.revoked_at IS NULL AND (e.asset_id = v_asset_id OR (l.governance_state = 'governed' AND l.revoked_at IS NULL AND (l.source_asset_id = v_asset_id OR l.target_asset_id = v_asset_id)))) THEN RAISE EXCEPTION 'XMZ_FEEDBACK_EVIDENCE_UNRELATED'; END IF;
  INSERT INTO public.asset_feedback(user_id,asset_id,target_revision,result,scope,feedback_text,evidence_id,operation_id,actor_kind,actor_user_id,actor_ref) VALUES(v_owner,v_asset_id,v_revision,p_payload->>'result',coalesce(p_payload->'scope','{}'::jsonb),p_payload->>'feedback_text',v_evidence_id,p_operation_id,v_context->>'actor_kind',(v_context->>'actor_user_id')::uuid,v_context->>'actor_ref') RETURNING id INTO v_id;
  PERFORM private.append_event(v_context,p_operation_id,'feedback_submitted',v_asset_id,v_revision,jsonb_build_object('feedback_id',v_id,'result',p_payload->>'result'));
  RETURN jsonb_build_object('feedback_id',v_id,'asset_id',v_asset_id,'target_revision',v_revision,'idempotent',false);
END $fn$;
ALTER FUNCTION public.xmz_submit_feedback(jsonb,uuid) OWNER TO xmz_asset_publisher;
REVOKE ALL ON FUNCTION public.xmz_submit_feedback(jsonb,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.xmz_submit_feedback(jsonb,uuid) TO authenticated;
COMMENT ON FUNCTION public.xmz_submit_feedback(jsonb,uuid) IS 'XMZADD 20261211 幂等反馈只绑定实际正式版本，不自动提升验证状态。';
-- XMZADD 20261211 人类owner查看本人待审队列与治理计数，工具即使有read scope也不可读取工作台。
CREATE FUNCTION public.xmz_knowledge_workspace() RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE v_context jsonb := private.request_context('knowledge:read'); v_owner uuid := (v_context->>'owner_user_id')::uuid; v_pending jsonb; v_counts jsonb;
BEGIN
  IF v_context->>'actor_kind' <> 'human' THEN RAISE EXCEPTION 'XMZ_HUMAN_WORKSPACE_REQUIRED' USING ERRCODE = '42501'; END IF;
  SELECT coalesce(jsonb_agg(jsonb_build_object('proposal_id',p.id,'target_asset_id',p.target_asset_id,'base_revision',p.base_revision,'proposal_kind',p.proposal_kind,'entity_kind',p.entity_kind,'payload',p.payload,'reason',p.reason,'state',p.state,'created_at',p.created_at,'actor_kind',p.actor_kind,'review_reason',p.review_reason) ORDER BY p.created_at,p.id),'[]'::jsonb) INTO v_pending FROM (SELECT * FROM public.asset_proposals WHERE user_id = v_owner AND state IN ('pending','in_review','conflict') ORDER BY created_at,id LIMIT 200) p;
  SELECT jsonb_build_object('assets',count(*),'published',count(*) FILTER (WHERE review_state = 'approved' AND publication_state = 'published'),'archived',count(*) FILTER (WHERE publication_state = 'archived'),'legacy_unassessed',count(*) FILTER (WHERE review_state = 'legacy_unassessed'),'verified_scope',count(*) FILTER (WHERE verification_state = 'verified_scope')) INTO v_counts FROM public.asset_registry WHERE user_id = v_owner;
  RETURN jsonb_build_object('proposals',v_pending,'counts',v_counts,'permissions',jsonb_build_object('can_submit',true,'can_review',coalesce((v_context->>'publisher')::boolean,false)),'meta',jsonb_build_object('source','remote','queue_limit',200,'queue_total',(SELECT count(*) FROM public.asset_proposals WHERE user_id = v_owner AND state IN ('pending','in_review','conflict'))));
END $fn$;
ALTER FUNCTION public.xmz_knowledge_workspace() OWNER TO xmz_asset_publisher;
REVOKE ALL ON FUNCTION public.xmz_knowledge_workspace() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.xmz_knowledge_workspace() TO authenticated;
COMMENT ON FUNCTION public.xmz_knowledge_workspace() IS 'XMZADD 20261211 人类专用owner待审队列和审核权限提示。';
-- XMZADD 20261211 只返回已审核正式版本的增量及归档墓碑，提案与反馈审计不暴露给工具。
CREATE FUNCTION public.xmz_changes(p_after bigint DEFAULT 0, p_limit integer DEFAULT 100) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE v_context jsonb := private.request_context('knowledge:read'); v_owner uuid := (v_context->>'owner_user_id')::uuid; v_items jsonb; v_next bigint;
BEGIN
  IF p_after IS NULL OR p_after < 0 OR p_limit IS NULL OR p_limit < 1 OR p_limit > 500 THEN RAISE EXCEPTION 'XMZ_CURSOR_INVALID' USING ERRCODE = '22023'; END IF;
  WITH page AS (
    SELECT a.change_seq,a.event_type,a.asset_id,a.revision,a.details,a.created_at FROM public.asset_audit_events a JOIN public.asset_versions v ON v.user_id = a.user_id AND v.asset_id = a.asset_id AND v.revision = a.revision
    WHERE a.user_id = v_owner AND a.change_seq > p_after AND a.event_type IN ('asset_published','asset_archived','asset_merged','relation_linked','relation_revoked') AND v.snapshot->>'review_state' = 'approved' AND v.snapshot->>'publication_state' IN ('published','archived') ORDER BY a.change_seq LIMIT p_limit
  ) SELECT coalesce(jsonb_agg(jsonb_build_object('change_seq',change_seq,'event_type',event_type,'asset_id',asset_id,'revision',revision,'details',details,'created_at',created_at) ORDER BY change_seq),'[]'::jsonb),coalesce(max(change_seq),p_after) INTO v_items,v_next FROM page;
  RETURN jsonb_build_object('items',v_items,'meta',jsonb_build_object('source','remote','next_after',v_next,'limit',p_limit,'has_more',EXISTS(SELECT 1 FROM public.asset_audit_events a JOIN public.asset_versions v ON v.user_id = a.user_id AND v.asset_id = a.asset_id AND v.revision = a.revision WHERE a.user_id = v_owner AND a.change_seq > v_next AND a.event_type IN ('asset_published','asset_archived','asset_merged','relation_linked','relation_revoked') AND v.snapshot->>'review_state' = 'approved' AND v.snapshot->>'publication_state' IN ('published','archived'))));
END $fn$;
ALTER FUNCTION public.xmz_changes(bigint,integer) OWNER TO xmz_asset_publisher;
REVOKE ALL ON FUNCTION public.xmz_changes(bigint,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.xmz_changes(bigint,integer) TO authenticated;
COMMENT ON FUNCTION public.xmz_changes(bigint,integer) IS 'XMZADD 20261211 owner提交有序的正式资产增量和墓碑。';

-- XMZADD 20261211 applied提案必须在同一事务留下对应正式版本和发布审计。
CREATE FUNCTION private.check_applied_proposal() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE v_proposal public.asset_proposals%ROWTYPE;
BEGIN
  SELECT * INTO v_proposal FROM public.asset_proposals WHERE id = NEW.id;
  IF v_proposal.state = 'applied' AND (NOT EXISTS (SELECT 1 FROM public.asset_versions v WHERE v.user_id = v_proposal.user_id AND v.origin_proposal_id = v_proposal.id AND v.revision = v_proposal.applied_revision) OR NOT EXISTS (SELECT 1 FROM public.asset_audit_events a WHERE a.user_id = v_proposal.user_id AND a.operation_id = v_proposal.operation_id AND a.revision = v_proposal.applied_revision AND a.event_type IN ('asset_published','asset_archived','asset_merged','relation_linked','relation_revoked'))) THEN RAISE EXCEPTION 'XMZ_APPLIED_PROPOSAL_RECEIPT_MISSING'; END IF;
  RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION private.check_applied_proposal() FROM PUBLIC,anon,authenticated;
COMMENT ON FUNCTION private.check_applied_proposal() IS 'XMZADD 20261211 已应用提案必须有正式版本和同操作审计。';
CREATE CONSTRAINT TRIGGER asset_proposals_application_consistency AFTER INSERT OR UPDATE ON public.asset_proposals DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.check_applied_proposal();
-- XMZADD 20261211 成功导入资产回执必须绑定该资产实际版本与永久编号，批次必须同时审计。
CREATE FUNCTION private.check_ingest_integrity() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $fn$
DECLARE v_item public.asset_ingest_items%ROWTYPE; v_batch public.asset_ingest_batches%ROWTYPE;
BEGIN
  IF TG_TABLE_NAME = 'asset_ingest_items' THEN
    SELECT * INTO v_item FROM public.asset_ingest_items WHERE id = NEW.id;
    IF v_item.state = 'applied' AND v_item.item_kind = 'asset' AND (NOT EXISTS (SELECT 1 FROM public.asset_identifiers i WHERE i.user_id = v_item.user_id AND i.id = v_item.resolved_identifier_id AND i.asset_id = v_item.resolved_asset_id) OR NOT EXISTS (SELECT 1 FROM public.asset_versions v WHERE v.user_id = v_item.user_id AND v.asset_id = v_item.resolved_asset_id AND v.revision = v_item.result_revision)) THEN RAISE EXCEPTION 'XMZ_INGEST_ASSET_RECEIPT_INVALID'; END IF;
  ELSE
    SELECT * INTO v_batch FROM public.asset_ingest_batches WHERE id = NEW.id;
    IF NOT EXISTS (SELECT 1 FROM public.asset_audit_events a WHERE a.user_id = v_batch.user_id AND a.operation_id = v_batch.operation_id AND a.event_type = 'batch_received' AND a.details->>'batch_id' = v_batch.id::text) OR (v_batch.state IN ('applied','partial','failed','conflict') AND NOT EXISTS (SELECT 1 FROM public.asset_audit_events a WHERE a.user_id = v_batch.user_id AND a.operation_id = v_batch.operation_id AND a.event_type = 'batch_completed' AND a.details->>'batch_id' = v_batch.id::text)) THEN RAISE EXCEPTION 'XMZ_INGEST_BATCH_AUDIT_REQUIRED'; END IF;
  END IF;
  RETURN NULL;
END $fn$;
REVOKE ALL ON FUNCTION private.check_ingest_integrity() FROM PUBLIC,anon,authenticated;
COMMENT ON FUNCTION private.check_ingest_integrity() IS 'XMZADD 20261211 导入回执与永久编号版本对应，批次处理必须同事务审计。';
CREATE CONSTRAINT TRIGGER asset_ingest_items_consistency AFTER INSERT OR UPDATE ON public.asset_ingest_items DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.check_ingest_integrity();
CREATE CONSTRAINT TRIGGER asset_ingest_batches_consistency AFTER INSERT OR UPDATE ON public.asset_ingest_batches DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.check_ingest_integrity();

-- 发布角色只能作为函数所有者执行，无登录、无RLS豁免、无面向工具的SET ROLE。
REVOKE CREATE ON SCHEMA public,private FROM xmz_asset_publisher;
NOTIFY pgrst, 'reload schema';
COMMIT;
