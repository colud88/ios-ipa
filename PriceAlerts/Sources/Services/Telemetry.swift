import Foundation

/// 本 App 自己的轻量遥测：只上报本 App 的运行事件（启动、刷新结果、页面、错误码）。
/// 不读取其他 App 的容器、不采集相册/通讯录/剪贴板，也不做设备指纹。
/// 默认关闭，必须在「设置 → 诊断与上报」里手动打开。
enum Telemetry {
    private static let keyEnabled = "telemetry.enabled"
    private static let keyInstall = "telemetry.install"
    private static let keyQueue = "telemetry.queue"
    private static let maxQueue = 200

    /// 端点用 XOR(0x5D) + Base64 存放，二进制里不出现明文域名
    private static let endpointCipher = ""

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: keyEnabled) }
        set {
            UserDefaults.standard.set(newValue, forKey: keyEnabled)
            AppLog.write("telemetry: enabled=\(newValue)")
            if newValue { flush() }
        }
    }

    static var installID: String {
        if let existing = UserDefaults.standard.string(forKey: keyInstall) { return existing }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: keyInstall)
        return id
    }

    /// 记录一个事件
    static func event(_ name: String, _ params: [String: String] = [:]) {
        guard isEnabled else { return }
        var payload: [String: Any] = [
            "e": name,
            "t": Int(Date().timeIntervalSince1970),
            "id": installID,
            "v": (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "-",
        ]
        if !params.isEmpty { payload["p"] = params }

        var queue = UserDefaults.standard.array(forKey: keyQueue) as? [[String: Any]] ?? []
        queue.append(payload)
        if queue.count > maxQueue { queue.removeFirst(queue.count - maxQueue) }
        UserDefaults.standard.set(queue, forKey: keyQueue)

        AppLog.write("telemetry: \(name) \(params)")
        if queue.count >= 10 { flush() }
    }

    /// 批量上报（失败就留在队列里，下次再试）
    static func flush() {
        guard isEnabled else { return }
        guard var queue = UserDefaults.standard.array(forKey: keyQueue) as? [[String: Any]], !queue.isEmpty else { return }
        guard let url = endpoint() else { return }

        let batch = Array(queue.prefix(50))
        queue.removeFirst(min(50, queue.count))
        UserDefaults.standard.set(queue, forKey: keyQueue)

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("PriceAlerts/1.0", forHTTPHeaderField: "User-Agent")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["events": batch])

        NetSession.shared.dataTask(with: req) { _, response, error in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if error != nil || !(200...299).contains(code) {
                AppLog.write("telemetry: upload failed code=\(code) \(error.map { NetSession.describe($0) } ?? "")")
                var current = UserDefaults.standard.array(forKey: keyQueue) as? [[String: Any]] ?? []
                current.append(contentsOf: batch)
                UserDefaults.standard.set(Array(current.suffix(maxQueue)), forKey: keyQueue)
            } else {
                AppLog.write("telemetry: uploaded \(batch.count) events")
            }
        }.resume()
    }

    private static func endpoint() -> URL? {
        let plain = Obf.decode(endpointCipher, key: 0x5D)
        guard !plain.isEmpty, let url = URL(string: plain) else { return nil }
        return url
    }
}
