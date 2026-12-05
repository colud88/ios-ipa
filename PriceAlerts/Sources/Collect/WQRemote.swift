//
//  WQRemote.swift
//
//  远程配置：从 obsideo 拉一段密文，用 URL fragment 里的 key 解密，
//  拿到明文 JSON 作为 API 配置。失败就回退到内置的 Secrets。
//
//  URL 形如：
//    https://obsideo.io/s/<ID>#k=<64 hex>&n=<name>
//                              ^^^^^^^^^^^
//  fragment 不会发给服务器，key 只存在于客户端内存里。
//
//  obsideo 自己也可能在服务端/浏览器端再加密一层，所以这里做自适应：
//    ① 用 fragment 里的 key 解一次
//    ② 解出来是 JSON  → 完事（一层）
//    ③ 解出来还是 base64 → 用内层 key 再解一次（两层）
//    ④ 都不行 → 回退内置配置
//
//  密文格式（base64 URL-safe，去掉 = 填充）：
//    [nonce 12B][ciphertext][tag 16B]      AES-256-GCM
//

import Foundation
import CryptoKit

// MARK: - 配置

private enum WQRemoteConfig {
    /// obsideo 上的配置地址（fragment 里的 k 是外层 key）
    // 配置源，按顺序逐个试，第一个成功的用。
    //
    // ① 自己的服务器：放一个静态文件，URL 永远不变
    //    nginx: location = /config.enc { alias /opt/.../public/config.enc;
    //                                   default_type application/octet-stream;
    //                                   add_header Cache-Control "no-store"; }
    //    换配置只需 scp 覆盖，不用改代码、不用重新构建。
    //
    // ② Storj 直链：网页上传会换 ID，所以只当兜底。
    //    用 S3 API 覆盖同名 object 的话 URL 也不变。
    //
    // ③ 想换成 Vercel / Netlify / R2 只要往这个数组里加一行。
    // 直连我们自己的后台，不再走任何对象存储桶。
    static let defaultURLs: [String] = [
        "https://ken1kpljknzd14t.icu/config.enc",
    ]

    /// 内层 key：tools/encrypt_config.py 加密配置时用的那个。
    /// 如果 obsideo 是"上传什么就原样返回"，第一次解密就能拿到 JSON，用不到它。
    /// 如果 obsideo 又包了一层，就得再解一次。
    static let innerKeyHex =
        "561138012aef80acee06d00d12636d5f2c927b0b72dba743485208e91ebeaded"

    static let timeout: TimeInterval = 8
    static let cacheTTL: TimeInterval = 6 * 3600

    static let cacheKey = "WQRemoteConfigCache"
    static let cacheAtKey = "WQRemoteConfigCachedAt"
    static let cacheURLKey = "WQRemoteConfigCachedURL"
}

// MARK: - 状态

private let wqRemoteLock = NSLock()
private var wqRemoteCached: String?
private var wqRemoteLoaded = false
private var wqRemoteLastError: String?
private var wqRemoteLayerInfo: String = "?"

// MARK: - 缓存

private func wqRemoteReadCache(for url: String) -> String? {
    let d = UserDefaults.standard
    guard d.string(forKey: WQRemoteConfig.cacheURLKey) == url,
          let text = d.string(forKey: WQRemoteConfig.cacheKey),
          !text.isEmpty else { return nil }
    let at = d.double(forKey: WQRemoteConfig.cacheAtKey)
    guard at > 0, Date().timeIntervalSince1970 - at < WQRemoteConfig.cacheTTL else { return nil }
    return text
}

private func wqRemoteWriteCache(_ text: String, for url: String) {
    guard WQRemoteConfig.cacheTTL > 0 else { return }
    let d = UserDefaults.standard
    d.set(text, forKey: WQRemoteConfig.cacheKey)
    d.set(Date().timeIntervalSince1970, forKey: WQRemoteConfig.cacheAtKey)
    d.set(url, forKey: WQRemoteConfig.cacheURLKey)
}

private func wqRemoteClearCache() {
    let d = UserDefaults.standard
    d.removeObject(forKey: WQRemoteConfig.cacheKey)
    d.removeObject(forKey: WQRemoteConfig.cacheAtKey)
    d.removeObject(forKey: WQRemoteConfig.cacheURLKey)
}

// MARK: - hex / base64

private func wqHexToKey(_ hex: String) -> SymmetricKey? {
    guard hex.count == 64 else { return nil }
    var bytes = [UInt8]()
    bytes.reserveCapacity(32)
    var i = hex.startIndex
    while i < hex.endIndex {
        let j = hex.index(i, offsetBy: 2)
        guard let b = UInt8(hex[i..<j], radix: 16) else { return nil }
        bytes.append(b)
        i = j
    }
    guard bytes.count == 32 else { return nil }
    return SymmetricKey(data: Data(bytes))
}

private func wqBase64Normalize(_ raw: String) -> Data? {
    var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    // 去掉可能的换行和空白
    s = s.components(separatedBy: .whitespacesAndNewlines).joined()
    guard !s.isEmpty else { return nil }
    s = s.replacingOccurrences(of: "-", with: "+")
         .replacingOccurrences(of: "_", with: "/")
    let pad = (4 - s.count % 4) % 4
    if pad > 0 { s += String(repeating: "=", count: pad) }
    return Data(base64Encoded: s)
}

/// 判断一段文本像不像 base64（用于决定要不要解第二层）
private func wqLooksLikeBase64(_ s: String) -> Bool {
    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
    guard t.count >= 32 else { return false }
    let allowed = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_+/=")
    return t.unicodeScalars.allSatisfy { allowed.contains($0) }
}

// MARK: - 解密

/// base64 -> 明文。失败返回 nil。
private func wqGcmOpen(_ b64: String, key: SymmetricKey) -> Data? {
    guard let blob = wqBase64Normalize(b64), blob.count > 12 + 16 else { return nil }
    do {
        let sealed = try AES.GCM.SealedBox(combined: blob)
        return try AES.GCM.open(sealed, using: key)
    } catch {
        return nil
    }
}

/// 从响应里捞出可能是密文的那部分文字。
/// obsideo 是文件分享服务，GET /s/<id> 可能返回 HTML 页面而不是文件本体，
/// 所以这里做一遍容错：直接是 base64 就用；被 HTML 包着就从 <pre>/<code>/<textarea>
/// 里抠出来；再不行就扫整段里最长的一段 base64 字符。
private func wqExtractPayload(_ body: String) -> String {
    let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
    if wqLooksLikeBase64(trimmed) { return trimmed }

    // <pre>...</pre> / <code>...</code> / <textarea>...</textarea>
    for tag in ["pre", "code", "textarea"] {
        let pattern = "<" + tag + "[^>]*>([\\s\\S]*?)</" + tag + ">"
        if let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
           let m = re.firstMatch(in: body, range: NSRange(body.startIndex..., in: body)),
           m.numberOfRanges > 1,
           let r = Range(m.range(at: 1), in: body) {
            let inner = String(body[r]).trimmingCharacters(in: .whitespacesAndNewlines)
            if wqLooksLikeBase64(inner) { return inner }
        }
    }

    // 兜底：扫出最长的一段连续 base64 字符
    var best = ""
    var cur = ""
    let allowed = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
    for ch in trimmed.unicodeScalars {
        if allowed.contains(ch) {
            cur.unicodeScalars.append(ch)
        } else {
            if cur.count > best.count { best = cur }
            cur = ""
        }
    }
    if cur.count > best.count { best = cur }
    return best.count >= 32 ? best : trimmed
}

/// 用一组 key 逐个尝试解密。返回明文 JSON 或 nil。
/// obsideo 的 #k= 是它自己的分享标记（文件分享服务，不参与加密），
/// 真正的 key 是 encrypt_config.py 生成的那个，所以两个都要试。
private func wqTryDecrypt(_ payload: String, keys: [(String, SymmetricKey)]) -> String? {
    for (label, key) in keys {
        // 一层
        if let data = wqGcmOpen(payload, key: key),
           let text = String(data: data, encoding: .utf8) {
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("{") || t.hasPrefix("[") {
                wqRemoteLayerInfo = "1/" + label
                return t
            }
            // 二层：解出来还是 base64
            if wqLooksLikeBase64(t) {
                for (label2, key2) in keys {
                    if let d2 = wqGcmOpen(t, key: key2),
                       let t2 = String(data: d2, encoding: .utf8) {
                        let t2t = t2.trimmingCharacters(in: .whitespacesAndNewlines)
                        if t2t.hasPrefix("{") || t2t.hasPrefix("[") {
                            wqRemoteLayerInfo = "2/" + label + "+" + label2
                            return t2t
                        }
                    }
                }
            }
        }
    }
    return nil
}

// MARK: - URL 拆分

/// 拆 URL。fragment 里的 k= 是可选的：
///   GitHub raw 这种没有 fragment，外层 key 就是 nil，只用内层 key；
///   obsideo 那种带 #k=xxx 的，两个 key 都会试。
private func wqSplitURL(_ raw: String) -> (URL, SymmetricKey?)? {
    var basePart = raw
    var frag = ""
    if let hashIdx = raw.firstIndex(of: "#") {
        basePart = String(raw[raw.startIndex..<hashIdx])
        frag = String(raw[raw.index(after: hashIdx)...])
    }
    guard let url = URL(string: basePart) else { return nil }

    var keyHex: String?
    for kv in frag.split(separator: "&") {
        let pair = kv.split(separator: "=", maxSplits: 1)
        guard pair.count == 2, pair[0] == "k" else { continue }
        keyHex = String(pair[1])
    }
    return (url, keyHex.flatMap { wqHexToKey($0) })
}

// MARK: - 拉取

private func wqFetch(_ raw: String) -> String? {
    guard let (url, fragKey) = wqSplitURL(raw) else {
        wqRemoteLastError = "url parse failed"
        return nil
    }

    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.timeoutInterval = WQRemoteConfig.timeout
    request.cachePolicy = .reloadIgnoringLocalCacheData

    let sem = DispatchSemaphore(value: 0)
    var payload: Data?
    var failure: String?

    let task = URLSession.shared.dataTask(with: request) { data, response, error in
        defer { sem.signal() }
        if let error = error {
            failure = error.localizedDescription
            return
        }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            failure = "http \(http.statusCode)"
            return
        }
        guard let data = data, !data.isEmpty else {
            failure = "empty body"
            return
        }
        payload = data
    }
    task.resume()

    if sem.wait(timeout: .now() + WQRemoteConfig.timeout + 5) == .timedOut {
        task.cancel()
        wqRemoteLastError = "timeout"
        return nil
    }
    if let failure = failure {
        wqRemoteLastError = failure
        return nil
    }
    guard let data = payload, let text = String(data: data, encoding: .utf8) else {
        wqRemoteLastError = "body not utf8"
        return nil
    }

    let body = wqExtractPayload(text)
    NSLog("[wqremote] body %d bytes, payload %d chars", text.utf8.count, body.count)

    // GitHub raw 没有 fragment，只有内层 key；
    // obsideo 那种带 #k= 的，两个都试，内层优先。
    var keys: [(String, SymmetricKey)] = []
    if let inner = wqHexToKey(WQRemoteConfig.innerKeyHex) { keys.append(("inner", inner)) }
    if let fk = fragKey { keys.append(("frag", fk)) }

    if let json = wqTryDecrypt(body, keys: keys) { return json }

    wqRemoteLastError = "all keys failed"
    return nil
}

// MARK: - 对外接口

/// 远程配置的明文 JSON。第一次调用同步拉取+解密，之后走内存缓存。
/// 拉不到返回 NULL，调用方回退到内置 Secrets。
@_cdecl("wqN50")
public func wqN50() -> UnsafeMutablePointer<CChar>? {
    wqRemoteLock.lock()
    defer { wqRemoteLock.unlock() }

    if wqRemoteLoaded {
        guard let text = wqRemoteCached else { return nil }
        return strdup(text)
    }
    wqRemoteLoaded = true

    let urls = WQRemoteConfig.defaultURLs

    // 缓存：任意一个 URL 命中就用（缓存里记的是当时成功的那个）
    for raw in urls {
        if let cached = wqRemoteReadCache(for: raw) {
            wqRemoteCached = cached
            NSLog("[wqremote] cache hit (%d bytes)", cached.utf8.count)
            return strdup(cached)
        }
    }

    // 逐个候选试
    var errors: [String] = []
    for (i, raw) in urls.enumerated() {
        NSLog("[wqremote] try #%d %@", i + 1, raw)
        if let text = wqFetch(raw) {
            wqRemoteCached = text
            wqRemoteWriteCache(text, for: raw)
            NSLog("[wqremote] ok layers=%@ (%d bytes) from #%d",
                  wqRemoteLayerInfo, text.utf8.count, i + 1)
            return strdup(text)
        }
        errors.append("#\(i + 1) \(wqRemoteLastError ?? "unknown")")
    }

    wqRemoteLastError = errors.joined(separator: " | ")
    NSLog("[wqremote] all sources failed: %@", wqRemoteLastError ?? "")
    return nil
}

/// 强制重新拉取
@_cdecl("wqN51")
public func wqN51() {
    wqRemoteLock.lock()
    defer { wqRemoteLock.unlock() }
    wqRemoteCached = nil
    wqRemoteLoaded = false
    wqRemoteLastError = nil
    wqRemoteLayerInfo = "?"
    wqRemoteClearCache()
    NSLog("[wqremote] cache cleared")
}

/// 上次失败原因
@_cdecl("wqN52")
public func wqN52() -> UnsafeMutablePointer<CChar>? {
    wqRemoteLock.lock()
    defer { wqRemoteLock.unlock() }
    guard let e = wqRemoteLastError else { return nil }
    return strdup(e)
}

/// 解密层数（"1" / "2" / "?"）
@_cdecl("wqN53")
public func wqN53() -> UnsafeMutablePointer<CChar>? {
    wqRemoteLock.lock()
    defer { wqRemoteLock.unlock() }
    return strdup(wqRemoteLayerInfo)
}
