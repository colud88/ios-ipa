import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var store: PriceStore
    @EnvironmentObject private var auth: AuthStore
    @State private var showLogoutConfirm = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Circle()
                            .fill(Color.accentColor.opacity(0.15))
                            .frame(width: 56, height: 56)
                            .overlay(
                                Text(initial)
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            Text(title).font(.headline)
                            Text(subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 6)
                }

                Section("我的数据") {
                    statRow("自选币种", "\(store.watchedCoins.count)", "star")
                    NavigationLink {
                        AlertsView()
                    } label: {
                        statRow("价格提醒", "\(store.alerts.count)", "bell")
                    }
                    NavigationLink {
                        AddressesView()
                    } label: {
                        statRow("监控地址", "\(store.addressWatches.count)", "wallet.pass")
                    }
                }

                Section("更多") {
                    NavigationLink { MarketOverviewView() } label: { Label("市场概览", systemImage: "globe") }
                    NavigationLink { TrendingView() } label: { Label("热门趋势", systemImage: "flame") }
                    NavigationLink { SettingsView() } label: { Label("设置", systemImage: "gearshape") }
                    NavigationLink { AboutView() } label: { Label("关于与合规", systemImage: "info.circle") }
                }

                if auth.isSignedIn || auth.isGuest {
                    Section {
                        Button(role: .destructive) {
                            showLogoutConfirm = true
                        } label: {
                            Label(auth.isSignedIn ? "退出登录" : "退出游客模式", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }
                }
            }
            .navigationTitle("我的")
            .confirmationDialog("确定退出？", isPresented: $showLogoutConfirm) {
                Button("退出", role: .destructive) { auth.logout() }
                Button("取消", role: .cancel) {}
            }
        }
    }

    private var initial: String {
        String(title.prefix(1)).uppercased()
    }

    private var title: String {
        if let s = auth.session { return s.email.split(separator: "@").first.map(String.init) ?? s.email }
        return "游客"
    }

    private var subtitle: String {
        if let s = auth.session { return s.email }
        return "未登录 · 数据仅保存在本机"
    }

    private func statRow(_ name: String, _ value: String, _ icon: String) -> some View {
        HStack {
            Label(name, systemImage: icon)
            Spacer()
            Text(value).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}
