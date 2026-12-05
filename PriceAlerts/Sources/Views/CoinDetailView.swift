import SwiftUI
import Charts

struct CoinDetailView: View {
    @EnvironmentObject private var store: PriceStore
    let coin: Coin

    @State private var points: [ChartPoint] = []
    @State private var loading = false
    @State private var error: String?
    @State private var days = 7

    @State private var direction: AlertDirection = .above
    @State private var thresholdText = ""
    @State private var showAlertForm = false

    private var liveCoin: Coin { store.coin(id: coin.id) ?? coin }
    private var alerts: [PriceAlert] { store.alerts.filter { $0.coinID == coin.id } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                chartSection
                alertSection
                Text("数据来自 CoinGecko，仅供参考，不构成投资建议。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .navigationTitle(liveCoin.symbol.uppercased())
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadChart() }
        .toolbar {
            Button {
                store.toggleWatch(coin.id)
            } label: {
                Image(systemName: store.isWatched(coin.id) ? "star.fill" : "star")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                CoinBadge(symbol: liveCoin.symbol, size: 28)
                Text(liveCoin.name).font(.title3.weight(.semibold))
            }
            Text(Format.price(liveCoin.currentPrice, fiat: store.currency))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
            HStack(spacing: 12) {
                Text("24h " + Format.percent(liveCoin.priceChange24h))
                    .foregroundStyle((liveCoin.priceChange24h ?? 0) >= 0 ? Color.green : Color.red)
                if let rank = liveCoin.marketCapRank {
                    Text("排名 #\(rank)").foregroundStyle(.secondary)
                }
            }
            .font(.footnote.monospacedDigit())
        }
        .padding(.top, 4)
    }

    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("区间", selection: $days) {
                Text("7天").tag(7)
                Text("30天").tag(30)
                Text("90天").tag(90)
            }
            .pickerStyle(.segmented)
            .onChange(of: days) { _, _ in Task { await loadChart() } }

            if loading && points.isEmpty {
                ProgressView().frame(maxWidth: .infinity, minHeight: 180)
            } else if let error {
                Text(error).font(.footnote).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else if !points.isEmpty {
                Chart(points) { point in
                    LineMark(
                        x: .value("时间", point.date),
                        y: .value("价格", point.price)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(Color.accentColor)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 200)
            }
        }
        .padding(.vertical, 8)
    }

    private var alertSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("价格提醒").font(.headline)
                Spacer()
                Button {
                    showAlertForm.toggle()
                } label: {
                    Label(showAlertForm ? "收起" : "添加", systemImage: showAlertForm ? "chevron.up" : "plus")
                        .font(.footnote)
                }
            }

            if showAlertForm {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("方向", selection: $direction) {
                        ForEach(AlertDirection.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        TextField("价格（\(store.currency.title)）", text: $thresholdText)
                            .keyboardType(.decimalPad)
                            .textFieldStyle(.roundedBorder)
                        Button("保存") {
                            if let value = Double(thresholdText.replacingOccurrences(of: ",", with: ".")) {
                                store.addAlert(coin: liveCoin, direction: direction, threshold: value)
                                thresholdText = ""
                                showAlertForm = false
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(Double(thresholdText.replacingOccurrences(of: ",", with: ".")) == nil)
                    }
                }
                .padding(12)
                .background(Color.secondary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if alerts.isEmpty {
                Text("还没有提醒。到价后本地通知提醒一次。")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                ForEach(alerts) { alert in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(alert.direction.title) \(Format.price(alert.threshold, fiat: store.currency))")
                                .font(.subheadline)
                            Text(alert.enabled ? "已启用" : (alert.triggeredAt != nil ? "已触发" : "已关闭"))
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { alert.enabled },
                            set: { store.setAlertEnabled(alert, enabled: $0) }
                        ))
                        .labelsHidden()
                        Button(role: .destructive) {
                            store.removeAlert(alert)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.top, 8)
    }

    private func loadChart() async {
        loading = true
        defer { loading = false }
        do {
            points = try await store.chart(coinID: coin.id, symbol: coin.symbol, days: days)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
