import SwiftUI

struct AccountsSettingsScreen: View {
    @ObservedObject var viewModel: CatalogsViewModel
    @State private var editor: AccountEditorContext?
    @State private var accountToDelete: Account?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                Text("Las cuentas se usan para ingresos, gastos, transferencias y pagos de tarjetas.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Cuentas") {
                if viewModel.accounts.isEmpty {
                    ContentUnavailableView(
                        "Sin cuentas",
                        systemImage: "wallet.pass",
                        description: Text("Crea tu primera cuenta para registrar movimientos.")
                    )
                } else {
                    ForEach(viewModel.accounts) { account in
                        Button {
                            editor = AccountEditorContext(account: account)
                        } label: {
                            accountRow(account)
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("Eliminar", role: .destructive) {
                                accountToDelete = account
                            }
                        }
                    }
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
        }
        .navigationTitle("Configurar cuentas")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editor = AccountEditorContext(account: nil)
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $editor) { context in
            AccountSettingsEditor(
                draft: context.draft,
                cards: viewModel.cards
            ) { draft in
                try await viewModel.saveAccount(
                    id: draft.documentId,
                    name: draft.name,
                    type: draft.type,
                    classification: draft.classification,
                    cardId: draft.cardId,
                    isActive: draft.isActive
                )
            }
        }
        .confirmationDialog(
            "Eliminar cuenta",
            isPresented: accountDeleteBinding,
            titleVisibility: .visible,
            presenting: accountToDelete
        ) { account in
            Button("Eliminar \(account.name)", role: .destructive) {
                deleteAccount(account)
            }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in
            Text("Las transacciones históricas conservarán el ID, pero la cuenta dejará de estar disponible.")
        }
    }

    private func accountRow(_ account: Account) -> some View {
        HStack(spacing: 12) {
            Image(systemName: account.isActive ? "wallet.pass.fill" : "wallet.pass")
                .foregroundStyle(account.isActive ? Color.controlAccent : .secondary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text(account.name).font(.headline)
                Text("\(account.type.label) · \(account.classification.label)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
            Text(account.isActive ? "Activa" : "Inactiva")
                .font(.caption.weight(.semibold))
                .foregroundStyle(account.isActive ? Color.controlSuccess : .secondary)
        }
        .contentShape(Rectangle())
    }

    private var accountDeleteBinding: Binding<Bool> {
        Binding(
            get: { accountToDelete != nil },
            set: { if !$0 { accountToDelete = nil } }
        )
    }

    private func deleteAccount(_ account: Account) {
        Task {
            do {
                try await viewModel.deleteAccount(id: account.id)
                accountToDelete = nil
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct AccountEditorContext: Identifiable {
    let id = UUID()
    let draft: AccountSettingsDraft

    init(account: Account?) {
        draft = AccountSettingsDraft(account: account)
    }
}

private struct AccountSettingsDraft {
    let documentId: String?
    var name: String
    var type: AccountType
    var classification: AccountClassification
    var cardId: String?
    var isActive: Bool

    init(account: Account?) {
        documentId = account?.id
        name = account?.name ?? ""
        type = account?.type ?? .bank
        classification = account?.classification ?? .cash
        cardId = account?.cardId
        isActive = account?.isActive ?? true
    }
}

private struct AccountSettingsEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: AccountSettingsDraft
    @State private var errorMessage: String?
    @State private var isSaving = false

    let cards: [CreditCard]
    let onSave: (AccountSettingsDraft) async throws -> Void

    init(
        draft: AccountSettingsDraft,
        cards: [CreditCard],
        onSave: @escaping (AccountSettingsDraft) async throws -> Void
    ) {
        _draft = State(initialValue: draft)
        self.cards = cards
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Cuenta") {
                    TextField("Nombre", text: $draft.name)

                    Picker("Tipo", selection: $draft.type) {
                        ForEach(AccountType.allCases) { type in
                            Text(type.label).tag(type)
                        }
                    }

                    Picker("Clasificación", selection: $draft.classification) {
                        ForEach(AccountClassification.allCases) { classification in
                            Text(classification.label).tag(classification)
                        }
                    }

                    if draft.type == .credit {
                        Picker("Tarjeta", selection: cardSelection) {
                            Text("Selecciona una tarjeta").tag("")
                            ForEach(availableCards) { card in
                                Text("\(card.name) · \(card.bank)").tag(card.id)
                            }
                        }
                    }

                    Toggle("Cuenta activa", isOn: $draft.isActive)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(draft.documentId == nil ? "Nueva cuenta" : "Editar cuenta")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: draft.type) { _, type in
                if type != .credit { draft.cardId = nil }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }.disabled(isSaving)
                }
            }
        }
    }

    private var availableCards: [CreditCard] {
        cards.filter { $0.isActive || $0.id == draft.cardId }
    }

    private var cardSelection: Binding<String> {
        Binding(
            get: { draft.cardId ?? "" },
            set: { draft.cardId = $0.nilIfEmpty }
        )
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            errorMessage = "Ingresa un nombre."
            return
        }
        guard draft.type != .credit || draft.cardId != nil else {
            errorMessage = "Selecciona la tarjeta asociada."
            return
        }

        draft.name = name
        isSaving = true
        Task {
            do {
                try await onSave(draft)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }
}

struct CardsSettingsScreen: View {
    @ObservedObject var viewModel: CatalogsViewModel
    @State private var editor: CardEditorContext?
    @State private var cardToDelete: CreditCard?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                Text("Configura la línea de crédito y las fechas de cierre y pago de cada tarjeta.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Tarjetas") {
                if viewModel.cards.isEmpty {
                    ContentUnavailableView(
                        "Sin tarjetas",
                        systemImage: "creditcard",
                        description: Text("Registra una tarjeta para controlar compras y pagos.")
                    )
                } else {
                    ForEach(viewModel.cards) { card in
                        Button {
                            editor = CardEditorContext(card: card)
                        } label: {
                            cardRow(card)
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("Eliminar", role: .destructive) {
                                cardToDelete = card
                            }
                        }
                    }
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
        }
        .navigationTitle("Configurar tarjetas")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editor = CardEditorContext(card: nil)
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $editor) { context in
            CardSettingsEditor(draft: context.draft) { draft in
                try await viewModel.saveCard(
                    id: draft.documentId,
                    name: draft.name,
                    bank: draft.bank,
                    creditLimit: draft.creditLimit,
                    billingDay: draft.billingDay,
                    paymentDueDay: draft.paymentDueDay,
                    lastFour: draft.lastFour,
                    currency: draft.currency,
                    isActive: draft.isActive
                )
            }
        }
        .confirmationDialog(
            "Eliminar tarjeta",
            isPresented: cardDeleteBinding,
            titleVisibility: .visible,
            presenting: cardToDelete
        ) { card in
            Button("Eliminar \(card.name)", role: .destructive) {
                deleteCard(card)
            }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in
            Text("Las transacciones históricas conservarán el ID, pero la tarjeta dejará de estar disponible.")
        }
    }

    private func cardRow(_ card: CreditCard) -> some View {
        HStack(spacing: 12) {
            Image(systemName: card.isActive ? "creditcard.fill" : "creditcard")
                .foregroundStyle(card.isActive ? Color.controlAccent : .secondary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text(card.name).font(.headline)
                Text("\(card.bank) · \(MoneyFormatter.string(card.creditLimit))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Cierre \(card.billingDay) · Pago \(card.paymentDueDay)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()
            Text(card.isActive ? "Activa" : "Inactiva")
                .font(.caption.weight(.semibold))
                .foregroundStyle(card.isActive ? Color.controlSuccess : .secondary)
        }
        .contentShape(Rectangle())
    }

    private var cardDeleteBinding: Binding<Bool> {
        Binding(
            get: { cardToDelete != nil },
            set: { if !$0 { cardToDelete = nil } }
        )
    }

    private func deleteCard(_ card: CreditCard) {
        Task {
            do {
                try await viewModel.deleteCard(id: card.id)
                cardToDelete = nil
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct CardEditorContext: Identifiable {
    let id = UUID()
    let draft: CardSettingsDraft

    init(card: CreditCard?) {
        draft = CardSettingsDraft(card: card)
    }
}

private struct CardSettingsDraft {
    let documentId: String?
    var name: String
    var bank: String
    var creditLimitText: String
    var billingDay: Int
    var paymentDueDay: Int
    var lastFour: String
    var currency: String
    var isActive: Bool

    var creditLimit: Double {
        Double(creditLimitText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    init(card: CreditCard?) {
        documentId = card?.id
        name = card?.name ?? ""
        bank = card?.bank ?? ""
        creditLimitText = card?.creditLimit.cleanString ?? ""
        billingDay = card?.billingDay ?? 1
        paymentDueDay = card?.paymentDueDay ?? 1
        lastFour = card?.lastFour ?? ""
        currency = card?.currency ?? "PEN"
        isActive = card?.isActive ?? true
    }
}

private struct CardSettingsEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: CardSettingsDraft
    @State private var errorMessage: String?
    @State private var isSaving = false
    let onSave: (CardSettingsDraft) async throws -> Void

    init(
        draft: CardSettingsDraft,
        onSave: @escaping (CardSettingsDraft) async throws -> Void
    ) {
        _draft = State(initialValue: draft)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tarjeta") {
                    TextField("Nombre", text: $draft.name)
                    TextField("Banco", text: $draft.bank)
                    TextField("Línea de crédito", text: $draft.creditLimitText)
                        .keyboardType(.decimalPad)

                    Picker("Moneda", selection: $draft.currency) {
                        Text("Soles (PEN)").tag("PEN")
                        Text("Dólares (USD)").tag("USD")
                    }
                }

                Section("Fechas") {
                    Stepper("Día de cierre: \(draft.billingDay)", value: $draft.billingDay, in: 1...31)
                    Stepper("Día de pago: \(draft.paymentDueDay)", value: $draft.paymentDueDay, in: 1...31)
                }

                Section("Identificación") {
                    TextField("Últimos 4 dígitos (opcional)", text: $draft.lastFour)
                        .keyboardType(.numberPad)
                    Toggle("Tarjeta activa", isOn: $draft.isActive)
                }

                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
            }
            .navigationTitle(draft.documentId == nil ? "Nueva tarjeta" : "Editar tarjeta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }.disabled(isSaving)
                }
            }
        }
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let bank = draft.bank.trimmingCharacters(in: .whitespacesAndNewlines)
        let lastFour = draft.lastFour.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !name.isEmpty else {
            errorMessage = "Ingresa un nombre."
            return
        }
        guard !bank.isEmpty else {
            errorMessage = "Ingresa el banco."
            return
        }
        guard Double(draft.creditLimitText.replacingOccurrences(of: ",", with: ".")) != nil,
              draft.creditLimit >= 0 else {
            errorMessage = "Ingresa una línea de crédito válida."
            return
        }
        guard lastFour.isEmpty || (lastFour.count == 4 && lastFour.allSatisfy(\.isNumber)) else {
            errorMessage = "Los últimos dígitos deben ser exactamente cuatro números."
            return
        }

        draft.name = name
        draft.bank = bank
        draft.lastFour = lastFour
        isSaving = true
        Task {
            do {
                try await onSave(draft)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }
}
