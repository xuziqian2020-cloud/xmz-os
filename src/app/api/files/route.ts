import { NextResponse } from "next/server"
import { createClient } from "@/lib/supabase/server"

/** XMZUPDATE 20261211 文件列表只返回展示元数据，附件字节与定位信息留在受控下载入口。 */
export async function GET(request: Request) {
  const supabase=createClient()
  const { data: { user } }=await supabase.auth.getUser()
  if (!user) return NextResponse.json({ error: "未登录" }, { status: 401 })
  const projectId=new URL(request.url).searchParams.get("project_id")
  let query=supabase.from("files").select("id,user_id,project_id,file_name,file_type,file_size,remark,created_at,updated_at,deleted_at").eq("user_id",user.id).is("deleted_at",null).order("created_at", { ascending: false })
  if (projectId) query=query.eq("project_id",projectId)
  const { data, error }=await query
  if (error) return NextResponse.json({ error: "文件列表读取失败。" }, { status: 500 })
  return NextResponse.json((data || []).map(file=>({ ...file, can_download: true })), { headers: { "Cache-Control": "no-store" } })
}
