-- XMZADD 20261211 旧关联独立验收；只在00/90异常为0且已核对前后快照后执行。
-- 不删除异常、不补造项目、不回写owner；任一VALIDATE失败整笔回滚。
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';
ALTER TABLE public.work_plans VALIDATE CONSTRAINT work_plans_owner_project_fk;
ALTER TABLE public.knowledge_documents VALIDATE CONSTRAINT knowledge_documents_owner_project_fk;
ALTER TABLE public.prompt_templates VALIDATE CONSTRAINT prompt_templates_owner_project_fk;
ALTER TABLE public.files VALIDATE CONSTRAINT files_owner_project_fk;
ALTER TABLE public.process_diagrams VALIDATE CONSTRAINT process_diagrams_owner_project_fk;
ALTER TABLE public.report_histories VALIDATE CONSTRAINT report_histories_owner_project_fk;
ALTER TABLE public.report_histories VALIDATE CONSTRAINT report_histories_owner_template_fk;
ALTER TABLE public.relation_links VALIDATE CONSTRAINT relation_links_owner_source_asset_fk;
ALTER TABLE public.relation_links VALIDATE CONSTRAINT relation_links_owner_target_asset_fk;
ALTER TABLE public.relation_links VALIDATE CONSTRAINT relation_links_owner_target_source_fk;
COMMIT;
