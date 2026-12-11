import { KnowledgeAssetDetail } from '@/components/knowledge/asset-detail'
/** XMZADD 20261211 正式资产详情路由明确使用assetId，不复用旧知识业务ID路由。 */
export default function AssetDetailPage({params}:{params:{assetId:string}}){return <KnowledgeAssetDetail assetId={params.assetId}/>}
