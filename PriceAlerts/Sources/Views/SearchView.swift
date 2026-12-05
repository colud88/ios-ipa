import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var store: PriceStore
    @State private var keyword = ""

    private var query: String {
        keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var coinHits: [Coin] {
        guard !query.isEmpty else { return [] }
        return store.coins.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.symbol.localizedCaseInsensitiveContains(query) ||
            $0.id.localizedCaseInsensitiveContains(query)
        }
    }

    private var addressHits: [AddressWatch] {
        guard !query.isEmpty else { return [] }
        return store.addressWatches.filter {
            $0.address.localizedCaseInsensitiveContains(query) ||
            $0.label.localizedCaseInsensitiveContains(query)
        }
    }

    private var alertHits: [PriceAlert] {
        guard !query.isEmpty else { return [] }
        return store.alerts.filter { $0.symbol.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    Section("快捷入口") {
                        NavigationLink { TrendingView() } label: { Label("热门趋势", systemImage: "flame") }
                        NavigationLink { MarketOverviewView() } label: { Label("市场概览", systemImage: "globe") }
                        NavigationLink { AlertsView() } label: { Label("全部提醒", systemImage: "bell") }
                    }
                    Section {
                        Text("输入币种名称、代号，或已保存的地址 / 备注")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    if !coinHits.isEmpty {
                        Section("币种 · \(coinHits.count)") {
                            ForEach(coinHits.prefix(30)) { coin in
                                NavigationLink(value: coin) { CoinRow(coin: coin) }
                            }
                        }
                    }
                    if !addressHits.isEmpty {
                        Section("地址 · \(addressHits.count)") {
                            ForEach(addressHits) { watch in
                                NavigationLink {
                                    AddressDetailView(watch: watch)
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(watch.label).font(.subheadline.weight(.medium))
                                        Text(watch.address).font(.caption.monospaced())
                                            .foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            }
                        }
                    }
                    if !alertHits.isEmpty {
                        Section("提醒 · \(alertHits.count)") {
                            ForEach(alertHits) { alert in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(alert.symbol).font(.subheadline.weight(.medium))
                                    Text("\(alert.direction.title) \(Format.price(alert.threshold, fiat: store.currency))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    if coinHits.isEmpty && addressHits.isEmpty && alertHits.isEmpty {
                        Section {
                            Text("没有找到「\(query)」").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("搜索")
            .navigationDestination(for: Coin.self) { CoinDetailView(coin: $0) }
            .searchable(text: $keyword, placement: .navigationBarDrawer(displayMode: .always), prompt: "币种 / 地址 / 备注")
        }
    }
}
