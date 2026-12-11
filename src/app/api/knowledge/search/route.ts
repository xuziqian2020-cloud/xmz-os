import { knowledgeCaller, knowledgeFailure, knowledgeJson, knowledgeQuery } from '@/lib/knowledge/http'
export const dynamic = 'force-dynamic'
/** XMZADD 20261211 正式搜索始终通过已审核资产RPC。 */
export async function GET(request: Request) { try {const {service}=await knowledgeCaller(request);const query=knowledgeQuery(request,'keyword,entity_kind,subtype,category,project_id,software,software_version,verification_state,permanent_id,asset_id,limit,offset,view,literal'.split(','),['limit','offset'],['literal']);return knowledgeJson(await service.search(query))}catch(error){return knowledgeFailure(error)} }
