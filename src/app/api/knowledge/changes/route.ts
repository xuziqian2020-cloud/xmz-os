import { knowledgeCaller, knowledgeFailure, knowledgeJson, knowledgeQuery } from '@/lib/knowledge/http'
export const dynamic = 'force-dynamic'
/** XMZADD 20261211 增量游标只使用服务器提交序，供后续工具同步。 */
export async function GET(request: Request) {try{const {service}=await knowledgeCaller(request);const q=knowledgeQuery(request,['after','limit'],['after','limit']);return knowledgeJson(await service.changes(q.after,q.limit))}catch(error){return knowledgeFailure(error)}}
