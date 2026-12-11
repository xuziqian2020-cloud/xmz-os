import assert from "node:assert/strict"
import { describe, it } from "node:test"
import { parsePrivateStorageKey, safeAttachmentHeaders } from "./private-storage"

/** XMZADD 20261211 验证私有附件定位只能归属当前用户和固定项目桶。 */
describe("private storage locator", () => {
  const owner="10000000-0000-4000-8000-000000000001"
  const object="20000000-0000-4000-8000-000000000001"
  const base="https://example.supabase.co"
  it("识别新定位符与旧同源公开地址而不请求外部URL", () => {
    assert.equal(parsePrivateStorageKey("storage:user-files/"+owner+"/"+object,owner,base),owner+"/"+object)
    assert.equal(parsePrivateStorageKey(base+"/storage/v1/object/public/user-files/"+owner+"/note%20中文.md",owner,base),owner+"/note 中文.md")
    assert.equal(parsePrivateStorageKey(base+"/storage/v1/object/public/user-files/"+owner+"/x.txt",owner,base),owner+"/x.txt")
  })
  it("拒绝跨用户、其他桶和任意HTTP目标", () => {
    assert.equal(parsePrivateStorageKey("storage:user-files/"+object+"/"+object,owner,base),null)
    assert.equal(parsePrivateStorageKey("https://other.example/"+owner,owner,base),null)
    assert.equal(parsePrivateStorageKey(base+"/storage/v1/object/public/other/"+owner+"/x",owner,base),null)
    assert.equal(parsePrivateStorageKey("http://127.0.0.1/admin",owner,base),null)
  })
  it("拒绝路径穿越、编码分隔符、认证和查询凭据", () => {
    const prefix=base+"/storage/v1/object/public/user-files/"+owner+"/"
    for(const suffix of ["%2e%2e/x","x%2f..%2fy","x%5c..%5cy","%00x","%252e%252e/x","x?token=secret"]){
      assert.equal(parsePrivateStorageKey(prefix+suffix,owner,base),null)
    }
    assert.equal(parsePrivateStorageKey(base.replace("https://","https://user:pass@")+"/storage/v1/object/public/user-files/"+owner+"/x",owner,base),null)
  })
})

/** XMZADD 20261211 data/local/Storage共同使用的响应头拒绝主动文档内联。 */
it("主动文档即使请求预览也只能隔离下载",()=>{
  const headers=safeAttachmentHeaders("text/html","sample.html",true)
  assert.equal(headers["content-type"],"application/octet-stream")
  assert.match(headers["content-disposition"],/^attachment;/)
  assert.equal(headers["x-content-type-options"],"nosniff")
  assert.match(headers["content-security-policy"],/sandbox/)
  assert.match(safeAttachmentHeaders("image/png","sample.png",true)["content-disposition"],/^inline;/)
})
