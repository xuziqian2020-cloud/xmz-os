import { KnowledgeError, integer, uuid, validateSearch, validateProposal, validateFeedback, validateReview } from './validation'
import type { Asset, SearchResult, Workspace, JsonObject } from './governance-types'
/** XMZADD 20261211 接口仅依赖调用方RPC客户端，供网站和后续工具复用。 */
export interface CallerRpc { rpc(name: string, args?: JsonObject): PromiseLike<{data: unknown; error: unknown}> }
/** XMZADD 20261211 统一映射安全业务错误，不向客户端暴露SQL或数据库堆栈。 */
export function mapKnowledgeError(error: unknown): KnowledgeError {
 if (error instanceof KnowledgeError) return error
 const e = (error ?? {}) as {code?: string; message?: string}; const message=e.message??''; const code=message.match(/XMZ_[A-Z_]+/)?.[0]??e.code??'KNOWLEDGE_UNAVAILABLE'
 if (['PGRST202','PGRST205','42P01','42883'].includes(e.code??'')) return new KnowledgeError(503,'正式知识服务尚未就绪，请稍后重试；旧文档仍可使用',code)
 if (code==='XMZ_AUTH_REQUIRED') return new KnowledgeError(401,'请先登录',code)
 if (/SCOPE_DENIED|PUBLISHER_REQUIRED|HUMAN_|ENTITY_NOT_OWNED|PROPOSAL_NOT_OWNED|TARGET_NOT_OWNED|RELATION_NOT_OWNED/.test(code)||e.code==='42501') return new KnowledgeError(403,'当前身份无权执行此操作',code)
 if (/NOT_VISIBLE/.test(code)) return new KnowledgeError(404,'正式资产不存在或当前身份不可见',code)
 if (/CONFLICT|ALREADY_MANAGED|NOT_REVIEWABLE|VERSION_MISMATCH|REQUIRES_PROPOSAL/.test(code)) return new KnowledgeError(409,'数据版本已变化或已纳管，请刷新后通过提案提交',code)
 if (code.startsWith('XMZ_')||['22P02','23502','23503','23514'].includes(e.code??'')) return new KnowledgeError(400,'提交信息不符合业务规则，请核对内容、范围和证据',code)
 return new KnowledgeError(503,'知识服务暂时不可用，请稍后重试',code)
}
/** XMZADD 20261211 七个受控入口统一走用户会话，禁止原表发布旁路。 */
export class KnowledgeService {
 constructor(private client: CallerRpc) {}
 /** XMZADD 20261211 仅返回RPC正式结果，失败时不回退未审核正文。 */
 private async call<T>(name: string, args: JsonObject = {}): Promise<T> { const {data,error}=await this.client.rpc(name,args);if(error)throw mapKnowledgeError(error);if(data===null||data===undefined)throw new KnowledgeError(503,'知识服务未返回有效结果');return data as T }
 /** XMZADD 20261211 通过固定搜索函数执行字面量检索。 */
 search(query: unknown): Promise<SearchResult> { return this.call('xmz_knowledge_search',{p_query:validateSearch(query)}) }
 /** XMZADD 20261211 资产UUID和可选历史版本共同定位正式快照。 */
 detail(assetId: unknown, revision?: unknown): Promise<{item: Asset; meta: {source: 'remote'}}> { const args:JsonObject={p_asset_id:uuid(assetId)};if(revision!==undefined)args.p_revision=integer(revision,1);return this.call('xmz_asset_detail',args) }
 /** XMZADD 20261211 提案重试保留同一操作号，由服务器判定幂等。 */
 async propose(payload: unknown, operationId: unknown): Promise<JsonObject> { return this.call('xmz_submit_proposal',{p_payload:validateProposal(payload),p_operation_id:uuid(operationId)}) }
 /** XMZADD 20261211 审核资格和实时版本最终由数据库核验。 */
 review(payload: unknown): Promise<JsonObject> { const row=validateReview(payload);return this.call('xmz_review_proposal',{p_proposal_id:row.proposal_id,p_decision:row.decision,p_reason:row.reason,p_expected_revision:row.expected_revision}) }
 /** XMZADD 20261211 反馈只追加到所选正式版本。 */
 feedback(payload: unknown, operationId: unknown): Promise<JsonObject> { return this.call('xmz_submit_feedback',{p_payload:validateFeedback(payload),p_operation_id:uuid(operationId)}) }
 /** XMZADD 20261211 本人工作台和发布资格只来自服务器。 */
 workspace(): Promise<Workspace> { return this.call('xmz_knowledge_workspace') }
 /** XMZADD 20261211 增量使用提交序游标，保留归档墓碑。 */
 changes(after: unknown = 0, limit: unknown = 100): Promise<JsonObject> { return this.call('xmz_changes',{p_after:integer(after,0),p_limit:integer(limit,1,500)}) }
}
