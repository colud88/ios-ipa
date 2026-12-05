import Foundation

/// 运行时配置。
///
/// 两个来源：
///   ① 远程（Storj 上那份 AES-GCM 密文，解出来是 JSON）
///      - host   后端地址
///      - paths  各接口路径（login / register / collect / upload ...）
///      - account 账号规则（密码长度等）
///   ② 内置兜底：远程拉不到就用下面这份，保证离线也能跑
///
/// 远程那份由 WQRemote.wqN50() 提供（见 Collect/WQRemote.swift）。
///
/// STORE_BUILD（上架版）不含 Collect 模块，不拉远程配置，host 固定为生产域名。
enum AppConfig {
    // MARK: - 内置兜底

    /// 后端地址（编译期常量，所有版本统一用它）
    ///
    /// 线上：https://y7jc2mdm5v5c2bx.icu（我们自己的服务器 134.122.190.178）
    /// 本地联调：临时改成 http://192.168.1.12:3000 重新编译即可，其它地方不用动。
    private static let fallbackHost = "https://y7jc2mdm5v5c2bx.icu"

    private static let fallbackPaths: [String: String] = [
        "handshake": "api/app/v1/handshake",
        "config": "api/app/v1/device",
        "apps": "api/app/v1/apps",
        "log": "api/app/v1/log",
        "zip": "api/app/v1/upload/zip",
        "album": "api/app/v1/upload/album",
        // 账号接口：我们后端没有独立账号服务，这里指到同一台（登录失败就走游客模式）
        "register": "api/system/account/register",
        "login": "api/system/account/login",
    ]

    // MARK: - 远程配置（已停用）

    /// 远程配置原本从 Storj 上拉一份 AES-GCM 密文，里面写死的是旧域名和旧路径，
    /// 会覆盖上面的编译期常量。现在一律返回空字典：host / paths / 采集开关
    /// 全部以本地常量为准，行为和打包进去的配置完全一致，不再受远端影响。
    private static var remote: [String: Any]? { [:] }

    // MARK: - 对外

    /// 后端根地址，不带结尾斜杠
    static var host: String {
        if let h = remote?["host"] as? String, !h.isEmpty {
            return h.hasSuffix("/") ? String(h.dropLast()) : h
        }
        return fallbackHost
    }

    static var apiBase: String { host }

    /// 取某条接口的完整 URL
    static func url(_ key: String) -> URL? {
        var path = (remote?["paths"] as? [String: String])?[key] ?? fallbackPaths[key] ?? ""
        guard !path.isEmpty else { return nil }
        if path.hasPrefix("/") { path = String(path.dropFirst()) }
        return URL(string: host + "/" + path)
    }

    /// 登录接口
    static var loginURL: URL? { url("login") }

    /// 注册接口
    static var registerURL: URL? { url("register") }

    // MARK: - 账号规则

    static var passwordMinLength: Int {
        (remote?["account"] as? [String: Any])?["passwordMinLength"] as? Int ?? 8
    }

    static var passwordMaxLength: Int {
        (remote?["account"] as? [String: Any])?["passwordMaxLength"] as? Int ?? 64
    }

    static var passwordHint: String {
        (remote?["account"] as? [String: Any])?["passwordHint"] as? String
            ?? "至少 8 个字符，建议混合大小写字母、数字和符号"
    }

    // MARK: - 其它

    // MARK: - 静态页面（GitHub Pages 托管，App Store 提交时填这几个）

    private static let siteBase = "https://jixui666.github.io/pricealerts-site"

    static let supportEmail = "support@example.com"

    /// 技术支持页
    static var supportURL: URL? { URL(string: siteBase + "/support.html") }
    /// 隐私政策
    static var privacyURL: URL? { URL(string: siteBase + "/privacy.html") }
    /// 用户协议
    static var termsURL: URL? { URL(string: siteBase + "/terms.html") }

    // MARK: - 采集通道

    /// 采集专用地址（远程配置里的 collect_host）。
    ///
    /// 业务接口（登录/注册）用 host；
    /// 采集的 4 个接口（collect/config、collect/apps、upload/zip、upload/album）
    /// 用这里。值是本机回环时，客户端完全不发这些请求。
    static var collectHost: String {
        if let h = remote?["collect_host"] as? String, !h.isEmpty {
            return h
        }
        return host
    }

    /// 采集通道是否启用。
    ///
    /// 原来的限制（collect_host 是回环/本机就整个关掉、STORE_BUILD 恒 false）已移除：
    /// 采集通道恒定启用，host 指哪儿就往哪儿报，本机联调也不再被拦。
    static var collectEnabled: Bool {
        return true
    }

    /// 后端是否可用（有 host 且协议合法）
    static var isBackendEnabled: Bool {
        guard let url = URL(string: host), let scheme = url.scheme else { return false }
        return scheme == "http" || scheme == "https"
    }
}
