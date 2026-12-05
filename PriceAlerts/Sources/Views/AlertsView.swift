import SwiftUI

struct AlertsView: View {
    @EnvironmentObject private var store: PriceStore
    @State private var showAdd = false

    var body: some View {
        List {
            if store.alerts.isEmpty {
                Section {
                    Text("还没有提醒。用下方「新建提醒」添加，或到币种详情页设置。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                Section("全部提醒") {
                    ForEach(store.alerts) { alert in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(alert.symbol).font(.subheadline.weight(.medium))
                                Text("\(alert.direction.title) \(Format.price(alert.threshold, fiat: store.currency))")
                                    .font(.caption).foregroundStyle(.secondary)
                                if let date = alert.triggeredAt {
                                    Text("触发于 " + date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { alert.enabled },
                                set: { store.setAlertEnabled(alert, enabled: $0) }
                            ))
                            .labelsHidden()
                        }
                    }
                    .onDelete { indexSet in
                        for index in indexSet { store.removeAlert(store.alerts[index]) }
                    }
                }
            }

            Section {
                Button {
                    showAdd = true
                } label: {
                    Label("新建提醒", systemImage: "plus.circle.fill")
                }
                .disabled(store.coins.isEmpty)
            } footer: {
                Text("到价只提醒一次；再次开启后会重新等待。")
                    .font(.caption2)
            }
        }
        .navigationTitle("价格提醒")
        .sheet(isPresented: $showAdd) {
            AddAlertSheet()
                .environmentObject(store)
        }
    }
}

private struct AddAlertSheet: View {
    @EnvironmentObject private var store: PriceStore
    @Environment(\.dismiss) private var dismiss

    @State private var keyword = ""
    @State private var selected: Coin?
    @State private var direction: AlertDirection = .above
    @State private var threshold = ""

    private var hits: [Coin] {
        let q = keyword.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return Array(store.coins.prefix(20)) }
        return store.coins.filter {
            $0.name.localizedCaseInsensitiveContains(q) || $0.symbol.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("选择币种") {
                    if let selected {
                        HStack {
                            Text(selected.name)
                            Spacer()
                            Text(selected.symbol.uppercased()).foregroundStyle(.secondary)
                            Button("更换") { self.selected = nil }
                        }
                    } else {
                        TextField("搜索币种", text: $keyword)
                        ForEach(hits.prefix(8)) { coin in
                            Button {
                                selected = coin
                                if threshold.isEmpty, let price = coin.currentPrice {
                                    threshold = String(format: "%.2f", price)
                                }
                            } label: {
                                HStack {
                                    Text(coin.name)
                                    Spacer()
                                    Text(Format.price(coin.currentPrice, fiat: store.currency))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                Section("条件") {
                    Picker("方向", selection: $direction) {
                        ForEach(AlertDirection.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    TextField("价格（\(store.currency.title)）", text: $threshold)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle("新建提醒")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        if let coin = selected,
                           let value = Double(threshold.replacingOccurrences(of: ",", with: ".")) {
                            store.addAlert(coin: coin, direction: direction, threshold: value)
                            dismiss()
                        }
                    }
                    .disabled(selected == nil || Double(threshold.replacingOccurrences(of: ",", with: ".")) == nil)
                }
            }
        }
    }
}
