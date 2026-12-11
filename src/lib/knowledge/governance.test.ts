import assert from 'node:assert/strict'
import { test } from 'node:test'
import { validateSearch, validateProposal, validateFeedback, validateReview, uuid, validateLegacyBody, assertSameOrigin } from './validation'
import { KnowledgeService, mapKnowledgeError } from './service'
const id = '12121212-1212-4212-8212-121212121212'
/** XMZADD 20261211 验证正式检索不会接收身份与宽松分页。 */
test('search validates literal Unicode, exact keys and pagination', () => {
 assert.deepEqual(validateSearch({ keyword: '错误%,_()', literal: true, limit: 20 }), { keyword: '错误%,_()', literal: true, limit: 20 })
 for (const value of [{owner:id},{limit:0},{offset:1.2},{literal:'true'},{project_id:'x'},{keyword:'中'.repeat(257)}]) assert.throws(()=>validateSearch(value))
 assert.throws(()=>uuid('x'))
})
/** XMZADD 20261211 验证提案正文和嵌套治理字段均使用业务白名单。 */
test('proposal rejects identity, system fields and invalid nested body', () => {
 const payload = { proposal_kind:'create',entity_kind:'knowledge',reason:'人工核对',body:{title:'标题',content:'正文'},governance:{origin_context:'legacy_unknown'} }
 assert.deepEqual(validateProposal(payload), payload)
 for (const value of [{...payload,owner:id},{...payload,body:{title:'标题',user_id:id}},{...payload,governance:{details:{canonical_asset_id:id}}},{...payload,reason:' '},{...payload,body:{tags:[1]}},{...payload,body:{content:'中'.repeat(22000)}}]) assert.throws(()=>validateProposal(value))
 assert.throws(()=>validateProposal({...payload,proposal_kind:'update'}))
 assert.throws(()=>validateProposal({...payload,existing_entity_id:id}))
})
/** XMZADD 20261211 验证审核必须携带基线，反馈必须绑定具体正式版本。 */
test('review and feedback enforce immutable revision targeting', () => {
 assert.equal(validateFeedback({asset_id:id,target_revision:1,result:'helpful'}).target_revision,1)
 assert.throws(()=>validateFeedback({asset_id:id,target_revision:0,result:'helpful'}))
 assert.throws(()=>validateFeedback({asset_id:id,target_revision:1,result:'helpful',review_state:'approved'}))
 assert.throws(()=>validateReview({proposal_id:id,decision:'approve',reason:'通过'}))
 assert.equal(validateReview({proposal_id:id,decision:'reject',reason:'资料不足',expected_revision:0}).decision,'reject')
 assert.throws(()=>validateLegacyBody({title:'x',user_id:id}))
})
/** XMZADD 20261211 验证Cookie写请求不接受跨站来源且调用错误不会泄露数据库。 */
test('same origin and sanitized status mapping', () => {
 assert.doesNotThrow(()=>assertSameOrigin('https://example.com/api/knowledge','https://example.com'))
 assert.throws(()=>assertSameOrigin('https://example.com/api/knowledge','https://evil.test'))
 assert.throws(()=>assertSameOrigin('https://example.com/api/knowledge',null))
 assert.equal(mapKnowledgeError({code:'PGRST202',message:'secret'}).status,503)
 assert.equal(mapKnowledgeError({message:'XMZ_OPERATION_PAYLOAD_CONFLICT secret'}).status,409)
 assert.equal(mapKnowledgeError({message:'XMZ_PUBLISHER_REQUIRED'}).status,403)
 assert.equal(mapKnowledgeError({message:'XMZ_ASSET_NOT_VISIBLE'}).status,404)
 assert.ok(!mapKnowledgeError({message:'postgres secret'}).message.includes('secret'))
})
/** XMZADD 20261211 验证重试复用调用方操作号且RPC入参不携带身份。 */
test('adapter passes caller operation id unchanged for repeat attempts', async () => {
 const calls: unknown[] = []
 const service = new KnowledgeService({rpc:async(name,args)=>{calls.push([name,args]);return {data:{proposal_id:id,state:'pending'},error:null}}})
 const payload = {proposal_kind:'create',entity_kind:'knowledge',reason:'提交审核',body:{title:'x'}}
 await service.propose(payload,id); await service.propose(payload,id)
 assert.deepEqual(calls[0],calls[1]);assert.deepEqual(calls[0],['xmz_submit_proposal',{p_payload:payload,p_operation_id:id}])
 await assert.rejects(()=>service.propose(payload,'x'))
})
