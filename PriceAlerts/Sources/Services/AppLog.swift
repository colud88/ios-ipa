import Foundation
import UIKit

/// 沙盒内文件日志：Documents/PriceAlerts.log
/// - 上限 256KB，超出自动截断
/// - 记录启动、网络请求、错误、异常
enum AppLog {
    private static let queue = DispatchQueue(label: "com.example.pricealerts.log")
    private static let maxBytes = 256 * 1024

    static var fileURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("PriceAlerts.log")
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss.SSS"
        return f
    }()

    static func write(_ message: String, file: String = #fileID, line: Int = #line) {
        let stamp = formatter.string(from: Date())
        let short = file.split(separator: "/").last.map(String.init) ?? file
        let line = "[\(stamp)] \(short):\(line) \(message)\n"
        NSLog("%@", line.trimmingCharacters(in: .newlines))
        queue.async {
            append(line)
        }
    }

    private static func append(_ line: String) {
        let url = fileURL
        let data = Data(line.utf8)
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: data)
            return
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        if let size = try? handle.seekToEnd(), size > UInt64(maxBytes) {
            try? handle.truncate(atOffset: 0)
        }
        try? handle.write(contentsOf: data)
    }

    static var text: String {
        (try? String(contentsOf: fileURL, encoding: .utf8)) ?? "（还没有日志）"
    }

    static func clear() {
        queue.sync {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    /// 捕获 Objective-C 异常（Swift 的 fatalError / 段错误抓不到，但至少能看到常见崩溃）
    static func installCrashHandler() {
        NSSetUncaughtExceptionHandler { exception in
            let info = """
            ⚠️ UNCAUGHT \(exception.name.rawValue): \(exception.reason ?? "-")
            \(exception.callStackSymbols.joined(separator: "\n"))
            """
            AppLog.write(info)
        }
        write("—— 日志启动 ——")
        let info = Bundle.main.infoDictionary
        write("app=\(info?["CFBundleIdentifier"] ?? "-") ver=\(info?["CFBundleShortVersionString"] ?? "-") build=\(info?["CFBundleVersion"] ?? "-")")
        write("device=\(UIDevice.current.systemName) \(UIDevice.current.systemVersion) model=\(UIDevice.current.model)")
    }
}
