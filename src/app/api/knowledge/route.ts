import { knowledgeCaller, knowledgeFailure, knowledgeJson, knowledgeQuery, readKnowledgeJson } from '@/lib/knowledge/http'
import { BODY_KEYS, exact, integer, KnowledgeError, uuid, validateLegacyBody } from '@/lib/knowledge/validation'
import { mapKnowledgeError } from '@/lib/knowledge/service'
export const dynamic = 'force-dynamic'
/** XMZUPDATE 20261211 旧列表仅供本人浏览器使用，特殊关键词在有界候选集中作字面匹配。 */
export async function GET(request: Request) {try{
 const {client,user}=await knowledgeCaller(request,true);const q=knowledgeQuery(request,['project_id','category','search','limit','offset'],['limit','offset']);const limit=integer(q.limit??200,1,200);const offset=integer(q.offset??0,0,10000)
 if(q.project_id)uuid(q.project_id);if(q.category!==undefined&&typeof q.category!=='string')throw new KnowledgeError(400,'分类格式不正确');if(q.search!==undefined&&(typeof q.search!=='string'||q.search.length>256))throw new KnowledgeError(400,'关键词过长')
 let query=client.from('knowledge_documents').select('*',{count:'exact'}).eq('user_id',user.id).is('deleted_at',null).order("created_at", { ascending: false }).order('id')
 if(q.project_id)query=query.eq('project_id',q.project_id);if(q.category)query=query.eq('category',q.category)
 const keyword=typeof q.search==='string'?q.search.toLocaleLowerCase():'';const {data,error,count}=await query.range(keyword?0:offset,keyword?999:offset+limit-1);if(error)throw mapKnowledgeError(error)
 let candidates=data??[];if(keyword)candidates=candidates.filter(doc=>[doc.title,doc.content,doc.category,doc.source,...(doc.tags??[])].join(' ').toLocaleLowerCase().includes(keyword));const rows=keyword?candidates.slice(offset,offset+limit):candidates
 let registryRows:Record<string,unknown>[]=[];let governanceAvailable=true
 if(rows.length){const registry=await client.from('asset_registry').select('id,knowledge_document_id,revision,review_state,publication_state,verification_state').eq('user_id',user.id).eq('entity_kind','knowledge').in('knowledge_document_id',rows.map(row=>row.id));if(registry.error){if(['42P01','PGRST205'].includes(registry.error.code))governanceAvailable=false;else throw mapKnowledgeError(registry.error)}else registryRows=registry.data??[]}
 const registryById=new Map(registryRows.map(row=>[row.knowledge_document_id,row]));const items=rows.map(row=>({...row,_governance:registryById.get(row.id)??null}));const truncated=Boolean(keyword&&(count??0)>1000);const total=keyword?candidates.length:count??0
 return knowledgeJson(items,200,{'X-Knowledge-Total':String(total),'X-Knowledge-Limit':String(limit),'X-Knowledge-Offset':String(offset),'X-Knowledge-Has-More':String(offset+limit<total),'X-Knowledge-Truncated':String(truncated),'X-Knowledge-Governance':governanceAvailable?'available':'unavailable'})
 }catch(error){return knowledgeFailure(error)}}
/** XMZUPDATE 20261211 新文档保留未评估保存方式，选择提交审核时仅产生提案。 */
export async function POST(request: Request) {try{
 const {client,user,service}=await knowledgeCaller(request,true);const input=exact(await readKnowledgeJson(request),[...BODY_KEYS.knowledge,'submit_for_review','reason','operation_id','governance','identifiers','evidence']);const body:Record<string,unknown>={};for(const key of BODY_KEYS.knowledge)if(Object.hasOwn(input,key))body[key]=input[key];validateLegacyBody(body)
 if(typeof body.title!=='string'||!body.title.trim())throw new KnowledgeError(400,'标题不能为空');if(input.submit_for_review!==undefined&&typeof input.submit_for_review!=='boolean')throw new KnowledgeError(400,'提交审核标识必须为布尔值')
 if(input.submit_for_review){const payload:Record<string,unknown>={proposal_kind:'create',entity_kind:'knowledge',reason:input.reason,body};for(const key of ['governance','identifiers','evidence'])if(input[key]!==undefined)payload[key]=input[key];return knowledgeJson({message:'已提交审核，尚未正式发布',proposal:await service.propose(payload,input.operation_id)},202)}
 if(['reason','operation_id','governance','identifiers','evidence'].some(key=>input[key]!==undefined))throw new KnowledgeError(400,'治理信息须选择提交审核')
 if(body.project_id){const {data,error}=await client.from('projects').select('id').eq('id',body.project_id).eq('user_id',user.id).maybeSingle();if(error)throw mapKnowledgeError(error);if(!data)throw new KnowledgeError(403,'所选项目不可用')}
 const {data,error}=await client.from('knowledge_documents').insert({...body,user_id:user.id}).select().single();if(error)throw mapKnowledgeError(error);return knowledgeJson(data,201)
 }catch(error){return knowledgeFailure(error)}}
