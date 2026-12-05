import Foundation

struct AddressResult {
    var amount: Double
    var detail: String?
}

struct AddressLookup {
    private var session: URLSession = NetSession.shared

    func balance(chain: Chain, address: String) async throws -> AddressResult {
        switch chain {
        case .eth: return try await ethBalance(address)
        case .btc: return try await btcBalance(address)
        case .sol: return try await solBalance(address)
        }
    }

    // MARK: Ethereum（公共 RPC，只读）

    private func ethBalance(_ address: String) async throws -> AddressResult {
        let endpoints = ["https://eth.llamarpc.com", "https://cloudflare-eth.com", "https://rpc.ankr.com/eth"]
        var lastError: Error = NetError.empty
        for endpoint in endpoints {
            do {
                guard let url = URL(string: endpoint) else { continue }
                var req = URLRequest(url: url)
                req.httpMethod = "POST"
                req.timeoutInterval = 15
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.httpBody = try JSONSerialization.data(withJSONObject: [
                    "jsonrpc": "2.0", "id": 1, "method": "eth_getBalance",
                    "params": [address, "latest"],
                ])
                let (data, _) = try await session.data(for: req)
                guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let hex = obj["result"] as? String else { throw NetError.badPayload }
                let trimmed = hex.hasPrefix("0x") ? String(hex.dropFirst(2)) : hex
                let wei = UInt64(trimmed, radix: 16) ?? 0
                return AddressResult(amount: Double(wei) / 1e18, detail: "ETH")
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    // MARK: Bitcoin（mempool.space）

    private struct MempoolAddress: Decodable {
        struct Stats: Decodable {
            let funded: Int
            let spent: Int
            enum CodingKeys: String, CodingKey {
                case funded = "funded_txo_sum"
                case spent = "spent_txo_sum"
            }
        }
        let chain_stats: Stats
    }

    private func btcBalance(_ address: String) async throws -> AddressResult {
        guard let url = URL(string: "https://mempool.space/api/address/\(address)") else {
            throw NetError.badPayload
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, http.statusCode == 400 {
            throw NetError.badStatus(400)
        }
        let decoded = try JSONDecoder().decode(MempoolAddress.self, from: data)
        let sats = decoded.chain_stats.funded - decoded.chain_stats.spent
        return AddressResult(amount: Double(sats) / 1e8, detail: "BTC（未确认交易不计）")
    }

    // MARK: Solana（公共 RPC）

    private func solBalance(_ address: String) async throws -> AddressResult {
        let endpoints = ["https://api.mainnet-beta.solana.com", "https://solana-rpc.publicnode.com"]
        var lastError: Error = NetError.empty
        for endpoint in endpoints {
            do {
                guard let url = URL(string: endpoint) else { continue }
                var req = URLRequest(url: url)
                req.httpMethod = "POST"
                req.timeoutInterval = 15
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.httpBody = try JSONSerialization.data(withJSONObject: [
                    "jsonrpc": "2.0", "id": 1, "method": "getBalance",
                    "params": [address],
                ])
                let (data, _) = try await session.data(for: req)
                guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let result = obj["result"] as? [String: Any],
                      let lamports = result["value"] as? Double else { throw NetError.badPayload }
                return AddressResult(amount: lamports / 1e9, detail: "SOL")
            } catch {
                lastError = error
            }
        }
        throw lastError
    }
}
