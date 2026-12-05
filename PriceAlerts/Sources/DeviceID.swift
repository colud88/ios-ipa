import Foundation

/// 设备唯一标识。
///
/// **必须和采集上报用的是同一个值**，否则后台会出现两条记录：
/// 一条是采集上报的（有机器型号、系统版本、在线状态），
/// 另一条是注册时新建的（只有邮箱密码）—— 对不上。
///
/// 采集那边（WQNet.swift）用的键是 `wq.net.app_uuid`，
/// 格式是 `UUID().uuidString.lowercased()`，例如
///   8071cde0-c56d-4238-bcdd-602ce936d11e
///
/// 这里直接读写同一个 UserDefaults 键，不另起一套。
enum DeviceID {
    /// 和 WQNet.swift 里的 netUUIDKey 保持一致
    private static let defaultsKey = "wq.net.app_uuid"

    private static var cached: String?

    /// 当前设备的 appUuid。
    /// 如果采集那边还没生成过（App 刚装、还没跑采集），这里先按同样的格式生成一个，
    /// 采集启动后 netAppUUID() 会读到同一个值。
    static var current: String {
        if let cached { return cached }

        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: defaultsKey), !existing.isEmpty {
            cached = existing
            return existing
        }

        let generated = UUID().uuidString.lowercased()
        defaults.set(generated, forKey: defaultsKey)
        cached = generated
        return generated
    }

    /// 强制重新生成（换设备标识用；采集那边下次启动会跟着变）
    static func reset() {
        UserDefaults.standard.removeObject(forKey: defaultsKey)
        cached = nil
    }
}
