const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i // 桶中的用户和新对象必须有固定UUID边界。

/** XMZADD 20261211 将私有桶定位符解析为本人对象键，旧URL只做同源兼容，不直接请求。 */
export function parsePrivateStorageKey(locator: string, userId: string, serviceUrl: string): string | null {
  if (!UUID.test(userId)) return null
  let key: string
  if (locator.startsWith("storage:user-files/")) {
    key=locator.slice("storage:user-files/".length)
    const parts=key.split("/") // 新对象不使用用户文件名，避免目录含义进入授权。
    return parts.length===2 && parts[0]===userId && UUID.test(parts[1]) ? key : null
  }
  try {
    const url=new URL(locator)
    const base=new URL(serviceUrl)
    const prefix="/storage/v1/object/public/user-files/" // 只适配本项目旧getPublicUrl地址。
    if (url.protocol!=="https:" || url.origin!==base.origin || url.username || url.password || url.search || url.hash || !url.pathname.startsWith(prefix)) return null
    const raw=locator.slice(locator.indexOf(prefix)+prefix.length) // 在URL归一化之前检查编码穿越，不能让解析器静默消去父目录。
    if (/%(?:2e|2f|5c|00)/i.test(raw)) return null
    key=decodeURIComponent(url.pathname.slice(prefix.length))
    if (Array.from(key).some(character=>character.charCodeAt(0)<32 || character.charCodeAt(0)===92) || /%(?:2e|2f|5c|00)/i.test(key)) return null
    const parts=key.split("/")
    if (parts[0]!==userId || parts.length<2 || parts.some(part=>!part || part==="." || part==="..")) return null
    return key
  } catch { return null }
}

/** XMZADD 20261211 所有来源附件使用同一预览白名单，主动文档不进入本站可执行上下文。 */
export function safeAttachmentHeaders(contentType: string, fileName: string, preview: boolean): Record<string,string> {
  const mime=contentType.split(";")[0].trim().toLowerCase()
  const allowed=["image/png","image/jpeg","image/webp","image/gif","application/pdf","text/plain","text/csv","application/json"] // HTML、SVG和未知类型一律下载。
  const safeInline=preview && allowed.includes(mime)
  return { "content-type": safeInline ? contentType : "application/octet-stream", "content-disposition": `${safeInline ? "inline" : "attachment"}; filename*=UTF-8''${encodeURIComponent(fileName)}`, "cache-control": "no-store", "x-content-type-options": "nosniff", "content-security-policy": "sandbox; default-src 'none'; frame-ancestors 'self'" }
}
