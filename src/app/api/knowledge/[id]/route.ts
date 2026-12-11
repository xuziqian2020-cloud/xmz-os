import { knowledgeCaller, knowledgeFailure, knowledgeJson, readKnowledgeJson } from '@/lib/knowledge/http'
import { BODY_KEYS, exact, KnowledgeError, uuid, validateLegacyBody } from '@/lib/knowledge/validation'
import { legacyDocument, legacyRegistry } from '@/lib/knowledge/legacy'
import { mapKnowledgeError } from '@/lib/knowledge/service'
export const dynamic = 'force-dynamic'
/** XMZUPDATE 20261211 原业务详情只返回本人文档，同时明确对应的纳管资产。 */
export async function GET(request: Request,{params}:{params:{id:string}}){try{const {client,user}=await knowledgeCaller(request,true);const id=uuid(params.id);const [doc,registry]=await Promise.all([legacyDocument(client,user.id,id),legacyRegistry(client,user.id,id)]);return knowledgeJson({...doc,_governance:registry})}catch(error){return knowledgeFailure(error)}}
/** XMZUPDATE 20261211 已纳管修改只能转成带基线的更新提案，未纳管仍允许保存。 */
export async function PUT(request: Request,{params}:{params:{id:string}}){try{
 const {client,user,service}=await knowledgeCaller(request,true);const id=uuid(params.id);const input=exact(await readKnowledgeJson(request),[...BODY_KEYS.knowledge,'submit_for_review','base_revision','reason','operation_id','governance','identifiers','evidence']);const body:Record<string,unknown>={};for(const key of BODY_KEYS.knowledge)if(Object.hasOwn(input,key))body[key]=input[key];validateLegacyBody(body)
 if(Object.hasOwn(body,'title')&&(typeof body.title!=='string'||!body.title.trim()))throw new KnowledgeError(400,'标题不能为空');if(input.submit_for_review!==undefined&&typeof input.submit_for_review!=='boolean')throw new KnowledgeError(400,'提交审核标识必须为布尔值')
 const [doc,registry]=await Promise.all([legacyDocument(client,user.id,id),legacyRegistry(client,user.id,id)])
 if(registry && input.base_revision!==registry.revision)throw new KnowledgeError(409,'正式版本已变化，请刷新后重新提交');
 if(registry||input.submit_for_review){if(!input.reason||!input.operation_id)return knowledgeJson({error:'该文档需要审核，请在知识库编辑页填写理由后提交',code:'PROPOSAL_REQUIRED',asset_id:registry?.id??null},409)
 const payload:Record<string,unknown>={proposal_kind:registry?'update':'create',entity_kind:'knowledge',reason:input.reason,body:registry?body:Object.fromEntries(BODY_KEYS.knowledge.map(key=>[key,Object.hasOwn(body,key)?body[key]:doc[key]??null]))}
 if(registry){payload.target_asset_id=registry.id;payload.base_revision=registry.revision}else payload.existing_entity_id=id
 for(const key of ['governance','identifiers','evidence'])if(input[key]!==undefined)payload[key]=input[key]
 return knowledgeJson({message:'已提交审核，正式内容尚未更新',proposal:await service.propose(payload,input.operation_id),asset_id:registry?.id??null},202)}
 if(['reason','operation_id','governance','identifiers','evidence'].some(key=>input[key]!==undefined))throw new KnowledgeError(400,'治理信息须选择提交审核')
 if(body.project_id){const project=await client.from('projects').select('id').eq('id',body.project_id).eq('user_id',user.id).maybeSingle();if(project.error)throw mapKnowledgeError(project.error);if(!project.data)throw new KnowledgeError(403,'所选项目不可用')}
 const {data,error}=await client.from('knowledge_documents').update({...body,updated_at:new Date().toISOString()}).eq('id',id).eq('user_id',user.id).is('deleted_at',null).select().single();if(error)throw mapKnowledgeError(error);return knowledgeJson(data)
 }catch(error){return knowledgeFailure(error)}}
/** XMZUPDATE 20261211 已纳管文档归档须审核，不允许旧删除入口覆盖正式内容。 */
export async function DELETE(request: Request,{params}:{params:{id:string}}){try{
 const {client,user,service}=await knowledgeCaller(request,true);const id=uuid(params.id);await legacyDocument(client,user.id,id);const registry=await legacyRegistry(client,user.id,id)
 if(registry){const input=request.body?exact(await readKnowledgeJson(request,6000),['reason','operation_id']):{};if(!input.reason||!input.operation_id)return knowledgeJson({error:'该文档已纳管，请在知识库中填写归档理由并提交审核',code:'PROPOSAL_REQUIRED',asset_id:registry.id},409);return knowledgeJson({message:'归档提案已提交，正式资产尚未归档',proposal:await service.propose({proposal_kind:'archive',entity_kind:'knowledge',target_asset_id:registry.id,base_revision:registry.revision,reason:input.reason},input.operation_id)},202)}
 const {error}=await client.from('knowledge_documents').update({deleted_at:new Date().toISOString()}).eq('id',id).eq('user_id',user.id);if(error)throw mapKnowledgeError(error);return knowledgeJson({success:true})
 }catch(error){return knowledgeFailure(error)}}
