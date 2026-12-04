import SwiftUI

struct TransactionEditorView: View {
    @Environment(\.dismiss) private var dismiss

    let context: TransactionEditorContext
    let accounts: [Account]
    let cards: [CreditCard]
    let categories: [Category]
    let onSave: (Transaction) -> Void

    @State private var type: TransactionType
    @State private var amountText: String
    @State private var date: Date
    @State private var description: String
    @State private var categoryId: String
    @State private var accountId: String
    @State private var destinationAccountId: String
    @State private var cardId: String
    @State private var paymentMethod: PaymentMethod
    @State private var isRecurring: Bool
    @State private var categoryReviewed: Bool
    @State private var validationMessage: String?

    init(
        context: TransactionEditorContext,
        accounts: [Account],
        cards: [CreditCard],
        categories: [Category],
        onSave: @escaping (Transaction) -> Void
    ) {
        self.context = context
        self.accounts = accounts
        self.cards = cards
        self.categories = categories
        self.onSave = onSave

        let transaction = context.transaction
        _type = State(initialValue: transaction.type == .cardPurchase ? .expense : transaction.type)
        _amountText = State(initialValue: transaction.amount.cleanString)
        _date = State(initialValue: DateFormatter.controlCashDate.date(from: transaction.date) ?? Date())
        _description = State(initialValue: transaction.description ?? "")
        _categoryId = State(initialValue: transaction.categoryId ?? "")
        _accountId = State(initialValue: transaction.accountId ?? accounts.first?.id ?? "")
        _destinationAccountId = State(initialValue: transaction.destinationAccountId ?? accounts.dropFirst().first?.id ?? accounts.first?.id ?? "")
        _cardId = State(initialValue: transaction.cardId ?? cards.first?.id ?? "")
        _paymentMethod = State(initialValue: transaction.type == .cardPurchase ? .credit : (transaction.paymentMethod ?? .debit))
        _isRecurring = State(initialValue: transaction.isRecurring)
        _categoryReviewed = State(initialValue: transaction.gmailCategoryReviewed)
    }

    private var title: String {
        context.isNew ? "Nueva transacción" : "Editar transacción"
    }

    private var compatibleCategories: [Category] {
        categories.filter { category in
            guard category.isActive || category.id == context.transaction.categoryId else { return false }

            switch type {
            case .income:
                return category.type == .income
            case .expense, .cardPurchase:
                return category.type == .expense
            case .transfer, .cardPayment:
                return false
            }
        }
    }

    private var usesAccount: Bool {
        type == .income ||
        type == .transfer ||
        type == .cardPayment ||
        (type == .expense && [.cash, .debit].contains(paymentMethod))
    }

    private var usesDestinationAccount: Bool {
        type == .transfer
    }

    private var usesCard: Bool {
        type == .cardPayment ||
        type == .cardPurchase ||
        (type == .expense && paymentMethod == .credit)
    }

    private var usesCategory: Bool {
        type == .income || type == .expense || type == .cardPurchase
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Movimiento") {
                    Picker("Tipo", selection: $type) {
                        ForEach(TransactionType.editorCases) { type in
                            Text(type.label).tag(type)
                        }
                    }

                    DatePicker("Fecha", selection: $date, displayedComponents: .date)

                    TextField("Monto", text: $amountText)
                        .keyboardType(.decimalPad)

                    TextField("Descripción", text: $description, axis: .vertical)
                        .lineLimit(2...4)
                }

                if type == .expense {
                    Section("Método de pago") {
                        Picker("Método", selection: $paymentMethod) {
                            ForEach(PaymentMethod.allCases) { method in
                                Text(method.label).tag(method)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                Section("Detalle") {
                    if type.isExpense {
                        Toggle("Gasto recurrente", isOn: $isRecurring)
                    }
                    if usesCategory {
                        Picker("Categoría", selection: $categoryId) {
                            Text("Sin categoría").tag("")
                            ForEach(compatibleCategories) { category in
                                Text(category.name).tag(category.id)
                            }
                        }
                        LabeledContent("Clasificación", value: context.isNew || categoryId.nilIfEmpty != context.transaction.categoryId?.nilIfEmpty
                            ? (categoryId.isEmpty ? "Sin categoría" : "Manual al guardar") : context.transaction.classificationLabel)
                        if context.transaction.hasLowCategoryConfidence {
                            Toggle("Confirmar categoría revisada", isOn: $categoryReviewed)
                            Text("Revisa la categoría sugerida. Al confirmarla, el gasto dejará de aparecer por baja confianza.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }

                    if usesAccount {
                        Picker(accountPickerTitle, selection: $accountId) {
                            ForEach(activeAccounts) { account in
                                Text(account.name).tag(account.id)
                            }
                        }
                    }

                    if usesDestinationAccount {
                        Picker("Cuenta destino", selection: $destinationAccountId) {
                            ForEach(activeAccounts) { account in
                                Text(account.name).tag(account.id)
                            }
                        }
                    }

                    if usesCard {
                        Picker("Tarjeta", selection: $cardId) {
                            ForEach(activeCards) { card in
                                Text("\(card.name) - \(card.bank)").tag(card.id)
                            }
                        }
                    }
                }

                if let validationMessage {
                    Section {
                        Text(validationMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.controlBackgroundStart)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        handleSave()
                    }
                }
            }
            .onChange(of: type) {
                normalizeDependentFields()
            }
            .onChange(of: paymentMethod) {
                normalizeDependentFields()
            }
        }
    }

    private var accountPickerTitle: String {
        switch type {
        case .transfer:
            return "Cuenta origen"
        case .cardPayment:
            return "Cuenta de cargo"
        case .expense:
            return "Cuenta a cargo"
        case .income, .cardPurchase:
            return "Cuenta"
        }
    }

    private var activeAccounts: [Account] {
        accounts.filter(\.isActive)
    }

    private var activeCards: [CreditCard] {
        cards.filter(\.isActive)
    }

    private func handleSave() {
        guard let amount = QuickPaymentDraft.parseAmount(amountText) else {
            validationMessage = "Ingresa un monto mayor a cero."
            return
        }

        guard description.count <= 180 else {
            validationMessage = "La descripción debe tener 180 caracteres o menos."
            return
        }

        if usesDestinationAccount && accountId == destinationAccountId {
            validationMessage = "La cuenta origen y destino deben ser distintas."
            return
        }

        if usesAccount && accountId.isEmpty {
            validationMessage = "Selecciona una cuenta."
            return
        }

        if usesCard && cardId.isEmpty {
            validationMessage = "Selecciona una tarjeta."
            return
        }

        if categoryReviewed && usesCategory && !compatibleCategories.contains(where: { $0.id == categoryId }) {
            validationMessage = "Selecciona una categoría válida para confirmar la revisión."
            return
        }

        let normalizedType = type == .cardPurchase ? .expense : type
        var transaction = context.transaction
        transaction.type = normalizedType
        transaction.amount = amount
        transaction.date = DateFormatter.controlCashDate.string(from: date)
        transaction.description = description.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        transaction.setCategoryManually(usesCategory ? categoryId.nilIfEmpty : nil, isNew: context.isNew)
        transaction.accountId = usesAccount ? accountId.nilIfEmpty : nil
        transaction.destinationAccountId = usesDestinationAccount ? destinationAccountId.nilIfEmpty : nil
        transaction.cardId = usesCard ? cardId.nilIfEmpty : nil
        transaction.paymentMethod = normalizedType == .expense ? (type == .cardPurchase ? .credit : paymentMethod) : nil
        transaction.isRecurring = normalizedType.isExpense && isRecurring
        transaction.gmailCategoryReviewed = transaction.gmailCategoryReviewed || categoryReviewed

        onSave(transaction)
        dismiss()
    }

    private func normalizeDependentFields() {
        validationMessage = nil

        if !compatibleCategories.contains(where: { $0.id == categoryId }) {
            categoryId = compatibleCategories.first?.id ?? ""
        }

        if usesAccount && !activeAccounts.contains(where: { $0.id == accountId }) {
            accountId = activeAccounts.first?.id ?? ""
        }

        if usesDestinationAccount && !activeAccounts.contains(where: { $0.id == destinationAccountId }) {
            destinationAccountId = activeAccounts.first(where: { $0.id != accountId })?.id ?? ""
        }

        if usesCard && !activeCards.contains(where: { $0.id == cardId }) {
            cardId = activeCards.first?.id ?? ""
        }

        if usesDestinationAccount && destinationAccountId == accountId {
            destinationAccountId = activeAccounts.first(where: { $0.id != accountId })?.id ?? ""
        }
    }
}

