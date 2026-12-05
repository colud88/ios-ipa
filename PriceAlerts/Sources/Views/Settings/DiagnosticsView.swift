import SwiftUI
import UIKit

struct DiagnosticsView: View {
    @ObservedObject private var connectivity = Connectivity.shared
    @State private var checks: [EndpointCheck] = Diagnostics.endpoints.map {
        EndpointCheck(name: $0.0, url: $0.1)
    }
    @State private var running = false

    var body: some View {
        List {
            Section {
                Button {
                    Task { await runAll() }
                } label: {
                    HStack {
                        if running { ProgressView() }
                        Label(running ? "检测中…" : "重新检测", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(running)
            } footer: {
                Text("用来确认是哪个接口在你这台设备上连不通。绿色为可用，红色为不可用。")
                    .font(.caption2)
            }

            Section {
                HStack {
                    Circle()
                        .fill(connectivity.online ? Color.green : Color.red)
                        .frame(width: 8, height: 8)
                    Text("系统网络状态")
                    Spacer()
                    Text(connectivity.description).foregroundStyle(.secondary)
                }
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Button {
                        UIApplication.shared.open(url)
                    } label: {
                        Label("打开本 App 设置（检查无线数据权限）", systemImage: "gearshape")
                    }
                }
            } header: {
                Text("本机网络")
            } footer: {
                Text("如果所有接口都是「offline」，说明 iOS 没给这个 App 联网：设置 → 蜂窝网络/无线局域网 → 行情提醒 → 打开；或者代理/VPN 的「分应用」规则把它排除了。")
                    .font(.caption2)
            }

            Section("接口") {
                ForEach(checks) { check in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Circle()
                                .fill(check.ok ? Color.green : (check.latency == nil ? Color.secondary.opacity(0.3) : Color.red))
                                .frame(width: 8, height: 8)
                            Text(check.name).font(.subheadline.weight(.medium))
                            Spacer()
                            Text(check.status)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Text(check.url)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .padding(.vertical, 2)
                }
            }

            Section("建议") {
                Text("「Binance 行情」可用就用自动模式；都不通时建议检查是否开了代理，或改用「Binance」手动指定。")
                    .font(.footnote)
            }
        }
        .navigationTitle("网络诊断")
        .task { await runAll() }
    }

    private func runAll() async {
        running = true
        defer { running = false }
        checks = Diagnostics.endpoints.map { EndpointCheck(name: $0.0, url: $0.1) }
        for (index, item) in Diagnostics.endpoints.enumerated() {
            let result = await Diagnostics.check(item)
            if index < checks.count {
                checks[index] = result
            }
        }
    }
}
