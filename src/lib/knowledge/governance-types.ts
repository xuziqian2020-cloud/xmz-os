/** XMZADD 20261211 定义正式知识调用契约，区分业务UUID和资产UUID。 */
export type EntityKind = 'project' | 'work_plan' | 'knowledge' | 'prompt' | 'file' | 'diagram' | 'report'
export type VerificationState = 'unverified' | 'verified_scope' | 'contradicted' | 'stale'
export type JsonObject = Record<string, unknown>
/** XMZADD 20261211 保存服务器批准的范围、来源与不可变版本。 */
export interface Asset {
 asset_id: string; entity_kind: EntityKind; subtype: string | null; title: string; summary: string; content?: string; approved_fields?: JsonObject
 identifiers: { namespace: string; permanent_id: string; identifier_role: string }[]; category: string | null; tags: string[] | null; project_id: string | null
 review_state: string; publication_state: string; verification_state: VerificationState; scope: JsonObject; details: JsonObject; revision: number; content_hash: string
 published_at: string; origin_context: string; event_at: string | null; source: 'remote'; match_score?: number; match_reason?: string
 sources: {source_code: string; display_label: string; approved_summary: string | null; evidence_code: string; evidence_kind: string; summary: string; scope: JsonObject}[]
}
/** XMZADD 20261211 展示搜索分页和正式来源，避免把局部结果称为全量。 */
export interface SearchResult { items: Asset[]; meta: { source: 'remote'; query_mode: string; limit: number; offset: number; total: number; has_more: boolean; view: string } }
/** XMZADD 20261211 展示本人待审队列与服务器实时发布资格。 */
export interface WorkspaceProposal { proposal_id: string; target_asset_id: string | null; base_revision: number; proposal_kind: string; entity_kind: EntityKind; payload: JsonObject; reason: string; state: string; created_at: string; actor_kind: string; review_reason: string | null }
/** XMZADD 20261211 保留工作台的队列截断信息。 */
export interface Workspace { proposals: WorkspaceProposal[]; counts: Record<string, number>; permissions: {can_submit: boolean; can_review: boolean}; meta: {source: 'remote'; queue_limit: number; queue_total: number} }
