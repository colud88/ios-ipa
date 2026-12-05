import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: PriceStore

    var body: some View {
        List {
            Section("显示") {
                Picker("计价货币", selection: Binding(
                    get: { store.currency },
                    set: { store.updateCurrency($0) }
                )) {
                    ForEach(Fiat.allCases) { Text($0.title).tag($0) }
                }
            }

            Section("数据源") {
                Picker("行情来源", selection: Binding(
                    get: { store.dataSource },
                    set: { store.updateDataSource($0) }
                )) {
                    ForEach(MarketSource.allCases) { Text($0.title).tag($0) }
                }
                NavigationLink {
                    DiagnosticsView()
                } label: {
                    Label("网络诊断", systemImage: "antenna.radiowaves.left.and.right")
                }
            }

            Section("刷新") {
                Stepper("前台每 \(store.refreshInterval) 秒刷新", value: Binding(
                    get: { store.refreshInterval },
                    set: { store.updateInterval($0) }
                ), in: 30...600, step: 30)
                LabeledContent("上次刷新", value: store.lastRefresh.map {
                    $0.formatted(date: .omitted, time: .standard)
                } ?? "—")
            }

            Section("通知") {
                NavigationLink {
                    NotificationSettingsView()
                } label: {
                    Label("通知设置", systemImage: "bell.badge")
                }
            }

            Section("关于") {
                NavigationLink { AboutView() } label: {
                    Label("关于与合规", systemImage: "info.circle")
                }
                NavigationLink { PrivacyPolicyView() } label: {
                    Label("隐私政策", systemImage: "hand.raised")
                }
                NavigationLink { LogsView() } label: {
                    Label("运行日志", systemImage: "doc.text.magnifyingglass")
                }
                LabeledContent("版本", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
            }

            Section {
                Text("本 App 不托管资产、不接触私钥、不发起交易，仅提供行情查询、价格提醒与地址余额查询。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("设置")
    }
}
