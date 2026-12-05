import SwiftUI

struct AboutView: View {
    var body: some View {
        List {
            Section("关于") {
                LabeledContent("名称", value: "行情提醒")
                LabeledContent("版本", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                LabeledContent("构建", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1")
            }

            Section("数据来源") {
                Link("CoinGecko（行情 / 图表 / 趋势）", destination: URL(string: "https://www.coingecko.com")!)
                Link("mempool.space（BTC 余额）", destination: URL(string: "https://mempool.space")!)
                Link("Ethereum 公共 RPC", destination: URL(string: "https://eth.llamarpc.com")!)
                Link("Solana 公共 RPC", destination: URL(string: "https://api.mainnet-beta.solana.com")!)
            }

            Section("合规声明") {
                Text("""
                本应用不托管任何数字资产，不创建或保存私钥、助记词，不签署或广播任何交易。

                所有行情与地址余额均来自公开接口，仅供参考，不构成任何投资建议。
                """)
                .font(.footnote)
            }

            Section("联系") {
                if let url = AppConfig.privacyURL {
                    Link("隐私政策", destination: url)
                }
                if let url = AppConfig.termsURL {
                    Link("用户协议", destination: url)
                }
                Link("反馈邮箱", destination: URL(string: "mailto:\(AppConfig.supportEmail)")!)
            }
        }
        .navigationTitle("关于与合规")
    }
}
