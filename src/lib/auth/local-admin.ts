export const ADMIN_LOGIN_NAME = "徐小美"
export const ADMIN_REMEMBER_FLAG = "xmz-os-admin-login"
export const REMEMBER_CREDENTIALS_KEY = "xmz-os-remembered-login"

export function isAdminLoginName(value: string): boolean {
  return value.trim() === ADMIN_LOGIN_NAME
}

export function normalizeLoginName(value: string): string {
  return value.trim().toLowerCase()
}

/** XMZUPDATE 20261211 兼容旧调用方，但本地标记不再具有任何授权含义。 */
export function buildLocalAdminHeaders(_enabled: boolean): Record<string, string> {
  return {} // 实际访问身份只由 Supabase 会话验证。
}

/** XMZADD 20261211 在任意工作台入口清除旧明文口令，仅保留账号作为输入便利。 */
export function migrateRememberedAccount(storage: Pick<Storage, "getItem" | "setItem" | "removeItem">): string {
  try {
    const saved=storage.getItem(REMEMBER_CREDENTIALS_KEY)
    if (!saved) return ""
    const parsed=JSON.parse(saved)
    if (typeof parsed?.email === "string" && parsed.email.length <= 320) {
      storage.setItem(REMEMBER_CREDENTIALS_KEY, JSON.stringify({ email: parsed.email })) // 迁移时不复制旧password字段。
      return parsed.email
    }
    storage.removeItem(REMEMBER_CREDENTIALS_KEY)
  } catch {
    try { storage.removeItem(REMEMBER_CREDENTIALS_KEY) } catch { /* 浏览器存储不可用不能阻断真实会话认证。 */ }
  }
  return ""
}
