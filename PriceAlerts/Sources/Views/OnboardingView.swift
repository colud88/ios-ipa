import SwiftUI

struct OnboardingView: View {
    var onFinish: () -> Void
    @State private var page = 0

    private let pages: [(icon: String, title: String, text: String)] = [
        ("chart.line.uptrend.xyaxis", "行情与图表",
         "市值前 100 币种实时行情、24 小时涨跌、7/30/90 天走势图。"),
        ("star.fill", "自选与价格提醒",
         "把关注的币加进自选，设置到价提醒，价格触达时本地通知你。"),
        ("wallet.pass", "地址余额查询",
         "输入 ETH / BTC / SOL 地址即可查看余额。不托管资产，不接触私钥，不发起交易。"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, item in
                    VStack(spacing: 24) {
                        Spacer()
                        Image(systemName: item.icon)
                            .font(.system(size: 72, weight: .light))
                            .foregroundStyle(Color.accentColor)
                        Text(item.title).font(.title2.weight(.semibold))
                        Text(item.text)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                        Spacer()
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                if page < pages.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    onFinish()
                }
            } label: {
                Text(page < pages.count - 1 ? "下一步" : "开始使用")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)

            Button("跳过") { onFinish() }
                .font(.footnote)
                .padding(.bottom, 16)
        }
    }
}
