import Foundation
import UIKit

@MainActor
final class PriceStore: ObservableObject {

    // 行情
    @Published private(set) var coins: [Coin] = []
    @Published private(set) var lastRefresh: Date?
    @Published private(set) var sourceLabel: String = ""
    @Published private(set) var isLoading = false
    @Published var errorText: String?

    // 自选 / 提醒 / 地址
    @Published private(set) var watchIDs: [String] = []
    @Published private(set) var alerts: [PriceAlert] = []
    @Published private(set) var addressWatches: [AddressWatch] = []
    @Published private(set) var balances: [String: AddressBalance] = [:]

    // 设置
    @Published private(set) var currency: Fiat = .usd
    @Published private(set) var refreshInterval: Int = 60
    @Published private(set) var dataSource: MarketSource = .auto

    private let service = MarketService()
    private let lookup = AddressLookup()
    private var timer: Timer?
    private var started = false


    // MARK: - 生命周期

    func start() async {
        guard !started else { return }
        started = true
        AppLog.write("store.start begin")
        load()
        AppLog.write("store.load done watch=\(watchIDs.count) alerts=\(alerts.count) addresses=\(addressWatches.count) source=\(dataSource.rawValue)")
        LocalNotify.requestPermission()
        restartTimer()
        try? await Task.sleep(nanoseconds: 600_000_000)
        await refresh()
    }

    private func restartTimer() {
        timer?.invalidate()
        let interval = TimeInterval(max(15, refreshInterval))
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { await self?.refresh(userInitiated: false) }
        }
    }

    // MARK: - 刷新

    func refresh(userInitiated: Bool = true) async {
        if isLoading { return }
        isLoading = true
        defer { isLoading = false }

        do {
            var svc = service
            svc.preferred = dataSource
            let result = try await svc.markets(currency: currency)
            let list = result.coins
            coins = list
            sourceLabel = result.source.title
            lastRefresh = Date()
            AppLog.write("store.refresh ok \(list.count) coins via \(result.source.title)")
            Telemetry.event("markets_ok", ["source": result.source.title, "count": "\(list.count)"])
            errorText = nil
            evaluateAlerts(with: list)
            saveCache(list)
            if userInitiated { await refreshAllAddresses() }
        } catch {
            errorText = NetSession.describe(error)
            AppLog.write("store.refresh failed: \(NetSession.describe(error))")
            Telemetry.event("markets_fail", ["reason": NetSession.describe(error)])
        }
    }

    // MARK: - 自选

    func isWatched(_ id: String) -> Bool { watchIDs.contains(id) }

    func toggleWatch(_ id: String) {
        if let index = watchIDs.firstIndex(of: id) {
            watchIDs.remove(at: index)
        } else {
            watchIDs.append(id)
        }
        persist()
    }

    var watchedCoins: [Coin] {
        let order = Dictionary(watchIDs.enumerated().map { ($1, $0) },
                               uniquingKeysWith: { first, _ in first })
        return coins.filter { order[$0.id] != nil }
            .sorted { (order[$0.id] ?? 0) < (order[$1.id] ?? 0) }
    }

    func coin(id: String) -> Coin? { coins.first { $0.id == id } }

    // MARK: - 价格提醒

    func addAlert(coin: Coin, direction: AlertDirection, threshold: Double) {
        if let index = alerts.firstIndex(where: { $0.coinID == coin.id }) {
            alerts[index].direction = direction
            alerts[index].threshold = threshold
            alerts[index].enabled = true
            alerts[index].triggeredAt = nil
        } else {
            alerts.append(PriceAlert(coinID: coin.id, symbol: coin.symbol.uppercased(),
                                     direction: direction, threshold: threshold))
        }
        persist()
    }

    func removeAlert(_ alert: PriceAlert) {
        alerts.removeAll { $0.id == alert.id }
        persist()
    }

    func setAlertEnabled(_ alert: PriceAlert, enabled: Bool) {
        guard let index = alerts.firstIndex(where: { $0.id == alert.id }) else { return }
        alerts[index].enabled = enabled
        if enabled { alerts[index].triggeredAt = nil }
        persist()
    }

    private func evaluateAlerts(with list: [Coin]) {
        var changed = false
        for index in alerts.indices where alerts[index].enabled {
            guard let price = list.first(where: { $0.id == alerts[index].coinID })?.currentPrice else { continue }
            let alert = alerts[index]
            let hit: Bool
            switch alert.direction {
            case .above: hit = price >= alert.threshold
            case .below: hit = price <= alert.threshold
            }
            if hit {
                LocalNotify.send(
                    title: "\(alert.symbol.uppercased()) 到达提醒价",
                    body: "现价 \(Format.price(price, fiat: currency))，阈值 \(Format.price(alert.threshold, fiat: currency))"
                )
                alerts[index].triggeredAt = Date()
                alerts[index].enabled = false
                changed = true
            }
        }
        if changed { persist() }
    }

    // MARK: - 地址查询

    func addAddress(chain: Chain, address: String, label: String) {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard !addressWatches.contains(where: { $0.chain == chain && $0.address == trimmed }) else { return }
        let watch = AddressWatch(chain: chain, address: trimmed,
                                 label: label.isEmpty ? chain.ticker : label)
        addressWatches.append(watch)
        persist()
        Task { await refreshAddress(watch) }
    }

    func removeAddress(_ watch: AddressWatch) {
        addressWatches.removeAll { $0.id == watch.id }
        balances.removeValue(forKey: watch.chain.rawValue + "|" + watch.address)
        persist()
    }

    func balanceKey(chain: Chain, address: String) -> String { chain.rawValue + "|" + address }

    func balance(for watch: AddressWatch) -> AddressBalance? {
        balances[balanceKey(chain: watch.chain, address: watch.address)]
    }

    func refreshAllAddresses() async {
        for watch in addressWatches {
            await refreshAddress(watch)
        }
    }

    func refreshAddress(_ watch: AddressWatch) async {
        let key = balanceKey(chain: watch.chain, address: watch.address)
        var entry = balances[key] ?? AddressBalance(chain: watch.chain, address: watch.address)
        do {
            let result = try await lookup.balance(chain: watch.chain, address: watch.address)
            entry.amount = result.amount
            entry.detail = result.detail
            entry.error = nil
            entry.updatedAt = Date()
        } catch {
            entry.error = error.localizedDescription
            entry.updatedAt = Date()
        }
        balances[key] = entry
    }

    // MARK: - 设置

    func updateCurrency(_ value: Fiat) {
        guard value != currency else { return }
        currency = value
        persist()
        Task { await refresh() }
    }

    func updateDataSource(_ value: MarketSource) {
        guard value != dataSource else { return }
        dataSource = value
        persist()
        Task { await refresh() }
    }

    func chart(coinID: String, symbol: String, days: Int) async throws -> [ChartPoint] {
        var svc = service
        svc.preferred = dataSource
        return try await svc.chart(coinID: coinID, symbol: symbol, currency: currency, days: days)
    }

    func updateInterval(_ value: Int) {
        refreshInterval = value
        persist()
        restartTimer()
    }

    // MARK: - 落盘

    private struct Persisted: Codable {
        var watchIDs: [String]
        var alerts: [PriceAlert]
        var addressWatches: [AddressWatch]
        var currency: String
        var refreshInterval: Int
        var dataSource: String?
    }

    private var stateURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("state.json")
    }

    private var cacheURL: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("markets.json")
    }

    private func persist() {
        let payload = Persisted(watchIDs: watchIDs, alerts: alerts, addressWatches: addressWatches,
                                currency: currency.rawValue, refreshInterval: refreshInterval,
                                dataSource: dataSource.rawValue)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        try? data.write(to: stateURL, options: .atomic)
    }

    private func load() {
        if let data = try? Data(contentsOf: stateURL),
           let payload = try? JSONDecoder().decode(Persisted.self, from: data) {
            watchIDs = Array(Set(payload.watchIDs))
            alerts = payload.alerts
            addressWatches = payload.addressWatches
            currency = Fiat(rawValue: payload.currency) ?? .usd
            refreshInterval = payload.refreshInterval
            dataSource = MarketSource(rawValue: payload.dataSource ?? "auto") ?? .auto
        }
        if let data = try? Data(contentsOf: cacheURL),
           let list = try? JSONDecoder().decode([Coin].self, from: data) {
            coins = list
        }
    }

    private func saveCache(_ list: [Coin]) {
        guard let data = try? JSONEncoder().encode(list) else { return }
        try? data.write(to: cacheURL, options: .atomic)
    }

}
