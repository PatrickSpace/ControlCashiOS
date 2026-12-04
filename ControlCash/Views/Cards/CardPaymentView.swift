import SwiftUI

struct CardPaymentView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: CardPaymentViewModel
    let cardId: String
    let cards: [CreditCard]
    let accounts: [Account]
    let transactions: [Transaction]
    let isReady: Bool

    @State private var accountId = ""
    @State private var availableText = ""
    @State private var date = Date()
    @State private var didInitialize = false
    @FocusState private var availableFocused: Bool

    private var card: CreditCard? { cards.first { $0.id == cardId } }
    private var activeAccounts: [Account] { accounts.filter(\.isActive) }
    private var account: Account? { activeAccounts.first { $0.id == accountId } }
    private var calculation: CardPaymentCalculation? {
        card.flatMap { CardPaymentCalculation(card: $0, transactions: transactions) }
    }
    private var paymentAmount: Decimal? {
        CardPaymentCalculation.parseAvailable(availableText).flatMap { calculation?.paymentAmount(available: $0) }
    }
    private var canSubmit: Bool {
        isReady && card?.isActive == true && (card?.currency ?? "PEN") == "PEN" &&
            account != nil && (paymentAmount ?? 0) > 0 && model.userId != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                if let receipt = model.receipt {
                    Section {
                        Label("Pago registrado", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Color.controlSuccess)
                            .font(.headline)
                            .accessibilityIdentifier("cardPayment.success")
                        summary(receipt)
                    }
                } else if let pending = model.pending {
                    Section("Pago por confirmar") {
                        summary(pending)
                        if model.isSaving {
                            ProgressView("Confirmando el registro…")
                        } else {
                            Text("Este pago está conservado. Reintenta para confirmar el mismo registro sin duplicarlo.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Button("Reintentar registro") {
                                Task { await model.retry() }
                            }
                            .accessibilityIdentifier("cardPayment.retry")
                        }
                    }
                } else {
                    editor
                }

                if let error = model.errorMessage {
                    Section {
                        Text(error)
                            .foregroundStyle(Color.controlWarning)
                            .accessibilityIdentifier("cardPayment.error")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.controlBackgroundStart)
            .navigationTitle("Pagar tarjeta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.receipt == nil ? "Cerrar" : "Listo") { dismiss() }
                        .disabled(model.isSaving)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Listo") { availableFocused = false }
                }
            }
            .tint(.controlAccent)
            .preferredColorScheme(.dark)
            .interactiveDismissDisabled(model.isSaving)
            .onAppear {
                guard !didInitialize else { return }
                didInitialize = true
                if let calculation {
                    availableText = NSDecimalNumber(decimal: calculation.registeredAvailable).stringValue
                }
            }
        }
    }

    @ViewBuilder
    private var editor: some View {
        Section("Tarjeta") {
            Text(card?.name ?? "Tarjeta no disponible")
                .font(.headline)
            if let card, !card.bank.isEmpty {
                Text(card.bank).foregroundStyle(.secondary)
            }
            if let calculation {
                amountRow("Línea de crédito", calculation.creditLimit)
            }
        }

        Section("Detalle del pago") {
            Picker("Cuenta de cargo", selection: $accountId) {
                Text("Selecciona una cuenta").tag("")
                ForEach(activeAccounts) { account in
                    Text(account.name).tag(account.id)
                }
            }
            .accessibilityIdentifier("cardPayment.account")
            DatePicker("Fecha de pago", selection: $date, displayedComponents: .date)
                .accessibilityIdentifier("cardPayment.date")
            TextField("Disponible actual de la tarjeta · S/.", text: $availableText)
                .keyboardType(.decimalPad)
                .focused($availableFocused)
                .accessibilityIdentifier("cardPayment.available")
        }

        if let calculation {
            Section("Resumen") {
                amountRow("Consumo registrado", calculation.debt)
                amountRow("Disponible registrado", calculation.registeredAvailable)
                amountRow("Pago a registrar", paymentAmount ?? 0)
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("cardPayment.amount")
            }
        }

        if let message = validationMessage {
            Section {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Color.controlWarning)
            }
        }

        Section {
            Button {
                guard let card, let account, canSubmit else { return }
                availableFocused = false
                Task {
                    await model.submit(card: card, account: account, transactions: transactions,
                                       availableText: availableText, date: date)
                }
            } label: {
                Label("Registrar pago", systemImage: "creditcard")
                    .frame(maxWidth: .infinity)
            }
            .disabled(!canSubmit)
            .accessibilityIdentifier("cardPayment.save")
        }
    }

    private var validationMessage: String? {
        guard isReady else { return "Espera a que se carguen las cuentas, tarjetas y movimientos. Si hay un error de conexión, vuelve a intentarlo con conexión." }
        guard let card, card.isActive else { return "Esta tarjeta ya no está activa o fue eliminada." }
        guard (card.currency ?? "PEN") == "PEN" else { return "El pago guiado está disponible para tarjetas en soles." }
        guard !activeAccounts.isEmpty else { return "No existen cuentas activas disponibles. Registra o activa una cuenta en Configuración." }
        guard calculation != nil else { return CardPaymentError.invalidData.localizedDescription }
        guard !availableText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        guard let paymentAmount else { return CardPaymentError.invalidAvailable.localizedDescription }
        return paymentAmount > 0 ? nil : CardPaymentError.noPayment.localizedDescription
    }

    private func amountRow(_ title: String, _ amount: Decimal) -> some View {
        LabeledContent(title, value: MoneyFormatter.string(CardPaymentCalculation.double(amount)))
    }

    @ViewBuilder
    private func summary(_ draft: CardPaymentDraft) -> some View {
        LabeledContent("Tarjeta", value: draft.cardName)
        LabeledContent("Cuenta de cargo", value: draft.accountName)
        LabeledContent("Fecha de pago", value: draft.date)
        LabeledContent("Pago", value: MoneyFormatter.string(draft.amount))
    }
}
