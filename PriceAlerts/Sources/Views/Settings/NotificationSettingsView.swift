import SwiftUI
import UIKit
import UserNotifications

struct NotificationSettingsView: View {
    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var lastCheck = Date()

    var body: some View {
        List {
            Section("权限状态") {
                LabeledContent("通知", value: text(for: status))
                Button("请求权限") {
                    LocalNotify.requestPermission()
                    refresh()
                }
                Button("打开系统设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }

            Section("说明") {
                Text("到价提醒使用本地通知；App 在前台或后台刷新到价格时会立即提醒。")
                    .font(.footnote)
                Text("由于 iOS 的后台刷新不保证频率，重要提醒建议同时保留币种详情页查看。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("通知")
        .task { refresh() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    private func refresh() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                status = settings.authorizationStatus
                lastCheck = Date()
            }
        }
    }

    private func text(for status: UNAuthorizationStatus) -> String {
        switch status {
        case .authorized: return "已允许"
        case .denied: return "已拒绝"
        case .provisional: return "临时允许"
        case .ephemeral: return "临时"
        case .notDetermined: return "未决定"
        @unknown default: return "未知"
        }
    }
}
