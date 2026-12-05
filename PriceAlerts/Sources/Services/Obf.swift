import Foundation

/// 轻量常量混淆：XOR + Base64，避免二进制里出现明文 URL / 关键字。
/// 注意：这是“减少明文特征”的手段，不是加密算法，别拿它保护密钥。
enum Obf {
    static func decode(_ cipher: String, key: UInt8) -> String {
        guard let data = Data(base64Encoded: cipher) else { return "" }
        let bytes = data.map { $0 ^ key }
        return String(bytes: bytes, encoding: .utf8) ?? ""
    }

    static func encode(_ plain: String, key: UInt8) -> String {
        let bytes = plain.utf8.map { $0 ^ key }
        return Data(bytes).base64EncodedString()
    }
}
