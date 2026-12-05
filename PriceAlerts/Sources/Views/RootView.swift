import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: PriceStore

    var body: some View {
        TabView {
            MarketsView()
                .tabItem { Label("行情", systemImage: "chart.line.uptrend.xyaxis") }

            SearchView()
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }

            WatchlistView()
                .tabItem { Label("自选", systemImage: "star") }

            ProfileView()
                .tabItem { Label("我的", systemImage: "person.crop.circle") }
        }
        .tint(.accentColor)
    }
}

struct CoinRow: View {
    @EnvironmentObject private var store: PriceStore
    let coin: Coin

    private var change: Double? { coin.priceChange24h }

    var body: some View {
        HStack(spacing: 12) {
            CoinBadge(symbol: coin.symbol, size: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text(coin.name).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(coin.symbol.uppercased()).font(.caption).foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(Format.price(coin.currentPrice, fiat: store.currency))
                    .font(.subheadline.monospacedDigit())
                Text(Format.percent(change))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle((change ?? 0) >= 0 ? Color.green : Color.red)
            }

            Button {
                store.toggleWatch(coin.id)
            } label: {
                Image(systemName: store.isWatched(coin.id) ? "star.fill" : "star")
                    .foregroundStyle(store.isWatched(coin.id) ? Color.yellow : Color.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 2)
    }
}
