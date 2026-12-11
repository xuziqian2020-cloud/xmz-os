import { NextResponse } from 'next/server'
import { createClient as createBearerClient } from '@supabase/supabase-js'
import { createClient } from '@/lib/supabase/server'
import { KnowledgeService, mapKnowledgeError } from './service'
import { KnowledgeError, assertSameOrigin, byteLimit, exact, object } from './validation'
/** XMZADD 20261211 用户会话和工具JWT共用同一RPC边界，绝不使用服务密钥。 */
export async function knowledgeCaller(request: Request, legacy = false) {
 const authorization = request.headers.get('authorization'); let token: string | undefined
 if (authorization) { if (!/^Bearer [^\s]+$/i.test(authorization)) throw new KnowledgeError(401,'登录凭证无效');token=authorization.slice(7) }
 const url=process.env.NEXT_PUBLIC_SUPABASE_URL;const key=process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY
 if (!url||!key) throw new KnowledgeError(503,'知识服务配置未就绪')
 const client=token ? createBearerClient(url,key,{global:{headers:{Authorization:'Bearer '+token}},auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}}) : createClient()
 const {data:{user},error}=await client.auth.getUser(token)
 if(error||!user)throw new KnowledgeError(401,'请先登录')
 // 旧正文仅保留浏览器人类入口，工具必须经过正式RPC，不因查询失败回退。
 if(legacy&&(token||user.app_metadata?.xmz_actor_class==='tool'))throw new KnowledgeError(403,'工具身份请使用正式知识接口')
 if(!['GET','HEAD'].includes(request.method)&&( !token || request.headers.has('origin')))assertSameOrigin(request.url,request.headers.get('origin'))
 return {client,user,service:new KnowledgeService(client)}
}
/** XMZADD 20261211 所有知识响应禁止共享缓存，错误仅返回安全业务消息。 */
export function knowledgeJson(value: unknown, status = 200, extra: Record<string,string> = {}) { return NextResponse.json(value,{status,headers:{'Cache-Control':'no-store, max-age=0',...extra}}) }
/** XMZADD 20261211 数据库报错不包含原SQL、内部定位符或堆栈。 */
export function knowledgeFailure(error: unknown) { const safe=mapKnowledgeError(error);return knowledgeJson({error:safe.message,code:safe.code},safe.status) }
/** XMZADD 20261211 在读取请求流时限制字节，避免超大JSON占用服务器。 */
export async function readKnowledgeJson(request: Request, maximum = 70000): Promise<Record<string,unknown>> {
 const type=request.headers.get('content-type')??'';if(!type.toLowerCase().startsWith('application/json'))throw new KnowledgeError(400,'请求必须使用JSON格式')
 const reader=request.body?.getReader();if(!reader)throw new KnowledgeError(400,'请求正文不能为空');let size=0;const chunks:Uint8Array[]=[]
 try{while(true){const part=await reader.read();if(part.done)break;size+=part.value.byteLength;if(size>maximum){await reader.cancel();throw new KnowledgeError(400,'请求内容超过允许大小')}chunks.push(part.value)}}finally{reader.releaseLock()}
 const bytes=new Uint8Array(size);let offset=0;for(const chunk of chunks){bytes.set(chunk,offset);offset+=chunk.byteLength}
 try{return object(JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(bytes)))}catch(error){if(error instanceof KnowledgeError)throw error;throw new KnowledgeError(400,'JSON格式不正确')}
}
/** XMZADD 20261211 GET参数禁止重复键，并严格转换指定类型。 */
export function knowledgeQuery(request: Request, allowed: string[], numbers: string[] = [], booleans: string[] = []) {
 const params=new URL(request.url).searchParams;const row:Record<string,unknown>={}
 for(const [key,value] of params){if(Object.hasOwn(row,key))throw new KnowledgeError(400,'请求参数不能重复');if(numbers.includes(key)){if(!/^\d+$/.test(value))throw new KnowledgeError(400,'数字参数格式不正确');row[key]=Number(value)}else if(booleans.includes(key)){if(value!=='true'&&value!=='false')throw new KnowledgeError(400,'布尔参数格式不正确');row[key]=value==='true'}else row[key]=value}
 exact(row,allowed);byteLimit(row,4096);return row
}
