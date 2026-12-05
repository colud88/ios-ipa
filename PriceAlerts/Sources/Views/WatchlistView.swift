import SwiftUI

struct WatchlistView: View {
    @EnvironmentObject private var store: PriceStore

    var body: some View {
        NavigationStack {
            List {
                Section("自选币种") {
                    if store.watchedCoins.isEmpty {
                        Text("在「行情」里点星标添加自选")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        ForEach(store.watchedCoins) { coin in
                            NavigationLink(value: coin) {
                                CoinRow(coin: coin)
                            }
                        }
                        .onDelete { indexSet in
                            for index in indexSet {
                                store.toggleWatch(store.watchedCoins[index].id)
                            }
                        }
                    }
                }

                Section("价格提醒") {
                    let alerts = store.alerts
                    if alerts.isEmpty {
                        Text("还没有提醒")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        ForEach(alerts) { alert in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(alert.symbol).font(.subheadline.weight(.medium))
                                    Text("\(alert.direction.title) \(Format.price(alert.threshold, fiat: store.currency))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { alert.enabled },
                                    set: { store.setAlertEnabled(alert, enabled: $0) }
                                ))
                                .labelsHidden()
                            }
                        }
                        .onDelete { indexSet in
                            for index in indexSet { store.removeAlert(alerts[index]) }
                        }
                    }
                }
            }
            .navigationTitle("自选")
            .navigationDestination(for: Coin.self) { coin in
                CoinDetailView(coin: coin)
            }
            .refreshable { await store.refresh() }
        }
    }
}
