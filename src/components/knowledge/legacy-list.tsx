"use client"

import Link from "next/link"
import { useEffect, useMemo, useState, useRef } from "react"
import { BulkActionBar } from "@/components/common/bulk-action-bar"
import { KnowledgeDeleteButton } from "@/components/knowledge/legacy-delete"
import type { KnowledgeDocument } from "@/lib/database.types"

/** XMZUPDATE 20261211 保留旧列表与编辑能力，同时明确分页、纳管状态和待审回执。 */
export function LegacyKnowledgeList() {
  const [docs, setDocs] = useState<(KnowledgeDocument & { _governance?: { id: string; revision: number; publication_state: string } | null })[]>([])
  const [search, setSearch] = useState("")
  const [category, setCategory] = useState("")
  const [selectedIds, setSelectedIds] = useState<string[]>([])
  const [loading, setLoading] = useState(true)
  const [deleting, setDeleting] = useState(false)
  const [error, setError] = useState("")
  const [message, setMessage] = useState("")
  const [total, setTotal] = useState(0)
  const [hasMore, setHasMore] = useState(false)
  const operations = useRef(new Map<string, string>())

  useEffect(() => {
    let cancelled = false

    async function loadDocs() {
      setLoading(true)
      setError("")
      try {
        const res = await fetch("/api/knowledge", { cache: "no-store" })
        const data = await res.json()
        if (!res.ok) throw new Error(data.error || "知识库加载失败")
        if (!cancelled) { setDocs(Array.isArray(data) ? data : []); setTotal(Number(res.headers.get("X-Knowledge-Total") || 0)); setHasMore(res.headers.get("X-Knowledge-Has-More") === "true") }
      } catch (e: any) {
        if (!cancelled) setError(e.message || "知识库加载失败")
      } finally {
        if (!cancelled) setLoading(false)
      }
    }

    loadDocs()
    return () => { cancelled = true }
  }, [])

  const categories = useMemo(() => {
    const values = new Set<string>()
    for (const doc of docs) {
      if (doc.category) values.add(doc.category)
    }
    return Array.from(values)
  }, [docs])

  const filteredDocs = useMemo(() => {
    const keyword = search.trim().toLowerCase()
    return docs.filter((doc) => {
      if (category && doc.category !== category) return false
      if (!keyword) return true
      return matchesKnowledge(doc, keyword)
    })
  }, [docs, search, category])

  const allSelected = filteredDocs.length > 0 && filteredDocs.every((doc) => selectedIds.includes(doc.id))

  function toggleSelection(id: string) {
    setSelectedIds((prev) => prev.includes(id) ? prev.filter((item) => item !== id) : [...prev, id])
  }

  function toggleAll() {
    setSelectedIds(allSelected ? [] : filteredDocs.map((doc) => doc.id))
  }

  /** XMZUPDATE 20261211 批量操作保留待审文档，只移除真正删除成功的未纳管记录。 */
  async function handleBulkDelete() {
    if (!selectedIds.length || !window.confirm('确定处理选中的文档吗？已纳管文档将提交归档审核。')) return
    const managed = docs.some(doc => selectedIds.includes(doc.id) && doc._governance)
    const reason = managed ? window.prompt('请填写已纳管文档的归档理由') : null
    if (managed && !reason?.trim()) return
    setDeleting(true); setError(''); setMessage('')
    const deleted: string[] = []; let proposed = 0
    try {
      for (const id of selectedIds) {
        const doc = docs.find(item => item.id === id)
        const key = id + ':' + (reason || '')
        if (!operations.current.has(key)) operations.current.set(key, crypto.randomUUID())
        const res = await fetch('/api/knowledge/' + id, {method:'DELETE', ...(doc?._governance ? {headers:{'Content-Type':'application/json'},body:JSON.stringify({reason,operation_id:operations.current.get(key)})} : {})})
        const result = await res.json()
        if (!res.ok) throw new Error(result.error || '批量操作失败')
        operations.current.delete(key)
        if (res.status === 202) proposed += 1; else deleted.push(id)
      }
      setSelectedIds([])
    } catch (e) { setError(e instanceof Error ? e.message : '批量操作失败') }
    finally { setDocs(prev => prev.filter(doc => !deleted.includes(doc.id))); setMessage('已删除 ' + deleted.length + ' 项；归档提案 ' + proposed + ' 项（正式内容尚未归档）'); setDeleting(false) }
  }
  /** XMZADD 20261211 逐页加载旧文档，搜索范围明确限定为已加载记录。 */
  async function loadMore() {
    setLoading(true); setError('')
    try { const res = await fetch('/api/knowledge?limit=200&offset=' + docs.length, {cache:'no-store'});const rows=await res.json();if(!res.ok)throw new Error(rows.error||'加载失败');setDocs(prev=>[...prev,...rows]);setHasMore(res.headers.get('X-Knowledge-Has-More')==='true');setTotal(Number(res.headers.get('X-Knowledge-Total')||0)) } catch(e) {setError(e instanceof Error?e.message:'加载失败')} finally {setLoading(false)}
  }

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h2 className="text-base font-semibold">原有文档</h2>
          <p className="mt-1 text-sm text-muted-foreground">保留原文档编辑入口；已纳管记录必须通过提案修改</p>
        </div>
        <Link href="/knowledge/new" className="inline-flex items-center justify-center gap-1.5 rounded-md bg-foreground px-3 py-2 text-sm font-medium text-background transition-opacity hover:opacity-90">
          + 新建文档
        </Link>
      </div>

      <div className="grid gap-3 lg:grid-cols-[minmax(0,1fr)_220px]">
        <input
          value={search}
          onChange={(event) => setSearch(event.target.value)}
          placeholder="在当前已加载文档中查询标题、内容或标签..."
          className="h-10 w-full rounded-md border border-border bg-background px-3 text-sm outline-none focus:border-primary/30 focus:ring-1 focus:ring-primary/20"
        />
        <select
          value={category}
          onChange={(event) => setCategory(event.target.value)}
          className="h-10 rounded-md border border-border bg-background px-3 text-sm outline-none focus:border-primary/30 focus:ring-1 focus:ring-primary/20"
        >
          <option value="">全部分类</option>
          {categories.map((item) => (
            <option key={item} value={item}>{item}</option>
          ))}
        </select>
      </div>

      <p className="text-xs text-muted-foreground">已加载 {docs.length} / {total} 项。此处筛选只覆盖已加载文档，未纳管内容尚未经过正式审核。</p>
      {message && <p role="status" className="text-sm text-muted-foreground">{message}</p>}
      <BulkActionBar
        selectedCount={selectedIds.length}
        visibleCount={filteredDocs.length}
        allSelected={allSelected}
        deleting={deleting}
        onToggleAll={toggleAll}
        onClear={() => setSelectedIds([])}
        onDelete={handleBulkDelete}
      />

      {error && (
        <div className="rounded-lg border border-destructive/25 bg-destructive/10 px-4 py-3 text-sm text-destructive">
          {error}
        </div>
      )}

      {loading ? (
        <div className="rounded-lg border border-dashed border-border py-20 text-center text-sm text-muted-foreground">
          正在加载知识库...
        </div>
      ) : filteredDocs.length === 0 ? (
        <div className="flex flex-col items-center justify-center rounded-lg border border-dashed border-border py-20">
          <p className="text-sm text-muted-foreground">暂无文档</p>
          <Link href="/knowledge/new" className="mt-3 text-sm text-primary hover:underline">从本地 Markdown 创建第一篇文档</Link>
        </div>
      ) : (
        <div className="space-y-2">
          {filteredDocs.map((doc) => (
            <div key={doc.id} className="rounded-lg border border-border bg-card px-4 py-3 transition-colors hover:border-primary/10 hover:bg-secondary/30">
              <div className="flex items-start gap-3">
                <input
                  type="checkbox"
                  checked={selectedIds.includes(doc.id)}
                  onChange={() => toggleSelection(doc.id)}
                  className="mt-1 h-4 w-4 shrink-0 rounded border-border"
                />
                <Link href={`/knowledge/${doc.id}`} className="min-w-0 flex-1">
                  <div className="flex items-center justify-between gap-3">
                    <h3 className="truncate text-sm font-medium">{doc.title}</h3>
                    {doc._governance && <span className="text-xs text-primary">已纳管 v{doc._governance.revision} · {doc._governance.publication_state === "published" ? "已发布" : "未发布"}</span>}
                    {doc.category && <span className="shrink-0 rounded bg-secondary px-1.5 py-0.5 text-[11px] text-muted-foreground">{doc.category}</span>}
                  </div>
                  {doc.tags && doc.tags.length > 0 && (
                    <div className="mt-2 flex flex-wrap gap-1">
                      {doc.tags.map((tag) => <span key={tag} className="rounded-full bg-secondary/70 px-2 py-0.5 text-[10px] text-muted-foreground">{tag}</span>)}
                    </div>
                  )}
                </Link>
              </div>
              <div className="mt-2 flex items-center justify-between gap-3">
                <p className="text-xs text-muted-foreground">更新于 {new Date(doc.updated_at).toLocaleDateString("zh-CN")}</p>
                <div className="flex items-center gap-2">
                  {doc._governance && <Link href={`/knowledge/assets/${doc._governance.id}`} className="text-xs text-primary hover:underline">正式版本</Link>}
                  <Link href={`/knowledge/${doc.id}/edit`} className="rounded-md border border-border px-2 py-1 text-xs text-muted-foreground transition-colors hover:text-foreground">编辑</Link>
                  <KnowledgeDeleteButton id={doc.id} title={doc.title} managed={Boolean(doc._governance)} onDeleted={() => setDocs((prev) => prev.filter((item) => item.id !== doc.id))} />
                </div>
              </div>
            </div>
          ))}
        </div>
      )}
      {hasMore && <button onClick={loadMore} disabled={loading} className="rounded-md border border-border px-3 py-2 text-sm disabled:opacity-40">继续加载旧文档</button>}
    </div>
  )
}

/** XMZUPDATE 20261211 原列表只在明确加载范围内作字面匹配，不拼接数据库过滤表达式。 */
function matchesKnowledge(doc: KnowledgeDocument, keyword: string): boolean {
  const text = [
    doc.title,
    doc.content,
    doc.category,
    doc.source,
    ...(doc.tags || []),
  ].join(" ").toLowerCase()
  return text.includes(keyword)
}
