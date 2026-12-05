import Foundation

enum NetError: LocalizedError {
    case badStatus(Int)
    case badPayload
    case empty

    var errorDescription: String? {
        switch self {
        case .badStatus(let code): return "服务返回 HTTP \(code)"
        case .badPayload: return "返回数据格式不正确"
        case .empty: return "没有数据"
        }
    }
}

struct TrendingCoin: Identifiable, Hashable {
    let id: String
    let name: String
    let symbol: String
    let thumb: String?
    let rank: Int?
    let price: Double?
}

struct GlobalStats: Equatable {
    let totalMarketCap: Double
    let totalVolume: Double
    let change24h: Double
    let btcDominance: Double
    let ethDominance: Double
}

struct CoinGecko {
    private let base = "https://api.coingecko.com/api/v3"
    private var session: URLSession = NetSession.shared

    func markets(currency: Fiat, perPage: Int = 100) async throws -> [Coin] {
        var comps = URLComponents(string: base + "/coins/markets")!
        comps.queryItems = [
            URLQueryItem(name: "vs_currency", value: currency.rawValue),
            URLQueryItem(name: "order", value: "market_cap_desc"),
            URLQueryItem(name: "per_page", value: "\(perPage)"),
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "price_change_percentage", value: "24h"),
            URLQueryItem(name: "sparkline", value: "false"),
        ]
        guard let url = comps.url else { throw NetError.badPayload }
        let data = try await raw(url)
        return try JSONDecoder().decode([Coin].self, from: data)
    }

    func prices(ids: [String], currency: Fiat) async throws -> [String: Double] {
        let clean = ids.filter { !$0.isEmpty }
        guard !clean.isEmpty else { return [:] }
        var comps = URLComponents(string: base + "/simple/price")!
        comps.queryItems = [
            URLQueryItem(name: "ids", value: clean.joined(separator: ",")),
            URLQueryItem(name: "vs_currencies", value: currency.rawValue),
        ]
        guard let url = comps.url else { throw NetError.badPayload }
        let data = try await raw(url)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: [String: Double]] else {
            throw NetError.badPayload
        }
        var out: [String: Double] = [:]
        for (key, value) in obj {
            if let price = value[currency.rawValue] { out[key] = price }
        }
        return out
    }

    func chart(coinID: String, currency: Fiat, days: Int = 7) async throws -> [ChartPoint] {
        var comps = URLComponents(string: base + "/coins/\(coinID)/market_chart")!
        comps.queryItems = [
            URLQueryItem(name: "vs_currency", value: currency.rawValue),
            URLQueryItem(name: "days", value: "\(days)"),
        ]
        guard let url = comps.url else { throw NetError.badPayload }
        let data = try await raw(url)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let prices = obj["prices"] as? [[Double]] else { throw NetError.empty }
        return prices.compactMap { pair in
            guard pair.count >= 2 else { return nil }
            return ChartPoint(date: Date(timeIntervalSince1970: pair[0] / 1000.0), price: pair[1])
        }
    }

    private func raw(_ url: URL) async throws -> Data {
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.setValue("PriceAlerts/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NetError.badStatus(http.statusCode)
        }
        if data.isEmpty { throw NetError.empty }
        return data
    }

    func trending() async throws -> [TrendingCoin] {
        guard let url = URL(string: base + "/search/trending") else { throw NetError.badPayload }
        let data = try await raw(url)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let coins = obj["coins"] as? [[String: Any]] else { throw NetError.badPayload }
        return coins.compactMap { entry in
            guard let item = entry["item"] as? [String: Any],
                  let cid = item["id"] as? String,
                  let name = item["name"] as? String,
                  let symbol = item["symbol"] as? String else { return nil }
            let rank = item["market_cap_rank"] as? Int
            let thumb = item["thumb"] as? String
            let price = (item["data"] as? [String: Any])?["price"] as? Double
            return TrendingCoin(id: cid, name: name, symbol: symbol, thumb: thumb, rank: rank, price: price)
        }
    }

    func global() async throws -> GlobalStats {
        guard let url = URL(string: base + "/global") else { throw NetError.badPayload }
        let data = try await raw(url)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = obj["data"] as? [String: Any] else { throw NetError.badPayload }
        let cap = (payload["total_market_cap"] as? [String: Double])?["usd"] ?? 0
        let volume = (payload["total_volume"] as? [String: Double])?["usd"] ?? 0
        let change = payload["market_cap_change_percentage_24h_usd"] as? Double ?? 0
        let dominance = payload["market_cap_percentage"] as? [String: Double] ?? [:]
        return GlobalStats(totalMarketCap: cap, totalVolume: volume, change24h: change,
                           btcDominance: dominance["btc"] ?? 0, ethDominance: dominance["eth"] ?? 0)
    }
}
