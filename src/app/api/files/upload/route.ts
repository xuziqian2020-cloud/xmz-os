import { randomUUID } from "node:crypto"
import { NextResponse } from "next/server"
import { createClient } from "@/lib/supabase/server"
import { getLocalFilesRoot, saveLocalFallbackFile } from "@/lib/files/local-storage"
import { uploadToStorageBucket } from "@/lib/files/upload"

export const runtime = "nodejs"

const MAX_DATABASE_FALLBACK_DATA_URL_BYTES = 2 * 1024 * 1024
const MAX_DATABASE_FALLBACK_FILE_BYTES = 5 * 1024 * 1024

/** XMZUPDATE 20261211 上传前确认项目归属，附件使用私有定位符与不可覆盖对象键。 */
export async function POST(request: Request) {
  const supabase = createClient()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return NextResponse.json({ error: "未登录" }, { status: 401 })

  const formData = await request.formData()
  const file = formData.get("file") as File
  if (!file || typeof file.arrayBuffer !== "function") return NextResponse.json({ error: "未选择文件" }, { status: 400 })
  const projectId = formData.get("project_id")?.toString() || null
  if (projectId) {
    const { data: project, error }=await supabase.from("projects").select("id").eq("id",projectId).eq("user_id",user.id).is("deleted_at",null).maybeSingle() // 项目ID不能绕过本人归属。
    if (error || !project) return NextResponse.json({ error: "所属项目不存在或无权使用。" }, { status: 400 })
  }
  const relativePath = sanitizeRelativePath(formData.get("relative_path")?.toString() || "")
  const displayName = relativePath || file.name

  const fileName = `${user.id}/${randomUUID()}` // 显示名只作展示，不进入授权对象键。
  const fileType = inferFileType(file.name, file.type)

  let storagePath = ""
  const { error: uploadError } = await uploadToStorageBucket(supabase.storage.from("user-files"), fileName, file)

  if (!uploadError) {
    storagePath = `storage:user-files/${fileName}` // 私有桶不保存公开URL或短期签名。
  } else {
    if (/permission|policy|row.level|unauthori[sz]ed|forbidden/i.test(uploadError.message || "")) return NextResponse.json({ error: "附件存储权限不足，请联系管理流程处理。" }, { status: 403 }) // 权限拒绝不能通过云数据库兜底绕过。
    if (canUseLocalFallback() && shouldUseLocalFallback(file)) {
      storagePath = await saveLocalFallbackFile(getLocalFilesRoot(), user.id, displayName, file)
    } else if (file.size > MAX_DATABASE_FALLBACK_FILE_BYTES) {
      return NextResponse.json({ error: "文件上传失败，请确认 Supabase Storage 已创建 user-files bucket。超过 5MB 的文件不能使用数据库兜底保存。" }, { status: 500 })
    } else {
      const buffer = Buffer.from(await file.arrayBuffer())
      storagePath = `data:${file.type || "application/octet-stream"};base64,${buffer.toString("base64")}`
    }
  }

  const { data, error } = await supabase.from("files").insert({
    user_id: user.id, project_id: projectId, file_name: displayName, file_type: fileType,
    file_size: file.size, storage_path: storagePath,
  }).select("id,user_id,project_id,file_name,file_type,file_size,remark,created_at,updated_at,deleted_at").single()

  if (error) return NextResponse.json({ error: error.message }, { status: 500 })
  return NextResponse.json({ ...data, can_download: true })
}

function sanitizeRelativePath(value: string): string {
  const normalized = value.replace(/\\/g, "/").split("/").map((part) => part.trim()).filter(Boolean)
  const safeParts = normalized.filter((part) => part !== "." && part !== "..")
  return safeParts.join("/")
}

function shouldUseLocalFallback(file: File): boolean {
  const contentType = file.type || "application/octet-stream"
  const dataUrlBytes = `data:${contentType};base64,`.length + Math.ceil(file.size / 3) * 4
  return dataUrlBytes > MAX_DATABASE_FALLBACK_DATA_URL_BYTES
}

function canUseLocalFallback(): boolean {
  return process.env.NETLIFY !== "true"
}

function inferFileType(fileName: string, mimeType: string): string {
  const extension = fileName.split(".").pop()?.toLowerCase()
  if (extension) return extension
  const normalized = (mimeType || "").toLowerCase()
  if (normalized.includes("pdf")) return "pdf"
  if (normalized.includes("wordprocessingml")) return "docx"
  if (normalized.includes("spreadsheetml")) return "xlsx"
  if (normalized.includes("presentationml")) return "pptx"
  if (normalized.startsWith("image/")) return normalized.replace("image/", "")
  return "file"
}
