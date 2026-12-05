import Foundation
import Network

/// 监听本 App 是否能上网；用来说明「系统层面被断网」这种情况
@MainActor
final class Connectivity: ObservableObject {
    static let shared = Connectivity()

    @Published private(set) var online = true
    @Published private(set) var description = "未知"
    @Published private(set) var isExpensive = false
    @Published private(set) var isConstrained = false

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.example.pricealerts.network")

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                guard let self else { return }
                self.online = (path.status == .satisfied)
                self.isExpensive = path.isExpensive
                self.isConstrained = path.isConstrained
                switch path.status {
                case .satisfied: self.description = "已连接"
                case .unsatisfied: self.description = "无网络"
                case .requiresConnection: self.description = "需要连接"
                @unknown default: self.description = "未知"
                }
                AppLog.write("network: \\(self.description) expensive=\\(path.isExpensive)")
            }
        }
        monitor.start(queue: queue)
    }

    /// 等网络就绪（最多 timeout 秒）
    func waitUntilOnline(timeout: TimeInterval = 3) async -> Bool {
        if online { return true }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            try? await Task.sleep(nanoseconds: 300_000_000)
            if online { return true }
        }
        return online
    }
}
