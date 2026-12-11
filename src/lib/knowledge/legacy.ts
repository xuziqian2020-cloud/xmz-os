import type { SupabaseClient } from '@supabase/supabase-js'
import { KnowledgeError } from './validation'
import { mapKnowledgeError } from './service'
/** XMZADD 20261211 旧文档定位纳管资产时只查询本人原业务UUID映射。 */
export async function legacyRegistry(client: SupabaseClient, userId: string, documentId: string) {
 const {data,error}=await client.from('asset_registry').select('id,revision,review_state,publication_state,verification_state').eq('user_id',userId).eq('entity_kind','knowledge').eq('knowledge_document_id',documentId).maybeSingle()
 // 尚未安装治理表时保留原文档功能，已有治理表的其他错误必须显式失败。
 if(error){if(['42P01','PGRST205'].includes(error.code))return null;throw mapKnowledgeError(error)}return data
}
/** XMZADD 20261211 编辑权限额外核对本人正文，避免宽松旧策略带来的跨用户修改。 */
export async function legacyDocument(client: SupabaseClient,userId: string,id: string) {const {data,error}=await client.from('knowledge_documents').select('*').eq('id',id).eq('user_id',userId).is('deleted_at',null).maybeSingle();if(error)throw mapKnowledgeError(error);if(!data)throw new KnowledgeError(404,'文档不存在或无权访问');return data}
