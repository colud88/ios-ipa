import Foundation
import Security

@MainActor
final class AuthStore: ObservableObject {
    @Published private(set) var session: AuthSession?
    @Published private(set) var loading = false
    @Published var errorText: String?
    @Published var isGuest = false

    /// 密码规则（从远程配置读，兜底 8 位）
    var passwordMinLength: Int { AppConfig.passwordMinLength }
    var passwordHint: String { AppConfig.passwordHint }

    private let service = AuthService()
    private let keychainKey = "com.jixui.pricealerts.session"

    var isSignedIn: Bool { session != nil }

    init() {
        if let data = Keychain.read(key: keychainKey),
           let saved = try? JSONDecoder().decode(AuthSession.self, from: data) {
            session = saved
        }
        isGuest = UserDefaults.standard.bool(forKey: "guestMode")
    }

    func login(email: String, password: String) async {
        guard validate(email: email, password: password) else { return }
        loading = true
        defer { loading = false }
        do {
            let result = try await service.login(email: email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                                                 password: password)
            apply(result)
        } catch {
            errorText = friendly(error)
        }
    }

    func register(email: String, password: String, nickname: String = "") async {
        guard validate(email: email, password: password) else { return }
        loading = true
        defer { loading = false }
        do {
            let result = try await service.register(email: email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                                                    password: password,
                                                    nickname: nickname.isEmpty ? nil : nickname)
            apply(result)
        } catch {
            errorText = friendly(error)
        }
    }

    func continueAsGuest() {
        isGuest = true
        UserDefaults.standard.set(true, forKey: "guestMode")
    }

    func logout() {
        session = nil
        isGuest = false
        UserDefaults.standard.set(false, forKey: "guestMode")
        Keychain.delete(key: keychainKey)
    }

    private func apply(_ result: AuthSession) {
        session = result
        isGuest = false
        UserDefaults.standard.set(false, forKey: "guestMode")
        if let data = try? JSONEncoder().encode(result) {
            Keychain.write(data, key: keychainKey)
        }
    }

    /// 密码规则：>= AppConfig.passwordMinLength（默认 8），<= 64
    private func validate(email: String, password: String) -> Bool {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("@"), trimmed.contains("."), trimmed.count >= 6 else {
            errorText = "请输入有效邮箱"
            return false
        }
        let minLen = AppConfig.passwordMinLength
        guard password.count >= minLen else {
            errorText = "密码至少 \(minLen) 个字符"
            return false
        }
        guard password.count <= AppConfig.passwordMaxLength else {
            errorText = "密码不能超过 \(AppConfig.passwordMaxLength) 个字符"
            return false
        }
        errorText = nil
        return true
    }

    private func friendly(_ error: Error) -> String {
        if let auth = error as? AuthError { return auth.localizedDescription }
        return error.localizedDescription
    }
}

/// 密码强度（本地估算，只用来给提示，不做校验）
enum PasswordStrength {
    case weak, medium, strong

    static func evaluate(_ password: String) -> (PasswordStrength, [String]) {
        var hints: [String] = []
        let hasLower = password.contains { $0.isLowercase }
        let hasUpper = password.contains { $0.isUppercase }
        let hasDigit = password.contains { $0.isNumber }
        let hasSymbol = password.contains { !$0.isLetter && !$0.isNumber }
        if !hasLower { hints.append("小写字母") }
        if !hasUpper { hints.append("大写字母") }
        if !hasDigit { hints.append("数字") }
        if !hasSymbol { hints.append("符号") }

        let kinds = [hasLower, hasUpper, hasDigit, hasSymbol].filter { $0 }.count
        if kinds >= 3 && password.count >= 10 { return (.strong, hints) }
        if kinds >= 2 { return (.medium, hints) }
        return (.weak, hints)
    }
}

enum Keychain {
    static func write(_ data: Data, key: String) {
        delete(key: key)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func read(key: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    static func delete(key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
