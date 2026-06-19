import SwiftUI

struct AccountsScreen: View {
    let accounts: [Account]
    let transactions: [Transaction]
    let onAdjustBalance: (Transaction) -> Void

    @State private var selectedAdjustment: AccountBalanceAdjustment?

    private var accountRows: [AccountBalanceRow] {
        accounts
            .filter(\.isActive)
            .map { account in
                AccountBalanceRow(
                    account: account,
                    balance: accountBalance(account.id)
                )
            }
            .sorted { $0.balance > $1.balance }
    }

    private var totalBalance: Double {
        accountRows.reduce(0) { $0 + $1.balance }
    }

    private var positiveBalance: Double {
        accountRows.reduce(0) { $0 + max($1.balance, 0) }
    }

    private var negativeBalance: Double {
        accountRows.reduce(0) { $0 + abs(min($1.balance, 0)) }
    }

    var body: some View {
        ZStack {
            ControlCashBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    metricsGrid
                    accountsPanel
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(item: $selectedAdjustment) { adjustment in
            BalanceAdjustmentSheet(
                adjustment: adjustment,
                onSave: handleAdjustment
            )
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            RoundedIcon(systemName: "wallet.pass", color: .controlAccent, size: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text("Cuentas")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)

                Text("\(accountRows.count) cuentas activas")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer()
        }
    }

    private var metricsGrid: some View {
        VStack(spacing: 12) {
            SummaryMetricCard(
                title: "Saldo total",
                value: MoneyFormatter.string(totalBalance),
                caption: "\(accountRows.count) cuentas activas",
                systemName: "scalemass",
                tint: totalBalance >= 0 ? .controlSuccess : .controlDanger
            )

            HStack(spacing: 12) {
                SummaryMetricCard(
                    title: "Disponible",
                    value: MoneyFormatter.string(positiveBalance),
                    caption: "Saldos positivos",
                    systemName: "arrow.down.circle",
                    tint: .controlSuccess
                )

                SummaryMetricCard(
                    title: "Negativo",
                    value: MoneyFormatter.string(negativeBalance),
                    caption: "Saldos bajo cero",
                    systemName: "exclamationmark.triangle",
                    tint: negativeBalance > 0 ? .controlDanger : .controlAccent
                )
            }
        }
    }

    private var accountsPanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    RoundedIcon(systemName: "list.bullet.rectangle", color: .controlAccent, size: 42)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Cuentas activas")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)

                        Text("Saldo calculado desde transacciones")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Spacer()
                }

                if accountRows.isEmpty {
                    emptyState
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(accountRows) { row in
                            AccountBalanceCard(row: row) {
                                selectedAdjustment = AccountBalanceAdjustment(row: row)
                            }
                        }
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "wallet.pass")
                .font(.title3)
                .foregroundStyle(Color.controlAccent)

            Text("Agrega cuentas activas para ver sus saldos y ajustar importes.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.controlListItem, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func handleAdjustment(_ adjustment: AccountBalanceAdjustment, newBalance: Double) {
        let difference = newBalance - adjustment.currentBalance

        guard difference != 0 else {
            return
        }

        let transaction = Transaction(
            id: UUID().uuidString,
            type: difference > 0 ? .income : .expense,
            amount: abs(difference),
            date: DateFormatter.controlCashDate.string(from: Date()),
            description: "Ajuste de saldo \(adjustment.account.name)",
            categoryId: nil,
            accountId: adjustment.account.id,
            destinationAccountId: nil,
            cardId: nil,
            paymentMethod: difference < 0 ? .debit : nil
        )

        onAdjustBalance(transaction)
    }

    private func accountBalance(_ accountId: String) -> Double {
        transactions.reduce(0) { balance, transaction in
            switch transaction.type {
            case .income:
                return transaction.accountId == accountId ? balance + transaction.amount : balance
            case .expense:
                return transaction.accountId == accountId ? balance - transaction.amount : balance
            case .cardPayment:
                return transaction.accountId == accountId ? balance - transaction.amount : balance
            case .transfer:
                if transaction.accountId == accountId {
                    return balance - transaction.amount
                }

                if transaction.destinationAccountId == accountId {
                    return balance + transaction.amount
                }

                return balance
            case .cardPurchase:
                return balance
            }
        }
    }
}

private struct AccountBalanceRow: Identifiable {
    let account: Account
    let balance: Double

    var id: String {
        account.id
    }
}

private struct AccountBalanceAdjustment: Identifiable {
    let id: String
    let account: Account
    let currentBalance: Double

    init(row: AccountBalanceRow) {
        id = row.account.id
        account = row.account
        currentBalance = row.balance
    }
}

private struct AccountBalanceCard: View {
    let row: AccountBalanceRow
    let onAdjust: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                RoundedIcon(
                    systemName: iconName,
                    color: row.balance >= 0 ? .controlAccent : .controlDanger,
                    size: 40
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(row.account.name)
                        .font(.headline)
                        .foregroundStyle(.white)

                    Text(typeLabel)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.62))
                }

                Spacer()

                Text(MoneyFormatter.string(row.balance))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(row.balance >= 0 ? .white : .controlDanger)
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)
            }

            Button(action: onAdjust) {
                Label("Ajustar saldo", systemImage: "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.controlInk)
            .background(Color.controlAccent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(14)
        .background(Color.controlListItem, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var typeLabel: String {
        switch row.account.type {
        case .cash:
            return "Efectivo"
        case .bank:
            return "Banco"
        case .savings:
            return "Ahorros"
        case .credit:
            return "Crédito"
        case .investments:
            return "Inversiones"
        }
    }

    private var iconName: String {
        switch row.account.type {
        case .cash:
            return "banknote"
        case .bank:
            return "building.columns"
        case .savings:
            return "archivebox"
        case .credit:
            return "creditcard"
        case .investments:
            return "chart.line.uptrend.xyaxis"
        }
    }
}

private struct BalanceAdjustmentSheet: View {
    @Environment(\.dismiss) private var dismiss

    let adjustment: AccountBalanceAdjustment
    let onSave: (AccountBalanceAdjustment, Double) -> Void

    @State private var balanceText: String
    @State private var validationMessage: String?

    init(
        adjustment: AccountBalanceAdjustment,
        onSave: @escaping (AccountBalanceAdjustment, Double) -> Void
    ) {
        self.adjustment = adjustment
        self.onSave = onSave
        _balanceText = State(initialValue: adjustment.currentBalance.cleanString)
    }

    private var parsedBalance: Double? {
        Double(balanceText.replacingOccurrences(of: ",", with: "."))
    }

    private var difference: Double {
        (parsedBalance ?? adjustment.currentBalance) - adjustment.currentBalance
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Cuenta") {
                    LabeledContent("Cuenta", value: adjustment.account.name)
                    LabeledContent("Saldo actual", value: MoneyFormatter.string(adjustment.currentBalance))
                }

                Section("Nuevo saldo") {
                    TextField("Importe", text: $balanceText)
                        .keyboardType(.decimalPad)

                    if parsedBalance != nil {
                        LabeledContent(
                            difference >= 0 ? "Ingreso a registrar" : "Gasto a registrar",
                            value: MoneyFormatter.string(abs(difference))
                        )
                    }
                }

                if let validationMessage {
                    Section {
                        Text(validationMessage)
                            .foregroundStyle(Color.controlDanger)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.controlBackgroundStart)
            .navigationTitle("Ajustar saldo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        save()
                    }
                }
            }
        }
    }

    private func save() {
        guard let newBalance = parsedBalance else {
            validationMessage = "Ingresa un importe válido."
            return
        }

        guard newBalance != adjustment.currentBalance else {
            validationMessage = "El nuevo saldo debe ser distinto al saldo actual."
            return
        }

        onSave(adjustment, newBalance)
        dismiss()
    }
}
