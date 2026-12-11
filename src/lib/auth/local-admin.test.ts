import assert from "node:assert/strict"
import { describe, it } from "node:test"
import { buildLocalAdminHeaders, isAdminLoginName, normalizeLoginName, migrateRememberedAccount, REMEMBER_CREDENTIALS_KEY } from "./local-admin"

describe("local admin login helpers", () => {
  it("只允许既有别名触发需要密码的兼容入口", () => {
    assert.equal(isAdminLoginName("徐小美"), true)
    assert.equal(isAdminLoginName(" 徐小美 "), true)
    assert.equal(isAdminLoginName("admin"), false)
    assert.equal(isAdminLoginName("ADMIN"), false)
  })

  it("普通邮箱保持原邮箱登录流程", () => {
    assert.equal(isAdminLoginName("admin@example.com"), false)
    assert.equal(isAdminLoginName("xuxiaomei@example.com"), false)
  })

  it("普通登录名保持邮箱小写规范化", () => {
    assert.equal(normalizeLoginName(" User@Example.com "), "user@example.com")
  })

  it("旧本地标记不能生成授权请求头", () => {
    assert.deepEqual(buildLocalAdminHeaders(true), {})
    assert.deepEqual(buildLocalAdminHeaders(false), {})
  })
})

/** XMZADD 20261211 用纯内存存储确认升级不保留旧密码。 */
it("升级只保留账号，不保留password或其他字段",()=>{
  const values=new Map([[REMEMBER_CREDENTIALS_KEY,JSON.stringify({email:"owner@example.test",password:"synthetic-old-password",role:"admin"})]])
  const storage={getItem:(key:string)=>values.get(key)??null,setItem:(key:string,value:string)=>{values.set(key,value)},removeItem:(key:string)=>{values.delete(key)}}
  assert.equal(migrateRememberedAccount(storage),"owner@example.test")
  assert.deepEqual(JSON.parse(values.get(REMEMBER_CREDENTIALS_KEY)!),{email:"owner@example.test"})
})
