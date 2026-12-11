import { parsePrivateStorageKey, safeAttachmentHeaders } from "@/lib/files/private-storage"
import { readFile } from "node:fs/promises"
import { NextResponse } from "next/server"
import { resolveStoredFileDownload } from "@/lib/files/download"
import { getLocalFilesRoot, resolveLocalStoragePath } from "@/lib/files/local-storage"
import { createClient } from "@/lib/supabase/server"

export const runtime = "nodejs"

/** XMZUPDATE 20261211 私有附件经当前用户JWT读取，旧URL禁止任意服务端抓取。 */
export async function GET(request: Request, { params }: { params: { id: string } }) {
  const supabase = createClient()
  const preview = new URL(request.url).searchParams.get("preview") === "1"
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return NextResponse.json({ error: "未登录" }, { status: 401 })

  const { data: file, error } = await supabase
    .from("files")
    .select("*")
    .eq("id", params.id)
    .eq("user_id", user.id)
    .is("deleted_at", null)
    .single()

  if (error || !file) return NextResponse.json({ error: "文件不存在" }, { status: 404 })

  const locator=String(file.storage_path || "")
  const storageKey=parsePrivateStorageKey(locator,user.id,process.env.NEXT_PUBLIC_SUPABASE_URL || "")
  if (storageKey) {
    const { data: blob, error }=await supabase.storage.from("user-files").download(storageKey) // 固定桶与本人键，由Storage RLS二次授权。
    if (error || !blob) return NextResponse.json({ error: "文件暂不可用，请检查存储权限。" }, { status: 404 })
    return new NextResponse(await blob.arrayBuffer(), { headers: safeAttachmentHeaders(blob.type || "application/octet-stream",file.file_name,preview) })
  }
  if (locator.startsWith("storage:") || /^https?:/i.test(locator)) return NextResponse.json({ error: "附件地址未经允许，无法下载。" }, { status: 404 })
  const download = resolveStoredFileDownload(file)
  if (download.kind === "missing") return NextResponse.json({ error: "文件地址无效" }, { status: 404 })

  if (download.kind === "remote") return NextResponse.json({ error: "附件地址未经允许。" }, { status: 404 })

  if (download.kind === "local") {
    if (!download.storagePath.startsWith(`local:${user.id}/`)) return NextResponse.json({ error: "文件地址无效" }, { status: 404 }) // 本人元数据不能借用其他用户的本地文件。
    const localPath = resolveLocalStoragePath(getLocalFilesRoot(), download.storagePath)
    if (!localPath) return NextResponse.json({ error: "文件地址无效" }, { status: 404 })
    const bytes = await readFile(localPath)
    return new NextResponse(toArrayBuffer(bytes), {
      headers: safeAttachmentHeaders(download.contentType,download.fileName,preview),
    })
  }

  return new NextResponse(toArrayBuffer(download.bytes), {
    headers: safeAttachmentHeaders(download.contentType,download.fileName,preview),
  })
}

function toArrayBuffer(bytes: Uint8Array): ArrayBuffer {
  return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer
}
