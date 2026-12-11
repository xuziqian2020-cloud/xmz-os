-- XMZADD 20261211 为私有附件建立本人上传/读取边界，不更改桶公开性或文件本体。
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $guard$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id='user-files' AND NOT public) THEN RAISE EXCEPTION 'XMZ_PRIVATE_BUCKET_REQUIRED'; END IF;
  IF EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects') THEN RAISE EXCEPTION 'XMZ_STORAGE_POLICY_DRIFT'; END IF;
  IF to_regprocedure('private.is_tool_actor()') IS NULL THEN RAISE EXCEPTION 'XMZ_IDENTITY_BOUNDARY_REQUIRED'; END IF;
END $guard$;
-- 仅索引规范定位符，避免把旧base64附件放进B-tree导致索引项超长。
CREATE INDEX files_private_locator_owner_idx ON public.files(user_id,storage_path) WHERE deleted_at IS NULL AND storage_path LIKE 'storage:user-files/%' AND char_length(storage_path)=92;
-- 新对象键由owner UUID和随机对象UUID构成，不允许覆盖或客户端物理删除。
CREATE POLICY xmz_private_files_insert ON storage.objects FOR INSERT TO authenticated WITH CHECK (
  bucket_id='user-files' AND NOT (SELECT private.is_tool_actor())
  AND owner_id=(SELECT auth.uid())::text
  AND char_length(name)=73 AND split_part(name,'/',1)=(SELECT auth.uid())::text
  AND split_part(name,'/',2) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
);
-- 有本人有效元数据才能读取；未完成元数据写入或已软删的对象不可见。
CREATE POLICY xmz_private_files_select ON storage.objects FOR SELECT TO authenticated USING (
  bucket_id='user-files' AND NOT (SELECT private.is_tool_actor()) AND owner_id=(SELECT auth.uid())::text
  AND split_part(name,'/',1)=(SELECT auth.uid())::text
  AND EXISTS (SELECT 1 FROM public.files f WHERE f.user_id=(SELECT auth.uid()) AND f.deleted_at IS NULL AND f.storage_path='storage:user-files/'||storage.objects.name)
);
COMMIT;
