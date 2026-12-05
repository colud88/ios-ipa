import SwiftUI

struct TrendingView: View {
    @EnvironmentObject private var store: PriceStore
    @State private var items: [TrendingCoin] = []
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        List {
            if let error {
                Section {
                    Text(error).font(.footnote).foregroundStyle(.orange)
                }
            }

            Section {
                ForEach(items) { item in
                    if let coin = store.coins.first(where: { $0.id == item.id }) {
                        NavigationLink(value: coin) {
                            row(item)
                        }
                    } else {
                        row(item)
                    }
                }
            } header: {
                Text("过去 24 小时搜索最多")
            } footer: {
                Text("数据来自 CoinGecko；点进入可看详情与图表。")
                    .font(.caption2)
            }
        }
        .overlay {
            if loading && items.isEmpty { ProgressView() }
        }
        .navigationTitle("热门趋势")
        .navigationDestination(for: Coin.self) { CoinDetailView(coin: $0) }
        .task { await load() }
        .refreshable { await load() }
    }

    private func row(_ item: TrendingCoin) -> some View {
        HStack(spacing: 12) {
            CoinBadge(symbol: item.symbol, size: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(item.symbol.uppercased()).font(.caption).foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                if let price = item.price {
                    Text(String(format: "$%.6g", price)).font(.caption.monospacedDigit())
                }
                if let rank = item.rank {
                    Text("#\(rank)").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            items = try await MarketService().trending()
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
