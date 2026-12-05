import SwiftUI
import UIKit

struct MarketsView: View {
    @EnvironmentObject private var store: PriceStore
    @State private var search = ""

    private var filtered: [Coin] {
        let keyword = search.trimmingCharacters(in: .whitespaces)
        guard !keyword.isEmpty else { return store.coins }
        return store.coins.filter {
            $0.name.localizedCaseInsensitiveContains(keyword) ||
            $0.symbol.localizedCaseInsensitiveContains(keyword)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if let error = store.errorText {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(error, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                                .font(.footnote)
                            if error.lowercased().contains("offline") || error.contains("离线") {
                                Text("所有接口都没有发起成功，通常是系统没给本 App 联网权限：设置 → 蜂窝网络 / 无线局域网 → 行情提醒 → 打开；或代理的「分应用」规则把它排除了。")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    Button {
                                        UIApplication.shared.open(url)
                                    } label: {
                                        Label("打开设置", systemImage: "gearshape")
                                            .font(.footnote)
                                    }
                                }
                            }
                            Button {
                                Task { await store.refresh() }
                            } label: {
                                Label("重试", systemImage: "arrow.clockwise")
                                    .font(.footnote)
                            }
                        }
                    }
                }

                Section {
                    ForEach(filtered) { coin in
                        NavigationLink(value: coin) {
                            CoinRow(coin: coin)
                        }
                    }
                } header: {
                    HStack {
                        Text("前 \(store.coins.count) 名")
                        if !store.sourceLabel.isEmpty {
                            Text("· \(store.sourceLabel)")
                        }
                        Spacer()
                        if let date = store.lastRefresh {
                            Text(date, style: .time).font(.caption2)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .searchable(text: $search, prompt: "搜索币种")
            .navigationTitle("行情")
            .navigationDestination(for: Coin.self) { coin in
                CoinDetailView(coin: coin)
            }
            .refreshable { await store.refresh() }
            .overlay {
                if store.coins.isEmpty && store.isLoading {
                    ProgressView("加载行情…")
                }
            }
        }
    }
}
