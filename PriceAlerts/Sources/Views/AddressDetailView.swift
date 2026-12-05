import SwiftUI
import CoreImage.CIFilterBuiltins
import UIKit

struct AddressDetailView: View {
    @EnvironmentObject private var store: PriceStore
    let watch: AddressWatch

    @State private var copied = false

    private var entry: AddressBalance? { store.balance(for: watch) }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 6) {
                    Text(watch.label).font(.headline)
                    Text(watch.chain.title).font(.caption).foregroundStyle(.secondary)
                }

                if let image = qrImage(from: watch.address) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 180, height: 180)
                        .padding(12)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Text(watch.address)
                    .font(.footnote.monospaced())
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                    .padding(.horizontal)

                HStack(spacing: 12) {
                    Button {
                        UIPasteboard.general.string = watch.address
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    } label: {
                        Label(copied ? "已复制" : "复制地址", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.bordered)

                    Button {
                        Task { await store.refreshAddress(watch) }
                    } label: {
                        Label("刷新", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                }

                VStack(spacing: 6) {
                    if let error = entry?.error {
                        Text(error).font(.footnote).foregroundStyle(.orange)
                    } else if let amount = entry?.amount {
                        Text(Format.amount(amount, ticker: watch.chain.ticker))
                            .font(.largeTitle.monospacedDigit().weight(.semibold))
                    } else {
                        ProgressView()
                    }
                    if let date = entry?.updatedAt {
                        Text(date, style: .time).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)

                explorerSection

                Text("仅查询公开账本上的余额，不需要也不会上传私钥。")
                    .font(.caption2).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            .padding()
        }
        .navigationTitle("地址详情")
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.refreshAddress(watch) }
    }

    @ViewBuilder
    private var explorerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("在区块浏览器查看").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
            if let url = explorerURL {
                Link(destination: url) {
                    Label("打开 \(explorerName)", systemImage: "safari")
                }
                .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var explorerName: String {
        switch watch.chain {
        case .eth: return "Etherscan"
        case .btc: return "mempool.space"
        case .sol: return "Solscan"
        }
    }

    private var explorerURL: URL? {
        switch watch.chain {
        case .eth: return URL(string: "https://etherscan.io/address/\(watch.address)")
        case .btc: return URL(string: "https://mempool.space/address/\(watch.address)")
        case .sol: return URL(string: "https://solscan.io/account/\(watch.address)")
        }
    }

    private func qrImage(from text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
