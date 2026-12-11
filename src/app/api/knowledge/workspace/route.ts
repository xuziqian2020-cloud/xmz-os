import { knowledgeCaller, knowledgeFailure, knowledgeJson, knowledgeQuery } from '@/lib/knowledge/http'
export const dynamic = 'force-dynamic'
/** XMZADD 20261211 仅通过实时工作台RPC获取待审队列与审核权限。 */
export async function GET(request: Request) {try{const {service}=await knowledgeCaller(request);knowledgeQuery(request,[]);return knowledgeJson(await service.workspace())}catch(error){return knowledgeFailure(error)}}
