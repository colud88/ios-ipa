import Foundation

struct AuthUser: Codable, Equatable, Identifiable {
    var id: String
    var email: String
    var nickname: String?
    var createdAt: Double?

    var displayName: String {
        if let nickname, !nickname.isEmpty { return nickname }
        return email.split(separator: "@").first.map(String.init) ?? "用户"
    }
}

struct AuthSession: Codable, Equatable {
    var appUuid: String
    var email: String
    var loginAt: Double?
}

enum AuthError: LocalizedError {
    case offline
    case server(String)
    case network(String)
    case invalidInput(String)

    var errorDescription: String? {
        switch self {
        case .offline: return "未连接到服务器，请检查网络"
        case .server(let message): return message
        case .network(let message): return "网络错误：\(message)"
        case .invalidInput(let message): return message
        }
    }
}

/// 注册 / 登录
///
/// 走后端 `/api/k7m3q9x2/account/register` 和 `/account/login`，
/// 路径和 host 都从远程配置里读（AppConfig）。
///
/// 请求：{ appUuid, email, password }
/// 响应：{ code: 0, message: "ok", data: { ok, appUuid, email, ... } }
///      失败时 { code: 401, message: "密码不正确" }
struct AuthService {
    private var session: URLSession = NetSession.shared

    private struct Envelope: Decodable {
        let code: Int?
        let message: String?
        let data: Payload?
    }

    private struct Payload: Decodable {
        let ok: Bool?
        let appUuid: String?
        let email: String?
        let loginAt: String?
        let passwordLevel: String?
        let passwordHints: [String]?
    }

    func login(email: String, password: String) async throws -> AuthSession {
        try await post(url: AppConfig.loginURL,
                       email: email,
                       password: password,
                       action: "登录")
    }

    func register(email: String, password: String, nickname: String? = nil) async throws -> AuthSession {
        try await post(url: AppConfig.registerURL,
                       email: email,
                       password: password,
                       action: "注册")
    }

    private func post(url: URL?, email: String, password: String, action: String) async throws -> AuthSession {
        guard let url else { throw AuthError.offline }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("PriceAlerts/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        req.setValue(DeviceID.current, forHTTPHeaderField: "X-App-UUID")

        let body: [String: String] = [
            "appUuid": DeviceID.current,
            "email": email,
            "password": password,
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw AuthError.network(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AuthError.server("服务返回 HTTP \(http.statusCode)")
        }

        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else {
            throw AuthError.server("\(action)失败：返回数据无法解析")
        }
        if let code = envelope.code, code != 0 {
            throw AuthError.server(envelope.message ?? "\(action)失败")
        }
        guard let payload = envelope.data, payload.ok != false else {
            throw AuthError.server(envelope.message ?? "\(action)失败")
        }

        return AuthSession(
            appUuid: payload.appUuid ?? DeviceID.current,
            email: payload.email ?? email,
            loginAt: payload.loginAt.flatMap { ISO8601DateFormatter().date(from: $0)?.timeIntervalSince1970 }
        )
    }
}
