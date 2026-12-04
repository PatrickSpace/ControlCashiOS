import SwiftUI

struct CreditCardsScreen: View {
    let cards: [CreditCard]
    let transactions: [Transaction]
    let accounts: [Account]
    let userId: String?
    let isPaymentReady: Bool
    let paymentErrorMessage: String?

    @StateObject private var paymentModel = CardPaymentViewModel()
    @State private var paymentSelection: CardPaymentSelection?

    private var cardRows: [CreditCardUsageRow] {
        cards
            .filter(\.isActive)
            .map { card in
                let consumed = CardPaymentCalculation(card: card, transactions: transactions)
                    .map { CardPaymentCalculation.double($0.debt) } ?? 0
                let available = max(card.creditLimit - consumed, 0)
                let usage = card.creditLimit > 0 ? min((consumed / card.creditLimit) * 100, 100) : 0

                return CreditCardUsageRow(
                    card: card,
                    creditLimit: card.creditLimit,
                    consumed: consumed,
                    available: available,
                    usage: usage
                )
            }
            .sorted { $0.consumed > $1.consumed }
    }

    private var totalCreditLimit: Double {
        cardRows.reduce(0) { $0 + $1.creditLimit }
    }

    private var totalConsumed: Double {
        cardRows.reduce(0) { $0 + $1.consumed }
    }

    private var totalAvailable: Double {
        max(totalCreditLimit - totalConsumed, 0)
    }

    private var totalUsage: Double {
        totalCreditLimit > 0 ? min((totalConsumed / totalCreditLimit) * 100, 100) : 0
    }

    var body: some View {
        ZStack {
            ControlCashBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    metricsGrid
                    totalUsagePanel
                    if let error = paymentErrorMessage {
                        ControlPanel {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(Color.controlWarning)
                        }
                    } else if !isPaymentReady {
                        ProgressView("Cargando datos para registrar pagos…")
                            .tint(.controlAccent)
                    }
                    if let pending = paymentModel.pending {
                        Button {
                            paymentSelection = CardPaymentSelection(id: pending.cardId)
                        } label: {
                            Label("Confirmar pago pendiente de \(pending.cardName)", systemImage: "clock.arrow.circlepath")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                                .background(Color.controlListItem, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .tint(.controlWarning)
                    }
                    cardsPanel
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear { paymentModel.setSession(userId) }
        .onChange(of: userId) { _, newUserId in
            paymentSelection = nil
            paymentModel.setSession(newUserId)
        }
        .sheet(item: $paymentSelection, onDismiss: { paymentModel.clearReceipt() }) { selection in
            CardPaymentView(model: paymentModel, cardId: selection.id, cards: cards,
                            accounts: accounts, transactions: transactions, isReady: isPaymentReady)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            RoundedIcon(systemName: "creditcard.viewfinder", color: .controlAccent, size: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text("Tarjetas")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)

                Text("\(cardRows.count) tarjetas activas")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer()
        }
    }

    private var metricsGrid: some View {
        VStack(spacing: 12) {
            SummaryMetricCard(
                title: "Línea total",
                value: MoneyFormatter.string(totalCreditLimit),
                caption: "\(cardRows.count) tarjetas disponibles",
                systemName: "creditcard",
                tint: .controlAccent
            )

            HStack(spacing: 12) {
                SummaryMetricCard(
                    title: "Consumido",
                    value: MoneyFormatter.string(totalConsumed),
                    caption: "\(Int(totalUsage.rounded()))% de uso",
                    systemName: "creditcard.trianglebadge.exclamationmark",
                    tint: usageTint(totalUsage)
                )

                SummaryMetricCard(
                    title: "Disponible",
                    value: MoneyFormatter.string(totalAvailable),
                    caption: "Línea no utilizada",
                    systemName: "wallet.pass",
                    tint: .controlSuccess
                )
            }
        }
    }

    private var totalUsagePanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    RoundedIcon(systemName: "chart.pie", color: usageTint(totalUsage), size: 42)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Uso total de línea")
                            .font(.headline)
                            .foregroundStyle(.white)

                        Text("\(Int(totalUsage.rounded()))% usado")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Spacer()
                }

                ProgressView(value: totalUsage, total: 100)
                    .tint(usageTint(totalUsage))

                HStack {
                    Label(MoneyFormatter.string(totalConsumed), systemImage: "creditcard.trianglebadge.exclamationmark")
                    Spacer()
                    Label(MoneyFormatter.string(totalAvailable), systemImage: "creditcard.and.123")
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.72))
            }
        }
    }

    private var cardsPanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    RoundedIcon(systemName: "chart.bar", color: .controlAccent, size: 42)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Uso por tarjeta")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)

                        Text("Línea, saldo disponible y consumido")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Spacer()
                }

                if cardRows.isEmpty {
                    emptyState
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(cardRows) { row in
                            CreditCardUsageCard(row: row, tint: usageTint(row.usage),
                                               canPay: isPaymentReady && userId != nil && paymentModel.pending == nil) {
                                paymentModel.clearReceipt()
                                paymentSelection = CardPaymentSelection(id: row.card.id)
                            }
                        }
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "creditcard.badge.plus")
                .font(.title3)
                .foregroundStyle(Color.controlAccent)

            Text("Registra tarjetas activas para ver su línea, saldo disponible y consumo.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.controlListItem, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func usageTint(_ usage: Double) -> Color {
        if usage >= 85 {
            return .controlDanger
        }

        if usage >= 65 {
            return .controlWarning
        }

        return .controlAccent
    }
}

private struct CardPaymentSelection: Identifiable {
    let id: String
}

private struct CreditCardUsageRow: Identifiable {
    let card: CreditCard
    let creditLimit: Double
    let consumed: Double
    let available: Double
    let usage: Double

    var id: String {
        card.id
    }
}

private struct CreditCardUsageCard: View {
    let row: CreditCardUsageRow
    let tint: Color
    let canPay: Bool
    let onPay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                RoundedIcon(systemName: "creditcard", color: tint, size: 40)

                VStack(alignment: .leading, spacing: 4) {
                    Text(row.card.name)
                        .font(.headline)
                        .foregroundStyle(.white)

                    Text(row.card.bank.isEmpty ? "Banco no registrado" : row.card.bank)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.62))
                }

                Spacer()

                Text("\(Int(row.usage.rounded()))%")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(tint)
            }

            ProgressView(value: row.usage, total: 100)
                .tint(tint)

            VStack(spacing: 10) {
                CreditCardAmountRow(
                    title: "Línea de crédito",
                    value: MoneyFormatter.string(row.creditLimit),
                    systemName: "creditcard"
                )

                CreditCardAmountRow(
                    title: "Saldo disponible",
                    value: MoneyFormatter.string(row.available),
                    systemName: "creditcard.and.123",
                    valueColor: .controlSuccess
                )

                CreditCardAmountRow(
                    title: "Consumido",
                    value: MoneyFormatter.string(row.consumed),
                    systemName: "creditcard.trianglebadge.exclamationmark",
                    valueColor: tint
                )
            }

            Button(action: onPay) {
                Label("Pagar tarjeta", systemImage: "creditcard")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.controlAccent)
            .disabled(!canPay)
            .accessibilityIdentifier("cardPayment.open.\(row.id)")
        }
        .padding(14)
        .background(Color.controlListItem, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct CreditCardAmountRow: View {
    let title: String
    let value: String
    let systemName: String
    var valueColor: Color = .white

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.62))
                .frame(width: 18)

            Text(title)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.68))

            Spacer()

            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.74)
        }
    }
}
