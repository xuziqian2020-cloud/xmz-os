"use client"
import { useRef } from 'react'
import type { Asset, JsonObject } from '@/lib/knowledge/governance-types'
export const fieldClass='w-full rounded-md border border-border bg-background px-3 py-2 text-sm outline-none focus:border-primary/30 focus:ring-1 focus:ring-primary/20'
export const buttonClass='rounded-md border border-border px-3 py-2 text-sm hover:bg-secondary disabled:opacity-40'
export const verificationLabels:Record<string,string>={unverified:'待确认 · 未验证',verified_scope:'已在明确范围验证',contradicted:'存在反证',stale:'已过期待复核'}
export const entityLabels:Record<string,string>={project:'项目',work_plan:'工作计划',knowledge:'知识',prompt:'提示词',file:'文件',diagram:'流程图',report:'报告'}
/** XMZADD 20261211 安全显示结构化获准信息，不执行其中内容。 */
export function JsonView({value}:{value:unknown}){return <pre className="max-h-96 overflow-auto whitespace-pre-wrap break-all rounded-md bg-secondary/40 p-3 text-xs">{JSON.stringify(value,null,2)}</pre>}
/** XMZADD 20261211 不把未验证或过期资产显示成已验证。 */
export function AssetState({asset}:{asset:Asset}){return <div className="flex flex-wrap gap-2 text-xs"><span className="rounded bg-secondary px-2 py-1">审核通过 · 已发布 · v{asset.revision}</span><span className={'rounded px-2 py-1 '+(asset.verification_state==='verified_scope'?'bg-emerald-500/10 text-emerald-600':'bg-amber-500/10 text-amber-600')}>{verificationLabels[asset.verification_state]??asset.verification_state}</span><span className="rounded bg-secondary px-2 py-1">{asset.origin_context==='current'?'当前记录':asset.origin_context==='historical'?'历史记录':'历史上下文待确认'}</span></div>}
/** XMZADD 20261211 同一载荷重试保留操作号，成功后才释放幂等标识。 */
export function useKnowledgeMutation(){const operation=useRef<{fingerprint:string;id:string}|null>(null);return async(endpoint:string,payload:JsonObject)=>{const fingerprint=endpoint+JSON.stringify(payload);if(operation.current?.fingerprint!==fingerprint)operation.current={fingerprint,id:crypto.randomUUID()};const response=await fetch(endpoint,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({payload,operation_id:operation.current.id}),cache:'no-store'});const data=await response.json();if(!response.ok)throw new Error(data.error||'提交失败，请保留内容重试');operation.current=null;return data}}
/** XMZADD 20261211 单独展示可读错误和提交回执。 */
export function Notice({message,error=false}:{message:string;error?:boolean}){return message?<p role={error?'alert':'status'} className={'rounded-md border px-3 py-2 text-sm '+(error?'border-destructive/25 bg-destructive/10 text-destructive':'border-border bg-secondary/30')}>{message}</p>:null}
