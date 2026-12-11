"use client"
import { useState, useEffect, useRef } from "react"
import { useRouter, useParams } from "next/navigation"
import { GovernanceFields, governancePayload, defaultGovernance } from "@/components/knowledge/governance-fields"

export default function EditKnowledgePage() {
  const params = useParams(); const id = params.id as string
  const router = useRouter()
  const [title, setTitle] = useState("")
  const [content, setContent] = useState("")
  const [category, setCategory] = useState("")
  const [tags, setTags] = useState("")
  const [loading, setLoading] = useState(false)
  const [pageLoading, setPageLoading] = useState(true)
  const [managed, setManaged] = useState(false)
  const [baseRevision, setBaseRevision] = useState(0)
  const [review, setReview] = useState(false)
  const [reason, setReason] = useState("")
  const [governance, setGovernance] = useState(defaultGovernance)
  const [identifiers, setIdentifiers] = useState("[]")
  const [error, setError] = useState("")
  const operation = useRef<{payload:string;id:string}|null>(null)

  useEffect(() => {
    let cancelled=false
    fetch('/api/knowledge/'+id,{cache:'no-store'}).then(async response=>{const data=await response.json();if(!response.ok)throw new Error(data.error||'文档读取失败');if(cancelled)return;setTitle(data.title||'');setContent(data.content||'');setCategory(data.category||'');setTags(data.tags?.join(', ')||'');setManaged(Boolean(data._governance));setBaseRevision(data._governance?.revision??0);setReview(Boolean(data._governance))}).catch(e=>{if(!cancelled)setError(e.message)}).finally(()=>{if(!cancelled)setPageLoading(false)})
    return()=>{cancelled=true}
  }, [id])

  /** XMZUPDATE 20261211 已纳管正文使用页面加载时基线提交提案，不能静默覆盖后续修订。 */
  const handleSubmit = async () => {
    setLoading(true);setError('')
    try {
      const payload={title:title.trim(),content,category:category||null,tags:tags?tags.split(',').map(value=>value.trim()).filter(Boolean):null,...(review?{submit_for_review:true,reason,...(!managed?governancePayload(governance,identifiers):{}),...(managed?{base_revision:baseRevision}:{})}:{})}
      const key=JSON.stringify(payload)
      if(operation.current?.payload!==key)operation.current={payload:key,id:crypto.randomUUID()}
      const response=await fetch('/api/knowledge/'+id,{method:'PUT',headers:{'Content-Type':'application/json'},body:JSON.stringify({...payload,...(review?{operation_id:operation.current!.id}:{})})})
      const result=await response.json()
      if(!response.ok)throw new Error(result.error||'保存失败')
      operation.current=null
      router.push(response.status===202?'/knowledge?tab=review':'/knowledge/'+id);router.refresh()
    } catch(e) {setError(e instanceof Error?e.message:'保存失败')} finally {setLoading(false)}
  }

  if (pageLoading) return <div className="py-20 text-center text-sm text-muted-foreground">加载中...</div>

  return (
    <div className="mx-auto max-w-2xl space-y-6">
      <div><h1 className="text-lg font-semibold">编辑文档</h1></div>
      <div className="space-y-4 rounded-lg border border-border bg-card p-5">
        <div><label className="mb-1.5 block text-xs font-medium text-muted-foreground">标题 *</label>
          <input value={title} onChange={e => setTitle(e.target.value)} className="w-full rounded-md border border-border bg-background px-3 py-2 text-sm outline-none focus:border-primary/30 focus:ring-1 focus:ring-primary/20" />
        </div>
        <div><label className="mb-1.5 block text-xs font-medium text-muted-foreground">分类</label>
          <input value={category} onChange={e => setCategory(e.target.value)} className="w-full rounded-md border border-border bg-background px-3 py-2 text-sm outline-none focus:border-primary/30 focus:ring-1 focus:ring-primary/20" />
        </div>
        <div><label className="mb-1.5 block text-xs font-medium text-muted-foreground">标签（逗号分隔）</label>
          <input value={tags} onChange={e => setTags(e.target.value)} className="w-full rounded-md border border-border bg-background px-3 py-2 text-sm outline-none focus:border-primary/30 focus:ring-1 focus:ring-primary/20" />
        </div>
        <div><label className="mb-1.5 block text-xs font-medium text-muted-foreground">内容</label>
          <textarea value={content} onChange={e => setContent(e.target.value)} rows={16} className="w-full rounded-md border border-border bg-background px-3 py-2 text-sm font-mono outline-none focus:border-primary/30 focus:ring-1 focus:ring-primary/20 resize-y" />
        </div>
      </div>
      <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={review} disabled={managed} onChange={e=>setReview(e.target.checked)}/>{managed?`已纳管 v${baseRevision}，修改必须提交审核`:"提交审核并纳入正式资产（原文档UUID保留）"}</label>
      {review && <GovernanceFields reason={reason} setReason={setReason} governance={governance} setGovernance={setGovernance} identifiers={identifiers} setIdentifiers={setIdentifiers}/>}
      {error && <p role="alert" className="text-sm text-destructive">{error}</p>}
      <div className="flex items-center gap-3">
        <button onClick={handleSubmit} disabled={loading || !title.trim() || (review && !reason.trim())} className="rounded-md bg-foreground px-4 py-2 text-sm font-medium text-background transition-opacity hover:opacity-90 disabled:opacity-40">{review?"提交审核（正式内容暂不变）":"保存"}</button>
        <button onClick={() => router.back()} className="rounded-md px-4 py-2 text-sm text-muted-foreground hover:text-foreground">取消</button>
      </div>
    </div>
  )
}
