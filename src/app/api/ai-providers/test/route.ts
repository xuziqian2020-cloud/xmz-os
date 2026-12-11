import { NextResponse } from "next/server"
import { createClient } from "@/lib/supabase/server"

export async function POST(request: Request) {
  const supabase=createClient()
  const { data: { user } }=await supabase.auth.getUser()
  if (!user) return NextResponse.json({ error: "未登录" }, { status: 401 })
  let body = await request.json()
  if (!body || typeof body!=="object") return NextResponse.json({ error: "请求无效" }, { status: 400 })
  if (typeof body.id==="string" && !body.id.startsWith("local-")) {
    const { data, error }=await supabase.from("ai_providers").select("base_url,api_key").eq("id",body.id).eq("user_id",user.id).is("deleted_at",null).maybeSingle() // 已保存配置的Key仅在服务端使用。
    if (error || !data) return NextResponse.json({ error: "配置不存在。" }, { status: 404 })
    body=data
  }
  const baseUrl = String(body.base_url || "").replace(/\/$/, "")
  const apiKey = String(body.api_key || "")

  if (!baseUrl || !apiKey) {
    return NextResponse.json({ error: "请先填写 API 地址和 API Key" }, { status: 400 })
  }

  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), 8000)

  try {
    const res = await fetch(`${baseUrl}/models`, {
      headers: { Authorization: `Bearer ${apiKey}` },
      signal: controller.signal,
    })

    if (!res.ok) {
      return NextResponse.json({ error: `连接失败：HTTP ${res.status}` }, { status: 400 })
    }

    return NextResponse.json({ ok: true })
  } catch (e: any) {
    return NextResponse.json({ error: e.name === "AbortError" ? "连接超时" : "连接失败，请检查 API 地址" }, { status: 400 })
  } finally {
    clearTimeout(timer)
  }
}
