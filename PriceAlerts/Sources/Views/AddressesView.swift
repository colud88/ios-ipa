import SwiftUI

struct AddressesView: View {
    @EnvironmentObject private var store: PriceStore

    @State private var chain: Chain = .eth
    @State private var address = ""
    @State private var label = ""

    var body: some View {
        List {
                Section("查询余额（只读）") {
                    Picker("链", selection: $chain) {
                        ForEach(Chain.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    TextField(chain.placeholder, text: $address)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.callout.monospaced())

                    TextField("备注（可选）", text: $label)

                    Button {
                        store.addAddress(chain: chain, address: address, label: label)
                        address = ""
                        label = ""
                    } label: {
                        Label("添加并查询", systemImage: "plus.circle.fill")
                    }
                    .disabled(address.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                Section("已保存") {
                    if store.addressWatches.isEmpty {
                        Text("添加一个地址，随时查看余额")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        ForEach(store.addressWatches) { watch in
                            NavigationLink {
                                AddressDetailView(watch: watch)
                            } label: {
                                AddressRow(watch: watch)
                            }
                        }
                        .onDelete { indexSet in
                            for index in indexSet { store.removeAddress(store.addressWatches[index]) }
                        }
                    }
                }

                Section {
                    Button {
                        Task { await store.refreshAllAddresses() }
                    } label: {
                        Label("刷新全部", systemImage: "arrow.clockwise")
                    }
                } footer: {
                    Text("余额通过公共 RPC / 区块浏览器读取，不需要私钥，也不会发起任何交易。")
                        .font(.caption2)
                }
            }
        .navigationTitle("地址")
        .refreshable { await store.refreshAllAddresses() }
    }
}

private struct AddressRow: View {
    @EnvironmentObject private var store: PriceStore
    let watch: AddressWatch

    var body: some View {
        let entry = store.balance(for: watch)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(watch.label).font(.subheadline.weight(.medium))
                Text(watch.chain.ticker)
                    .font(.caption2)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.15))
                    .clipShape(Capsule())
                Spacer()
                Button {
                    Task { await store.refreshAddress(watch) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
            }

            Text(watch.address)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            if let error = entry?.error {
                Text(error).font(.caption2).foregroundStyle(.orange)
            } else if let amount = entry?.amount {
                Text(Format.amount(amount, ticker: watch.chain.ticker))
                    .font(.title3.monospacedDigit())
            } else {
                Text("查询中…").font(.caption).foregroundStyle(.secondary)
            }

            if let date = entry?.updatedAt {
                Text(date, style: .time).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
