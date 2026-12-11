import { NextResponse } from "next/server"
import { createClient } from "@/lib/supabase/server"

export async function PUT(request: Request, { params }: { params: { id: string } }) {
  const supabase = createClient()
  const { data: { user } }=await supabase.auth.getUser()
  if (!user) return NextResponse.json({ error: "未登录" }, { status: 401 })
  const body = await request.json()
  const allowed=["provider_name","provider_type","base_url","default_model","is_enabled","api_key"] // owner与系统字段不能由请求体改写。
  const patch=Object.fromEntries(Object.entries(body || {}).filter(([key,value])=>allowed.includes(key) && value!==undefined && (key!=="api_key" || (typeof value==="string" && value.trim().length>0))))

  const { data, error } = await supabase
    .from("ai_providers")
    .update({ ...patch, updated_at: new Date().toISOString() })
    .eq("id", params.id)
    .select("id,provider_name,provider_type,base_url,default_model,is_enabled,created_at,updated_at")
    .single()

  if (error) return NextResponse.json({ error: error.message }, { status: 500 })
  return NextResponse.json(data)
}

export async function DELETE(_request: Request, { params }: { params: { id: string } }) {
  const supabase = createClient()
  const { data: { user } }=await supabase.auth.getUser()
  if (!user) return NextResponse.json({ error: "未登录" }, { status: 401 })
  const { error } = await supabase
    .from("ai_providers")
    .update({ deleted_at: new Date().toISOString() })
    .eq("id", params.id)

  if (error) return NextResponse.json({ error: error.message }, { status: 500 })
  return NextResponse.json({ ok: true })
}
