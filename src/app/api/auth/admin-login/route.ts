import { NextResponse } from "next/server"
import { authenticateExistingAccount } from "@/lib/auth/password-login"
import { isSupabaseReady } from "@/lib/supabase/config"
import { createClient } from "@/lib/supabase/server"

/** XMZUPDATE 20261211 既有别名仍可登录，但必须校验用户输入的真实密码。 */
export async function POST(request: Request) {
  if (!isSupabaseReady()) return NextResponse.json({ error: "登录服务尚未配置。" }, { status: 503 })
  const origin=request.headers.get("origin") // 阻止其他站点借用登录入口替换用户会话。
  if (origin && origin!==new URL(request.url).origin) return NextResponse.json({ error: "请求来源无效。" }, { status: 403 })
  let body: { password?: unknown }
  try { body=await request.json() } catch { return NextResponse.json({ error: "请求格式无效。" }, { status: 400 }) }
  if (!body || typeof body!=="object" || Array.isArray(body) || typeof body.password!=="string") return NextResponse.json({ error: "请输入登录密码。" }, { status: 400 })
  const email=process.env.XMZ_ADMIN_EMAIL || "xuxiaomei@xmz-os.local" // 保留既有账号别名，不生成新账户或回退本地管理员。
  const result=await authenticateExistingAccount(createClient(),email,body.password)
  if (!result.ok) return NextResponse.json({ error: result.message }, { status: 401 })
  return NextResponse.json({ ok: true, mode: "supabase", message: "登录成功" }, { headers: { "Cache-Control": "no-store" } })
}
