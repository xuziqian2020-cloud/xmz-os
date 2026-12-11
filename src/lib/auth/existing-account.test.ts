import assert from "node:assert/strict"
import { describe, it } from "node:test"
import { authenticateExistingAccount } from "./password-login"

/** XMZADD 20261211 验证兼容登录必须使用实际密码，不能注册或伪造会话。 */
describe("existing account authentication", () => {
  it("空密码不得调用远程认证", async () => {
    let calls=0
    const client={auth:{async signInWithPassword(){calls++;return {data:{session:null},error:null}}}}
    assert.equal((await authenticateExistingAccount(client,"owner@example.test","")).ok,false)
    assert.equal(calls,0)
  })
  it("认证失败不尝试自动注册", async () => {
    let received:unknown
    const client={auth:{async signInWithPassword(value:unknown){received=value;return {data:{session:null},error:{message:"invalid"}}}}}
    assert.equal((await authenticateExistingAccount(client," Owner@Example.Test ","supplied-password")).ok,false)
    assert.deepEqual(received,{email:"owner@example.test",password:"supplied-password"})
  })
  it("只有实际 session 可以完成登录", async () => {
    const noSession={auth:{async signInWithPassword(){return {data:{session:null},error:null}}}}
    const session={auth:{async signInWithPassword(){return {data:{session:{access_token:"synthetic-session"}},error:null}}}}
    assert.equal((await authenticateExistingAccount(noSession,"a@example.test","password")).ok,false)
    assert.equal((await authenticateExistingAccount(session,"a@example.test","password")).ok,true)
  })
})
