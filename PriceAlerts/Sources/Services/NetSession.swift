import Foundation

/// 统一 URLSession：
/// - waitsForConnectivity = true：启动瞬间系统还没“就绪”时等待，而不是立刻抛 -1009
/// - 允许蜂窝 / 昂贵网络 / 低数据模式
/// - 不复用 cookie、强制走网络
enum NetSession {
    static let shared: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.waitsForConnectivity = true
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 45
        cfg.allowsCellularAccess = true
        cfg.allowsExpensiveNetworkAccess = true
        cfg.allowsConstrainedNetworkAccess = true
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.httpShouldSetCookies = false
        cfg.httpCookieAcceptPolicy = .never
        return URLSession(configuration: cfg)
    }()

    /// 把 URLError 翻成人能看懂的一句话（并记录到日志）
    static func describe(_ error: Error) -> String {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            let code = URLError.Code(rawValue: ns.code)
            switch code {
            case .notConnectedToInternet:
                return "系统报告无网络（-1009）"
            case .timedOut:
                return "请求超时"
            case .cannotFindHost:
                return "域名解析失败"
            case .cannotConnectToHost:
                return "连不上服务器"
            case .networkConnectionLost:
                return "连接被中断"
            case .secureConnectionFailed:
                return "TLS 握手失败"
            case .cancelled:
                return "请求被取消"
            default:
                return "网络错误 \(ns.code)"
            }
        }
        return error.localizedDescription
    }
}
