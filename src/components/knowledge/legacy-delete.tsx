"use client"
import { useRef, useState } from 'react'
/** XMZADD 20261211 已纳管删除返回待审回执时保留列表，避免误显示正式已删除。 */
export function KnowledgeDeleteButton({id,title,managed,onDeleted}:{id:string;title:string;managed:boolean;onDeleted:()=>void}){const[busy,setBusy]=useState(false);const[message,setMessage]=useState('');const operation=useRef<{reason:string;id:string}|null>(null)
 /** XMZADD 20261211 明确区分未纳管软删除与正式资产归档提案。 */
 async function remove(){if(!window.confirm((managed?'提交归档审核：':'删除文档：')+title+'？'))return;const reason=managed?window.prompt('归档理由（必填）'):null;if(managed&&!reason?.trim())return;setBusy(true);setMessage('');try{if(managed&&operation.current?.reason!==reason)operation.current={reason:reason!,id:crypto.randomUUID()};const r=await fetch('/api/knowledge/'+id,{method:'DELETE',...(managed?{headers:{'Content-Type':'application/json'},body:JSON.stringify({reason,operation_id:operation.current?.id})}:{})});const data=await r.json();if(!r.ok)throw new Error(data.error||'操作失败');operation.current=null;if(r.status===202)setMessage('归档提案已提交，尚未归档：'+data.proposal.proposal_id);else onDeleted()}catch(e){setMessage(e instanceof Error?e.message:'操作失败')}finally{setBusy(false)}}
 return <div className="text-right"><button disabled={busy} onClick={remove} className="rounded-md border border-border px-2 py-1 text-xs text-muted-foreground disabled:opacity-40">{busy?'处理中...':managed?'申请归档':'删除'}</button>{message?<p role="status" className="mt-1 max-w-sm break-all text-xs text-muted-foreground">{message}</p>:null}</div>
}
