import SwiftUI

struct MarketOverviewView: View {
    @EnvironmentObject private var store: PriceStore
    @State private var stats: GlobalStats?
    @State private var error: String?

    private var gainers: [Coin] {
        store.coins.filter { ($0.priceChange24h ?? 0) > 0 }
            .sorted { ($0.priceChange24h ?? 0) > ($1.priceChange24h ?? 0) }
            .prefix(10).map { $0 }
    }

    private var losers: [Coin] {
        store.coins.filter { ($0.priceChange24h ?? 0) < 0 }
            .sorted { ($0.priceChange24h ?? 0) < ($1.priceChange24h ?? 0) }
            .prefix(10).map { $0 }
    }

    var body: some View {
        List {
            if let error {
                Section { Text(error).font(.footnote).foregroundStyle(.orange) }
            }

            if let stats {
                Section("全市场") {
                    if stats.totalMarketCap > 0 {
                        statCard("总市值", Format.price(stats.totalMarketCap, fiat: store.currency))
                    }
                    statCard("24h 成交额", Format.price(stats.totalVolume, fiat: store.currency))
                    statCard("平均 24h 变化", Format.percent(stats.change24h))
                    statCard("BTC 成交额占比", String(format: "%.1f%%", stats.btcDominance))
                    statCard("ETH 成交额占比", String(format: "%.1f%%", stats.ethDominance))
                }
            }

            Section("24h 涨幅榜") {
                ForEach(gainers) { coin in
                    NavigationLink(value: coin) { CoinRow(coin: coin) }
                }
            }

            Section("24h 跌幅榜") {
                ForEach(losers) { coin in
                    NavigationLink(value: coin) { CoinRow(coin: coin) }
                }
            }
        }
        .navigationTitle("市场概览")
        .navigationDestination(for: Coin.self) { CoinDetailView(coin: $0) }
        .task { await load() }
        .refreshable { await load() }
    }

    private func statCard(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit()
        }
        .font(.subheadline)
    }

    private func load() async {
        do {
            stats = try await MarketService().global()
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
