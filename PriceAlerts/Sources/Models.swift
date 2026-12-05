import Foundation

// MARK: - 行情

struct Coin: Identifiable, Codable, Hashable {
    let id: String
    let symbol: String
    let name: String
    let image: String?
    let currentPrice: Double?
    let priceChange24h: Double?
    let marketCap: Double?
    let marketCapRank: Int?
    let volume24h: Double?

    enum CodingKeys: String, CodingKey {
        case id, symbol, name, image
        case currentPrice = "current_price"
        case priceChange24h = "price_change_percentage_24h"
        case marketCap = "market_cap"
        case marketCapRank = "market_cap_rank"
        case volume24h = "total_volume"
    }

    init(id: String, symbol: String, name: String, image: String?,
         currentPrice: Double?, priceChange24h: Double?,
         marketCap: Double?, marketCapRank: Int?, volume24h: Double? = nil) {
        self.id = id
        self.symbol = symbol
        self.name = name
        self.image = image
        self.currentPrice = currentPrice
        self.priceChange24h = priceChange24h
        self.marketCap = marketCap
        self.marketCapRank = marketCapRank
        self.volume24h = volume24h
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        symbol = try c.decode(String.self, forKey: .symbol)
        name = try c.decode(String.self, forKey: .name)
        image = try c.decodeIfPresent(String.self, forKey: .image)
        currentPrice = try c.decodeIfPresent(Double.self, forKey: .currentPrice)
        priceChange24h = try c.decodeIfPresent(Double.self, forKey: .priceChange24h)
        marketCap = try c.decodeIfPresent(Double.self, forKey: .marketCap)
        marketCapRank = try c.decodeIfPresent(Int.self, forKey: .marketCapRank)
        volume24h = try c.decodeIfPresent(Double.self, forKey: .volume24h)
    }
}

struct ChartPoint: Identifiable, Hashable {
    let id = UUID()
    let date: Date
    let price: Double
}

// MARK: - 法币

enum Fiat: String, CaseIterable, Identifiable {
    case usd, cny, eur, jpy, hkd
    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
    var symbol: String {
        switch self {
        case .usd: return "$"
        case .cny: return "¥"
        case .eur: return "€"
        case .jpy: return "¥"
        case .hkd: return "HK$"
        }
    }
}

// MARK: - 链

enum Chain: String, Codable, CaseIterable, Identifiable {
    case eth, btc, sol

    var id: String { rawValue }

    var title: String {
        switch self {
        case .eth: return "Ethereum"
        case .btc: return "Bitcoin"
        case .sol: return "Solana"
        }
    }

    var ticker: String {
        switch self {
        case .eth: return "ETH"
        case .btc: return "BTC"
        case .sol: return "SOL"
        }
    }

    var placeholder: String {
        switch self {
        case .eth: return "0x…"
        case .btc: return "bc1… / 1… / 3…"
        case .sol: return "Solana 公钥"
        }
    }
}

// MARK: - 提醒

enum AlertDirection: String, Codable, CaseIterable, Identifiable {
    case above, below
    var id: String { rawValue }
    var title: String { self == .above ? "高于" : "低于" }
}

struct PriceAlert: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var coinID: String
    var symbol: String
    var direction: AlertDirection
    var threshold: Double
    var enabled: Bool = true
    var triggeredAt: Date?
}

// MARK: - 地址监控

struct AddressWatch: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var chain: Chain
    var address: String
    var label: String
}

struct AddressBalance: Identifiable, Equatable {
    var id: String { chain.rawValue + "|" + address }
    var chain: Chain
    var address: String
    var amount: Double?
    var detail: String?
    var error: String?
    var updatedAt: Date?
}

// MARK: - 展示辅助

enum Format {
    static func price(_ value: Double?, fiat: Fiat) -> String {
        guard let value else { return "—" }
        let absValue = abs(value)
        let digits: Int
        if absValue >= 1000 { digits = 2 }
        else if absValue >= 1 { digits = 2 }
        else if absValue >= 0.01 { digits = 4 }
        else { digits = 8 }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        f.usesGroupingSeparator = true
        let text = f.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
        return fiat.symbol + text
    }

    static func percent(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%+.2f%%", value)
    }

    static func amount(_ value: Double?, ticker: String) -> String {
        guard let value else { return "—" }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 8
        let text = f.string(from: NSNumber(value: value)) ?? String(value)
        return text + " " + ticker
    }
}
