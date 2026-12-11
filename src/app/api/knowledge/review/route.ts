import { knowledgeCaller, knowledgeFailure, knowledgeJson, readKnowledgeJson } from '@/lib/knowledge/http'
export const dynamic = 'force-dynamic'
/** XMZADD 20261211 批准与拒绝仅通过审核RPC，不允许直接改审核状态。 */
export async function POST(request: Request) {try{const {service}=await knowledgeCaller(request);const result=await service.review(await readKnowledgeJson(request,10000));return knowledgeJson(result,result.state==='conflict'?409:200)}catch(error){return knowledgeFailure(error)}}
