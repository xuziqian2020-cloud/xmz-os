import { NextResponse } from "next/server"
import { authenticateExistingAccount } from "@/lib/auth/password-login"
import { isSupabaseReady } from "@/lib/supabase/config"
import { createClient } from "@/lib/supabase/server"

/** XMZUPDATE 20261211 按用户要求恢复徐小美免输密码登录，沿用服务端既有快捷账号建立会话。 */
export async function POST(request: Request) {
  if (!isSupabaseReady()) return NextResponse.json({ error: "登录服务尚未配置。" }, { status: 503 })
  const origin = request.headers.get("origin") // 防止外部站点替换用户当前登录会话。
  const requestUrl = new URL(request.url)
  const publicHost = request.headers.get("x-forwarded-host")?.split(",")[0].trim() || request.headers.get("host") || requestUrl.host // Netlify内部地址不能当成浏览器访问地址。
  const publicProtocol = request.headers.get("x-forwarded-proto")?.split(",")[0].trim() || requestUrl.protocol.slice(0, -1)
  const publicOrigin = process.env.URL || `${publicProtocol}://${publicHost}` // 优先使用平台声明的原站点地址。
  if (origin && origin !== requestUrl.origin && origin !== publicOrigin) return NextResponse.json({ error: "请求来源无效。" }, { status: 403 })
  const supabase = createClient()
  const adminEmail = process.env.XMZ_ADMIN_EMAIL || "xuxiaomei@xmz-os.local" // 复用原快捷账号，保持原数据归属。
  const adminPassword = process.env.XMZ_ADMIN_PASSWORD || "xmz-admin-local-password-2026" // 原有配置仅在服务端使用，不返回浏览器。
  const suffix = Buffer.from(process.env.NEXT_PUBLIC_SUPABASE_URL || "local").toString("hex").slice(0, 12) // 兼容旧版按项目生成的快捷账号。
  const candidates = Array.from(new Set([adminEmail, "xuxiaomei@xmz.local", `xuxiaomei-${suffix}@xmz.local`]))
  for (const email of candidates) {
    const result = await authenticateExistingAccount(supabase, email, adminPassword) // 用户无需输入密码，认证仍由原账号完成。
    if (result.ok) return NextResponse.json({ ok: true, mode: "supabase", message: "登录成功" }, { headers: { "Cache-Control": "no-store" } })
  }
  return NextResponse.json({ error: "快捷登录暂不可用，请稍后重试。" }, { status: 401, headers: { "Cache-Control": "no-store" } })
}
