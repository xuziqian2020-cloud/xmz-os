import type { EntityKind, JsonObject } from './governance-types'
/** XMZADD 20261211 将边界错误与内部数据库异常隔离。 */
export class KnowledgeError extends Error { constructor(public status: number, message: string, public code = 'KNOWLEDGE_INVALID') { super(message); this.name = 'KnowledgeError' } }
// 正式业务正文只接受契约字段，任何身份和状态结果都由服务器派生。
export const BODY_KEYS: Record<EntityKind, string[]> = {
 project: 'name,code,description,tech_stack,project_type,status'.split(','),
 work_plan: 'project_id,type,title,description,priority,status,progress,start_date,due_date,completed_at,requirement_background,acceptance_criteria,bug_severity,bug_symptom,bug_error_message,bug_reason,bug_solution,review_summary,tags,record_context,source_status,status_quality'.split(','),
 knowledge: 'project_id,title,content,category,tags,source'.split(','),
 prompt: 'project_id,title,content,model_scope,scene,version,rating,tags,is_favorite'.split(','),
 file: 'project_id,file_name,file_type,file_size,storage_path,remark'.split(','),
 diagram: 'project_id,title,description,mermaid_content,process_type,tags'.split(','),
 report: 'template_id,title,type,date_range,content,project_id,period_start,period_end,timezone,data_cutoff_at,coverage'.split(',')
}
export const ENTITY_KINDS = Object.keys(BODY_KEYS) as EntityKind[]
const SCOPE_KEYS = 'environment,software,software_version,system,module,platform,valid_from,valid_until,limitations'.split(',')
const DETAIL_KEYS = 'purpose,prerequisites,limitations,official_url,license,tool_version,protocol,interfaces'.split(',')
const VERIFICATIONS = ['unverified', 'verified_scope', 'contradicted', 'stale']
/** XMZADD 20261211 拒绝数组或空值伪装业务对象。 */
export function object(value: unknown): JsonObject { if (!value || typeof value !== 'object' || Array.isArray(value) || Object.getPrototypeOf(value) !== Object.prototype) throw new KnowledgeError(400, '请求必须为JSON对象'); return value as JsonObject }
/** XMZADD 20261211 未声明字段一律拒绝，防止系统字段透传。 */
export function exact(value: unknown, keys: string[]): JsonObject { const row = object(value); for (const key of Object.keys(row)) if (!keys.includes(key)) throw new KnowledgeError(400, '请求包含不允许的字段：' + key); return row }
/** XMZADD 20261211 使用UTF8字节限制载荷，避免中文绕过长度预算。 */
export function byteLimit(value: unknown, maximum: number): void { if (new TextEncoder().encode(JSON.stringify(value)).byteLength > maximum) throw new KnowledgeError(400, '请求内容超过允许大小') }
/** XMZADD 20261211 UUID只作为定位符，不替代数据库权限检查。 */
export function uuid(value: unknown): string { if (typeof value !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value)) throw new KnowledgeError(400, 'UUID格式不正确'); return value }
/** XMZADD 20261211 页码与版本必须可无损表达。 */
export function integer(value: unknown, min: number, max = Number.MAX_SAFE_INTEGER): number { if (typeof value !== 'number' || !Number.isSafeInteger(value) || value < min || value > max) throw new KnowledgeError(400, '页码或版本超出允许范围'); return value }
/** XMZADD 20261211 业务说明必须有文字，永久编号保留原始字符。 */
function text(value: unknown, max = 2000, required = false): void { if (typeof value !== 'string' || value.length > max || (required && !value.trim())) throw new KnowledgeError(400, '文字内容不符合要求') }
/** XMZADD 20261211 所有枚举只允许已批准的业务语义。 */
function choice(value: unknown, allowed: readonly string[]): void { if (typeof value !== 'string' || !allowed.includes(value)) throw new KnowledgeError(400, '状态或类别不符合要求') }
/** XMZADD 20261211 范围和治理说明不接受任意对象或执行配置。 */
function descriptions(value: unknown, keys: string[]): void { const row = exact(value, keys); for (const item of Object.values(row)) if (item !== null) text(item, 8000) }
/** XMZADD 20261211 正式搜索仅将字面关键词交给固定RPC。 */
export function validateSearch(value: unknown): JsonObject {
 const row = exact(value, 'keyword,entity_kind,subtype,category,project_id,software,software_version,verification_state,permanent_id,asset_id,limit,offset,view,literal'.split(',')); byteLimit(row, 4096)
 for (const [key, item] of Object.entries(row)) { if (['project_id','asset_id'].includes(key)) uuid(item); else if (key === 'limit') integer(item,1,100); else if (key === 'offset') integer(item,0,10000); else if (key === 'literal') { if (typeof item !== 'boolean') throw new KnowledgeError(400,'literal必须为布尔值') } else if (key === 'entity_kind') choice(item, ENTITY_KINDS); else if (key === 'verification_state') choice(item,VERIFICATIONS); else if (key === 'view') choice(item,['summary','content']); else text(item,key === 'keyword' ? 256 : key === 'permanent_id' ? 200 : 1000) }
 return row
}
/** XMZADD 20261211 正文稀疏补丁只允许本实体可编辑字段。 */
export function validateBody(value: unknown, kind: EntityKind): JsonObject {
 const row = exact(value,BODY_KEYS[kind])
 for (const [key,item] of Object.entries(row)) {
  if (item === null) continue
  if (key === 'tags' || key === 'tech_stack') { if (!Array.isArray(item) || item.length > 200) throw new KnowledgeError(400,'标签过多'); for (const part of item) text(part,1000) }
  else if (['progress','rating','file_size'].includes(key)) integer(item,0,key === 'progress' ? 100 : Number.MAX_SAFE_INTEGER)
  else if (key === 'is_favorite') { if (typeof item !== 'boolean') throw new KnowledgeError(400,'收藏标识必须为布尔值') }
  else if (key === 'coverage') { const coverage = exact(item,'total_count,fetched_count,truncated,rules_version,filters,notes'.split(',')); integer(coverage.total_count,0); integer(coverage.fetched_count,0); if ((coverage.fetched_count as number) > (coverage.total_count as number) || typeof coverage.truncated !== 'boolean') throw new KnowledgeError(400,'报告覆盖范围不合法'); text(coverage.rules_version,1000,true); if (coverage.filters !== undefined) object(coverage.filters); if (coverage.notes !== undefined && coverage.notes !== null) text(coverage.notes,8000) }
  else { text(item,65536); if (key.endsWith('_id')) uuid(item); if (['start_date','due_date','completed_at','period_start','period_end','data_cutoff_at'].includes(key) && !Number.isFinite(Date.parse(item as string))) throw new KnowledgeError(400,'日期格式不正确') }
 }
 return row
}
/** XMZADD 20261211 提案必须完整说明目的、版本和受控治理信息。 */
export function validateProposal(value: unknown): JsonObject {
 const row = exact(value,'proposal_kind,entity_kind,reason,target_asset_id,base_revision,existing_entity_id,body,governance,identifiers,evidence,link,merge'.split(',')); byteLimit(row,65536)
 choice(row.proposal_kind,['create','update','link','archive','merge']); choice(row.entity_kind,ENTITY_KINDS); text(row.reason,2000,true)
 if (row.proposal_kind === 'create') { if (row.target_asset_id !== undefined || (row.base_revision !== undefined && row.base_revision !== 0)) throw new KnowledgeError(400,'新建提案基线必须为0') }
 else { uuid(row.target_asset_id); integer(row.base_revision,0) }
 if (row.existing_entity_id !== undefined) { uuid(row.existing_entity_id); if (row.proposal_kind !== 'create') throw new KnowledgeError(400,'只有首次纳管可指定原记录'); const body = object(row.body); for (const key of BODY_KEYS[row.entity_kind as EntityKind]) if (!Object.hasOwn(body,key)) throw new KnowledgeError(400,'首次纳管必须显式核对全部正文字段') }
 if (row.body !== undefined) validateBody(row.body,row.entity_kind as EntityKind)
 if (row.proposal_kind === 'create' && !row.body) throw new KnowledgeError(400,'新建提案必须填写正文')
 if (row.governance !== undefined) { const g = exact(row.governance,'subtype,scope,details,origin_context,event_at,verification_request'.split(',')); if (g.subtype !== undefined && g.subtype !== null) text(g.subtype,100); if (g.scope !== undefined) descriptions(g.scope,SCOPE_KEYS); if (g.details !== undefined) descriptions(g.details,DETAIL_KEYS); if (g.origin_context !== undefined) choice(g.origin_context,['current','historical','legacy_unknown']); if (g.verification_request !== undefined) choice(g.verification_request,VERIFICATIONS); if (g.event_at !== undefined && g.event_at !== null && (typeof g.event_at !== 'string' || !Number.isFinite(Date.parse(g.event_at)))) throw new KnowledgeError(400,'发生时间不正确') }
 for (const key of ['identifiers','evidence']) if (row[key] !== undefined) { if (!Array.isArray(row[key]) || (row[key] as unknown[]).length > 50) throw new KnowledgeError(400,'编号或证据最多50项'); for (const entry of row[key] as unknown[]) { if (key === 'identifiers') { const i=exact(entry,['namespace','permanent_id','identifier_role']);text(i.namespace,100,true);text(i.permanent_id,200,true);if (/^(SRC|LOC)-/i.test(i.permanent_id as string)) throw new KnowledgeError(400,'来源号不能作为业务编号');if(i.identifier_role!==undefined)choice(i.identifier_role,['primary','alias']) } else { const e=exact(entry,['source_id','evidence_code','evidence_kind','summary','evidence_at','scope']);uuid(e.source_id);text(e.evidence_code,200,true);text(e.summary,8000,true);choice(e.evidence_kind,['reported','tested','observed','counterexample','reference']);if(e.scope!==undefined)descriptions(e.scope,SCOPE_KEYS);if(e.evidence_at!==undefined&&e.evidence_at!==null&&(typeof e.evidence_at!=='string'||!Number.isFinite(Date.parse(e.evidence_at))))throw new KnowledgeError(400,'证据时间不正确') } } }
 if (row.link !== undefined) { const l=exact(row.link,['target_asset_id','target_source_id','relation_type','revoked_relation_id']);if(l.revoked_relation_id!==undefined){uuid(l.revoked_relation_id);if(Object.keys(l).length!==1)throw new KnowledgeError(400,'撤销关系不能混合新增字段')}else{if(Boolean(l.target_asset_id)===Boolean(l.target_source_id))throw new KnowledgeError(400,'关系必须指定唯一目标');uuid(l.target_asset_id??l.target_source_id);choice(l.relation_type,['related_to','depends_on','derived_from','supports','contradicts','documents','uses','references'])} }
 if (row.merge !== undefined) uuid(exact(row.merge,['target_asset_id']).target_asset_id)
 if (row.proposal_kind === 'link' ? row.link === undefined : row.link !== undefined) throw new KnowledgeError(400,'关系字段与提案类型不符')
 if (row.proposal_kind === 'merge' ? row.merge === undefined : row.merge !== undefined) throw new KnowledgeError(400,'合并字段与提案类型不符')
 if (['link','archive','merge'].includes(row.proposal_kind as string) && ['body','governance','identifiers','evidence'].some(key=>row[key]!==undefined)) throw new KnowledgeError(400,'该提案类型不能同时修改正文或治理信息')
 return row
}
/** XMZADD 20261211 审核动作携带客户端看到的基线，数据库再次检查实时资格。 */
export function validateReview(value: unknown): JsonObject { const row=exact(value,['proposal_id','decision','reason','expected_revision']); uuid(row.proposal_id);choice(row.decision,['approve','reject']);text(row.reason,2000,true);integer(row.expected_revision,0);return row }
/** XMZADD 20261211 使用反馈始终绑定具体版本，不修改验证结果。 */
export function validateFeedback(value: unknown): JsonObject { const row=exact(value,['asset_id','target_revision','result','scope','feedback_text','evidence_id']);byteLimit(row,16384);uuid(row.asset_id);integer(row.target_revision,1);choice(row.result,['helpful','failed','unclear','outdated']);if(row.scope!==undefined)descriptions(row.scope,SCOPE_KEYS);if(row.feedback_text!==undefined&&row.feedback_text!==null)text(row.feedback_text,8000);if(row.evidence_id!==undefined)uuid(row.evidence_id);return row }
/** XMZADD 20261211 旧文档只允许正文白名单，owner不可由浏览器修改。 */
export function validateLegacyBody(value: unknown): JsonObject { byteLimit(value,65536); return validateBody(value,'knowledge') }
/** XMZADD 20261211 Cookie写请求必须明确来自当前站点。 */
export function assertSameOrigin(requestUrl: string, origin: string | null): void { if (!origin || new URL(requestUrl).origin !== origin) throw new KnowledgeError(403,'写入请求来源无效','ORIGIN_DENIED') }
