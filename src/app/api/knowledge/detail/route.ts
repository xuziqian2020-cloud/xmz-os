import { knowledgeCaller, knowledgeFailure, knowledgeJson, knowledgeQuery } from '@/lib/knowledge/http'
export const dynamic = 'force-dynamic'
/** XMZADD 20261211 正式详情只接收registry资产UUID，不混用原业务ID。 */
export async function GET(request: Request) {try{const {service}=await knowledgeCaller(request);const q=knowledgeQuery(request,['asset_id','revision'],['revision']);return knowledgeJson(await service.detail(q.asset_id,q.revision))}catch(error){return knowledgeFailure(error)}}
