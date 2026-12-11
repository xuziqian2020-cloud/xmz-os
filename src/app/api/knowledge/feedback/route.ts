import { knowledgeCaller, knowledgeFailure, knowledgeJson, readKnowledgeJson } from '@/lib/knowledge/http'
import { exact } from '@/lib/knowledge/validation'
export const dynamic = 'force-dynamic'
/** XMZADD 20261211 反馈必须提供操作号和具体正式版本。 */
export async function POST(request: Request) {try{const {service}=await knowledgeCaller(request);const body=exact(await readKnowledgeJson(request,18000),['payload','operation_id']);return knowledgeJson(await service.feedback(body.payload,body.operation_id),201)}catch(error){return knowledgeFailure(error)}}
