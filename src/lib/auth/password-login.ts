type AuthError = { message?: string } | null
type AuthData = { session?: unknown | null } | null

export type PasswordAuthClient = {
  auth: {
    signInWithPassword(params: { email: string; password: string }): Promise<{ data: AuthData; error: AuthError }>
    signUp(params: { email: string; password: string }): Promise<{ data: AuthData; error: AuthError }>
  }
}

export type PasswordAuthResult =
  | { ok: true; mode: "signed-in" | "signed-up" }
  | { ok: false; reason: "invalid-credentials" | "email-confirmation-required" | "auth-error"; message: string }

function isExistingUserError(message: string): boolean {
  const normalized = message.toLowerCase()
  return normalized.includes("already") || normalized.includes("registered") || normalized.includes("exists")
}

export async function signInOrSignUpWithPassword(
  client: PasswordAuthClient,
  email: string,
  password: string
): Promise<PasswordAuthResult> {
  const normalizedEmail = email.trim().toLowerCase()

  const signInResult = await client.auth.signInWithPassword({
    email: normalizedEmail,
    password,
  })

  if (!signInResult.error) {
    return { ok: true, mode: "signed-in" }
  }

  const signUpResult = await client.auth.signUp({
    email: normalizedEmail,
    password,
  })

  if (signUpResult.error) {
    if (isExistingUserError(signUpResult.error.message || "")) {
      return {
        ok: false,
        reason: "invalid-credentials",
        message: "这个邮箱已经注册过，请检查密码是否正确。",
      }
    }

    return {
      ok: false,
      reason: "auth-error",
      message: signUpResult.error.message || "登录失败，请稍后再试。",
    }
  }

  if (signUpResult.data?.session) {
    return { ok: true, mode: "signed-up" }
  }

  return {
    ok: false,
    reason: "email-confirmation-required",
    message: "账号已创建，但 Supabase 仍要求邮箱确认。请在 Supabase Auth 设置里关闭 Confirm email。",
  }
}

/** XMZADD 20261211 兼容别名仅登录已有账号，必须取得真实会话，不自动注册。
 * XMZUPDATE 20261211 兼容原快捷入口在服务端提供既有账号凭据。 */
export async function authenticateExistingAccount(client: Pick<PasswordAuthClient, "auth"> | { auth: Pick<PasswordAuthClient["auth"], "signInWithPassword"> }, email: string, password: string): Promise<PasswordAuthResult> {
  if (!email.trim() || password.length < 6 || password.length > 1024) return { ok: false, reason: "invalid-credentials", message: "请输入账号与实际登录密码。" }
  const result = await client.auth.signInWithPassword({ email: email.trim().toLowerCase(), password }) // 由对应登录入口提供凭据，成功必须取得原账号真实会话。
  if (result.error || !result.data?.session) return { ok: false, reason: "invalid-credentials", message: "账号或密码不正确。" }
  return { ok: true, mode: "signed-in" }
}
