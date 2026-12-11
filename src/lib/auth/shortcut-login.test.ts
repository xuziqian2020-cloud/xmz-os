import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { runInNewContext } from "node:vm"
import { describe, it } from "node:test"
import ts from "typescript"
import { authenticateExistingAccount } from "./password-login"
import * as localAdmin from "./local-admin"

/** XMZADD 20261211 隔离网络与浏览器依赖，直接执行真实登录源码以验证用户既有入口。 */
function loadSource(file: string, dependencies: Record<string, unknown>, globals: Record<string, unknown> = {}) {
  const compiled = ts.transpileModule(readFileSync(new URL(file, import.meta.url), "utf8"), { compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX } }).outputText
  const exports: Record<string, any> = {}
  runInNewContext(compiled, { exports, require: (name: string) => { if (!(name in dependencies)) throw new Error("Unexpected dependency: " + name); return dependencies[name] }, ...globals })
  return exports
}

/** XMZADD 20261211 只替代远程认证传输，不替代快捷登录接口中的业务判断。 */
function routeFixture(authenticate: (params: any) => Promise<any>) {
  const calls: any[] = []
  const client = { auth: { async signInWithPassword(params: any) { calls.push(params); return authenticate(params) } } }
  const route = loadSource("../../app/api/auth/admin-login/route.ts", {
    "next/server": { NextResponse: { json: (body: unknown, init: ResponseInit) => Response.json(body, init) } },
    "@/lib/auth/password-login": { authenticateExistingAccount },
    "@/lib/supabase/config": { isSupabaseReady: () => true },
    "@/lib/supabase/server": { createClient: () => client },
  }, { process: { env: { XMZ_ADMIN_EMAIL: "shortcut@example.test", XMZ_ADMIN_PASSWORD: "synthetic-shortcut-password", NEXT_PUBLIC_SUPABASE_URL: "https://example.supabase.co" } }, Buffer, URL })
  return { post: route.POST, calls }
}

/** XMZADD 20261211 获取真实表单的渲染状态，同时避免测试接触浏览器持久数据。 */
function loginFixture(name: string, password = "") {
  const states: unknown[] = [name, password, false, "", "", false, false]
  const requests: any[] = []
  const destinations: string[] = []
  const jsx = (type: any, props: any) => ({ type, props })
  const page = loadSource("../../app/login/page.tsx", {
    react: { useState: () => [states.shift(), () => {}], useEffect: () => {} },
    "react/jsx-runtime": { jsx, jsxs: jsx },
    "next/navigation": { useRouter: () => ({ push: (url: string) => destinations.push(url), refresh: () => {} }) },
    "lucide-react": {},
    "@/lib/auth/local-admin": localAdmin,
    "@/lib/auth/password-login": {},
    "@/lib/supabase/client": {},
    "@/lib/supabase/demo": { isDemoMode: () => false },
  }, { fetch: async (url: string, init: any) => { requests.push({ url, init }); return { ok: true, json: async () => ({ ok: true, mode: "supabase" }) } } })
  return { tree: page.default(), requests, destinations }
}

/** XMZADD 20261211 沿真实JSX节点定位交互控件，防止只验证字符串而漏掉条件渲染。 */
function findNode(tree: any, matches: (node: any) => boolean): any {
  if (!tree || typeof tree !== "object") return undefined
  if (matches(tree)) return tree
  const children = tree.props?.children
  for (const child of Array.isArray(children) ? children : [children]) { const found = findNode(child, matches); if (found) return found }
}

/** XMZADD 20261211 锁定用户确认的徐小美免输密码入口及普通邮箱原流程。 */
describe("restored Xiaomei shortcut login", () => {
  it("徐小美不填密码也能提交，且不显示密码框", async () => {
    const fixture = loginFixture("徐小美")
    assert.equal(findNode(fixture.tree, node => node.type === "button").props.disabled, false)
    assert.equal(findNode(fixture.tree, node => node.type === "input" && node.props.type === "password"), undefined)
    await findNode(fixture.tree, node => node.type === "form").props.onSubmit({ preventDefault() {} })
    assert.equal(fixture.requests[0]?.url, "/api/auth/admin-login")
    assert.equal(fixture.requests[0]?.init.body, undefined)
    assert.deepEqual(fixture.destinations, ["/dashboard"])
  })
  it("普通邮箱仍显示密码框，空密码不能提交", () => {
    const fixture = loginFixture("owner@example.test")
    assert.equal(findNode(fixture.tree, node => node.type === "button").props.disabled, true)
    assert.ok(findNode(fixture.tree, node => node.type === "input" && node.props.type === "password"))
  })
  it("快捷接口不要求请求体，复用服务端既有账号凭据并建立真实会话", async () => {
    const fixture = routeFixture(async () => ({ data: { session: { access_token: "synthetic-session" } }, error: null }))
    const response = await fixture.post(new Request("https://app.example.test/api/auth/admin-login", { method: "POST" }))
    assert.equal(response.status, 200)
    assert.equal((await response.json()).ok, true)
    assert.equal(fixture.calls[0].email, "shortcut@example.test")
    assert.equal(fixture.calls[0].password, "synthetic-shortcut-password")
  })
  it("原主别名不可用时继续尝试原兼容账号", async () => {
    const fixture = routeFixture(async params => params.email === "xuxiaomei@xmz.local" ? { data: { session: {} }, error: null } : { data: { session: null }, error: { message: "invalid" } })
    const response = await fixture.post(new Request("https://app.example.test/api/auth/admin-login", { method: "POST" }))
    assert.equal(response.status, 200)
    assert.equal(fixture.calls.length, 2)
  })
  it("远程会话失败时不返回虚假的登录成功", async () => {
    const fixture = routeFixture(async () => ({ data: { session: null }, error: { message: "invalid" } }))
    const response = await fixture.post(new Request("https://app.example.test/api/auth/admin-login", { method: "POST" }))
    assert.equal(response.status, 401)
    assert.notEqual((await response.json()).ok, true)
  })
  it("Netlify内部转发地址不应阻止原站点的快捷登录", async () => {
    const fixture = routeFixture(async () => ({ data: { session: {} }, error: null }))
    const response = await fixture.post(new Request("http://localhost:8888/api/auth/admin-login", { method: "POST", headers: { origin: "https://app.example.test", host: "localhost:8888", "x-forwarded-host": "app.example.test", "x-forwarded-proto": "https" } }))
    assert.equal(response.status, 200)
    assert.equal(fixture.calls.length, 1)
  })
  it("其他站点不能借快捷入口替换当前会话", async () => {
    const fixture = routeFixture(async () => { throw new Error("must not authenticate") })
    const response = await fixture.post(new Request("https://app.example.test/api/auth/admin-login", { method: "POST", headers: { origin: "https://other.example.test" } }))
    assert.equal(response.status, 403)
    assert.equal(fixture.calls.length, 0)
  })
})
