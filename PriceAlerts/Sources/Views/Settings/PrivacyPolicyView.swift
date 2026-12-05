import SwiftUI

struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("隐私政策").font(.title2.weight(.bold))
                Group {
                    Text("我们收集什么").font(.headline)
                    Text("App 只在你主动登录时把邮箱、昵称发送到服务器用于账号识别；自选、提醒、地址监控默认只保存在本机，除非你开启云同步。")
                    Text("我们不收集相册、通讯录、位置、剪贴板内容，也不做设备指纹。")
                    Text("第三方").font(.headline)
                    Text("行情与图表来自 CoinGecko，地址余额来自公共 RPC / mempool.space，请求中只包含你查询的币种或地址。")
                    Text("你的选择").font(.headline)
                    Text("你可以在「我的 → 退出登录」清除账号会话；卸载 App 会删除本机全部数据。")
                }
                .font(.callout)
                Text("最后更新：2026-11").font(.caption).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .navigationTitle("隐私政策")
        .navigationBarTitleDisplayMode(.inline)
    }
}
