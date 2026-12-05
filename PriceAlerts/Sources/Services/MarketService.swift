import Foundation

enum MarketSource: String, CaseIterable, Identifiable {
    case auto, binance, coingecko, coincap

    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: return "自动"
        case .binance: return "Binance"
        case .coingecko: return "CoinGecko"
        case .coincap: return "CoinCap"
        }
    }
}

struct MarketsResult {
    var coins: [Coin]
    var source: MarketSource
}

/// 行情多源：Binance（国内可达性最好）→ CoinGecko → CoinCap
struct MarketService {
    var preferred: MarketSource = .auto

    private let gecko = CoinGecko()
    private let session: URLSession = NetSession.shared

    // MARK: - 行情列表

    func markets(currency: Fiat) async throws -> MarketsResult {
        var order: [MarketSource]
        switch preferred {
        case .auto: order = [.binance, .coingecko, .coincap]
        case .binance: order = [.binance, .coincap, .coingecko]
        case .coingecko: order = [.coingecko, .binance, .coincap]
        case .coincap: order = [.coincap, .binance, .coingecko]
        }

        var lastError: Error = NetError.empty
        for source in order {
            do {
                AppLog.write("markets: trying \(source.title) currency=\(currency.rawValue)")
                if source == order.first {
                    let ok = await Connectivity.shared.waitUntilOnline(timeout: 3)
                    if !ok {
                        AppLog.write("markets: network still offline before \(source.title)")
                    }
                }
                switch source {
                case .binance:
                    var coins = try await binanceMarkets(currency: currency)
                    if coins.isEmpty {
                        try? await Task.sleep(nanoseconds: 1_200_000_000)
                        coins = try await binanceMarkets(currency: currency)
                    }
                    if coins.isEmpty { throw NetError.empty }
                    AppLog.write("markets: binance ok \(coins.count) coins")
                    return MarketsResult(coins: coins, source: .binance)
                case .coingecko:
                    let coins = try await gecko.markets(currency: currency)
                    if coins.isEmpty { throw NetError.empty }
                    AppLog.write("markets: coingecko ok \(coins.count) coins")
                    return MarketsResult(coins: coins, source: .coingecko)
                case .coincap:
                    let coins = try await coincapMarkets(currency: currency)
                    if coins.isEmpty { throw NetError.empty }
                    AppLog.write("markets: coincap ok \(coins.count) coins")
                    return MarketsResult(coins: coins, source: .coincap)
                case .auto:
                    continue
                }
            } catch {
                AppLog.write("markets: \(source.title) failed: \(NetSession.describe(error))")
                lastError = error
            }
        }
        throw lastError
    }

    // MARK: - 趋势（按 24h 成交额）

    func trending() async throws -> [TrendingCoin] {
        do {
            let coins = try await binanceMarkets(currency: .usd)
            let hot = coins.sorted { ($0.volume24h ?? 0) > ($1.volume24h ?? 0) }.prefix(20)
            return hot.map {
                TrendingCoin(id: $0.id, name: $0.name, symbol: $0.symbol,
                             thumb: $0.image, rank: $0.marketCapRank, price: $0.currentPrice)
            }
        } catch {
            do {
                return try await gecko.trending()
            } catch {
                let result = try await markets(currency: .usd)
                let gainers = result.coins
                    .filter { ($0.priceChange24h ?? 0) > 0 }
                    .sorted { ($0.priceChange24h ?? 0) > ($1.priceChange24h ?? 0) }
                    .prefix(20)
                return gainers.map {
                    TrendingCoin(id: $0.id, name: $0.name, symbol: $0.symbol,
                                 thumb: $0.image, rank: $0.marketCapRank, price: $0.currentPrice)
                }
            }
        }
    }

    // MARK: - 全市场（按成交额统计，不依赖被墙的接口）

    func global() async throws -> GlobalStats {
        let result = try await markets(currency: .usd)
        let coins = result.coins
        let totalCap = coins.compactMap(\.marketCap).reduce(0, +)
        let totalVolume = coins.compactMap(\.volume24h).reduce(0, +)
        let btcVolume = coins.first(where: { $0.symbol.uppercased() == "BTC" })?.volume24h ?? 0
        let ethVolume = coins.first(where: { $0.symbol.uppercased() == "ETH" })?.volume24h ?? 0
        let avgChange = coins.isEmpty ? 0 : coins.compactMap(\.priceChange24h).reduce(0, +) / Double(coins.count)
        return GlobalStats(totalMarketCap: totalCap,
                           totalVolume: totalVolume,
                           change24h: avgChange,
                           btcDominance: totalVolume > 0 ? btcVolume / totalVolume * 100 : 0,
                           ethDominance: totalVolume > 0 ? ethVolume / totalVolume * 100 : 0)
    }

    // MARK: - K 线

    func chart(coinID: String, symbol: String, currency: Fiat, days: Int) async throws -> [ChartPoint] {
        if let points = try? await binanceKlines(coinID: symbol.isEmpty ? coinID : symbol, days: days),
           !points.isEmpty {
            return points
        }
        return try await gecko.chart(coinID: coinID, currency: currency, days: days)
    }

    // MARK: - Binance（公共行情域名，无需 key）

    private struct BinanceTicker: Decodable {
        let symbol: String
        let lastPrice: String
        let priceChangePercent: String
        let quoteVolume: String

        enum CodingKeys: String, CodingKey {
            case symbol
            case lastPrice
            case priceChangePercent
            case quoteVolume
        }
    }

    private var binanceHosts: [String] {
        ["https://data-api.binance.vision", "https://api.binance.com", "https://api1.binance.com"]
    }

    private func binanceMarkets(currency: Fiat) async throws -> [Coin] {
        var lastError: Error = NetError.empty
        for host in binanceHosts {
            do {
                guard let url = URL(string: host + "/api/v3/ticker/24hr") else { continue }
                var req = URLRequest(url: url)
                req.timeoutInterval = 20
                req.setValue("PriceAlerts/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
                AppLog.write("binance: GET \(host)/api/v3/ticker/24hr")
                let (data, response) = try await session.data(for: req)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    AppLog.write("binance: HTTP \(http.statusCode) from \(host)")
                    throw NetError.badStatus(http.statusCode)
                }
                AppLog.write("binance: \(data.count) bytes from \(host)")
                let tickers = try JSONDecoder().decode([BinanceTicker].self, from: data)
                let factor = await fxFactor(for: currency)
                let coins = tickers.compactMap { ticker -> Coin? in
                    guard ticker.symbol.hasSuffix("USDT") else { return nil }
                    let base = String(ticker.symbol.dropLast(4))
                    if base.hasSuffix("UP") || base.hasSuffix("DOWN") ||
                       base.contains("BULL") || base.contains("BEAR") { return nil }
                    guard let price = Double(ticker.lastPrice), price > 0 else { return nil }
                    let change = Double(ticker.priceChangePercent)
                    let volume = Double(ticker.quoteVolume)
                    return Coin(id: base.lowercased(),
                                symbol: base,
                                name: CoinCatalog.name(for: base),
                                image: CoinCatalog.image(for: base),
                                currentPrice: price * factor,
                                priceChange24h: change,
                                marketCap: nil,
                                marketCapRank: nil,
                                volume24h: volume.map { $0 * factor })
                }
                let sorted = coins.sorted { ($0.volume24h ?? 0) > ($1.volume24h ?? 0) }
                return Array(sorted.prefix(200)).enumerated().map { index, coin in
                    Coin(id: coin.id, symbol: coin.symbol, name: coin.name, image: coin.image,
                         currentPrice: coin.currentPrice, priceChange24h: coin.priceChange24h,
                         marketCap: coin.marketCap, marketCapRank: index + 1,
                         volume24h: coin.volume24h)
                }
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    private func binanceKlines(coinID: String, days: Int) async throws -> [ChartPoint] {
        let symbol = coinID.uppercased() + "USDT"
        let interval = days <= 7 ? "1h" : "4h"
        let limit = days <= 7 ? 168 : (days <= 30 ? 180 : 540)
        var lastError: Error = NetError.empty
        for host in binanceHosts {
            do {
                var comps = URLComponents(string: host + "/api/v3/klines")
                comps?.queryItems = [
                    URLQueryItem(name: "symbol", value: symbol),
                    URLQueryItem(name: "interval", value: interval),
                    URLQueryItem(name: "limit", value: "\(limit)"),
                ]
                guard let url = comps?.url else { continue }
                var req = URLRequest(url: url)
                req.timeoutInterval = 20
                let (data, response) = try await session.data(for: req)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw NetError.badStatus(http.statusCode)
                }
                guard let rows = try JSONSerialization.jsonObject(with: data) as? [[Any]] else {
                    throw NetError.badPayload
                }
                return rows.compactMap { row in
                    guard row.count >= 5,
                          let openTime = row[0] as? Double,
                          let close = Double(String(describing: row[4])) else { return nil }
                    return ChartPoint(date: Date(timeIntervalSince1970: openTime / 1000), price: close)
                }
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    // MARK: - 汇率（USD → 目标法币）

    private struct RateResponse: Decodable { let rates: [String: Double] }

    private static var fxCache: [String: (Double, Date)] = [:]

    private func fxFactor(for currency: Fiat) async -> Double {
        guard currency != .usd else { return 1.0 }
        let key = currency.rawValue.uppercased()
        if let cached = Self.fxCache[key], Date().timeIntervalSince(cached.1) < 3600 {
            return cached.0
        }
        do {
            guard let url = URL(string: "https://open.er-api.com/v6/latest/USD") else { return 1.0 }
            var req = URLRequest(url: url)
            req.timeoutInterval = 12
            let (data, _) = try await session.data(for: req)
            let decoded = try JSONDecoder().decode(RateResponse.self, from: data)
            guard let rate = decoded.rates[key], rate > 0 else { return 1.0 }
            Self.fxCache[key] = (rate, Date())
            return rate
        } catch {
            return 1.0
        }
    }

    // MARK: - CoinCap（老接口，作为最后兜底）

    private struct CapAsset: Decodable {
        let id: String
        let rank: String?
        let symbol: String?
        let name: String?
        let priceUsd: String?
        let changePercent24h: String?
        let marketCapUsd: String?
    }

    private struct CapResponse: Decodable { let data: [CapAsset] }

    private func coincapMarkets(currency: Fiat) async throws -> [Coin] {
        guard let url = URL(string: "https://api.coincap.io/v2/assets?limit=100") else {
            throw NetError.badPayload
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        req.setValue("PriceAlerts/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NetError.badStatus(http.statusCode)
        }
        let decoded = try JSONDecoder().decode(CapResponse.self, from: data)
        let factor = await fxFactor(for: currency)
        return decoded.data.compactMap { asset in
            guard let price = Double(asset.priceUsd ?? "") else { return nil }
            let change = Double(asset.changePercent24h ?? "")
            let cap = Double(asset.marketCapUsd ?? "")
            return Coin(id: asset.id,
                        symbol: asset.symbol ?? "",
                        name: asset.name ?? asset.id,
                        image: nil,
                        currentPrice: price * factor,
                        priceChange24h: change,
                        marketCap: cap.map { $0 * factor },
                        marketCapRank: Int(asset.rank ?? ""),
                        volume24h: nil)
        }
    }
}

// MARK: - 网络诊断

struct EndpointCheck: Identifiable {
    let id = UUID()
    let name: String
    let url: String
    var status: String = "检测中…"
    var latency: Double?
    var ok = false
}

struct Diagnostics {
    static let endpoints: [(String, String)] = [
        ("Binance 行情", "https://data-api.binance.vision/api/v3/ticker/24hr?symbol=BTCUSDT"),
        ("Binance 主站", "https://api.binance.com/api/v3/ping"),
        ("CoinGecko", "https://api.coingecko.com/api/v3/ping"),
        ("CoinCap", "https://api.coincap.io/v2/assets?limit=1"),
        ("汇率（er-api）", "https://open.er-api.com/v6/latest/USD"),
        ("BTC（mempool）", "https://mempool.space/api/blocks/tip/height"),
        ("ETH RPC", "https://eth.llamarpc.com"),
        ("SOL RPC", "https://api.mainnet-beta.solana.com"),
    ]

    static func check(_ item: (String, String)) async -> EndpointCheck {
        var result = EndpointCheck(name: item.0, url: item.1)
        guard let url = URL(string: item.1) else {
            result.status = "地址无效"
            return result
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("PriceAlerts/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        if item.1.contains("llamarpc") || item.1.contains("solana") {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = Data(#"{"jsonrpc":"2.0","id":1,"method":"eth_blockNumber","params":[]}"#.utf8)
        }
        let start = Date()
        do {
            let (_, response) = try await NetSession.shared.data(for: req)
            let cost = Date().timeIntervalSince(start)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            result.latency = cost
            result.ok = (200...299).contains(code)
            result.status = "HTTP \(code) · \(Int(cost * 1000))ms"
        } catch {
            result.latency = Date().timeIntervalSince(start)
            result.status = error.localizedDescription
        }
        return result
    }
}
