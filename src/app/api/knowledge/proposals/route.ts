import { knowledgeCaller, knowledgeFailure, knowledgeJson, readKnowledgeJson } from '@/lib/knowledge/http'
import { exact } from '@/lib/knowledge/validation'
export const dynamic = 'force-dynamic'
/** XMZADD 20261211 操作号由调用方保留重试，提交不会直接发布正文。 */
export async function POST(request: Request) {try{const {service}=await knowledgeCaller(request);const body=exact(await readKnowledgeJson(request),['payload','operation_id']);return knowledgeJson(await service.propose(body.payload,body.operation_id),202)}catch(error){return knowledgeFailure(error)}}
