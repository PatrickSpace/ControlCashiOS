import SwiftUI

struct TransactionsScreen: View {
    let transactions: [Transaction]
    let isLoading: Bool
    let errorMessage: String?
    let accounts: [Account]
    let cards: [CreditCard]
    let categories: [Category]
    let onAdd: () -> Void
    let onEdit: (Transaction) -> Void
    let onDelete: (Transaction) -> Void

    @State private var selectedAccountId = ""
    @State private var selectedPaymentMethod = ""
    @State private var selectedCardId = ""
    @State private var selectedCategoryId = ""
    @State private var searchText = ""
    @State private var selectedClassification = ""

    private var hasActiveFilters: Bool {
        !selectedAccountId.isEmpty ||
        !selectedPaymentMethod.isEmpty ||
        !selectedCardId.isEmpty ||
        !selectedCategoryId.isEmpty ||
        !selectedClassification.isEmpty ||
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var filteredTransactions: [Transaction] {
        let normalizedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        return transactions.filter { transaction in
            let matchesAccount = selectedAccountId.isEmpty ||
                transaction.accountId == selectedAccountId ||
                transaction.destinationAccountId == selectedAccountId

            let matchesPaymentMethod = selectedPaymentMethod.isEmpty ||
                (transaction.type == .expense && transaction.paymentMethod?.rawValue == selectedPaymentMethod)

            let matchesCard = selectedCardId.isEmpty || transaction.cardId == selectedCardId
            let matchesCategory = selectedCategoryId.isEmpty || transaction.categoryId == selectedCategoryId
            let matchesDescription = normalizedSearch.isEmpty ||
                transaction.descriptionText.localizedCaseInsensitiveContains(normalizedSearch)

            let matchesClassification = selectedClassification.isEmpty || transaction.classificationSource.rawValue == selectedClassification
            return matchesAccount && matchesPaymentMethod && matchesCard && matchesCategory && matchesDescription && matchesClassification
        }
    }

    var body: some View {
        ZStack {
            ControlCashBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    statusPanel
                    filtersPanel
                    resultsPanel
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder
    private var statusPanel: some View {
        if isLoading || errorMessage != nil {
            ControlPanel {
                VStack(alignment: .leading, spacing: 10) {
                    if isLoading {
                        HStack(spacing: 10) {
                            ProgressView()
                                .tint(.controlAccent)

                            Text("Cargando transacciones...")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.72))
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(Color.controlDanger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            RoundedIcon(systemName: "arrow.left.arrow.right", color: .controlAccent, size: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text("Transacciones")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)

                Text("\(filteredTransactions.count) de \(transactions.count) movimientos")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer()

            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.headline.weight(.bold))
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.controlInk)
            .background(Color.controlAccent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityLabel("Nueva transacción")
        }
    }

    private var filtersPanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .foregroundStyle(Color.controlAccent)

                    Text("Filtros")
                        .font(.headline)
                        .foregroundStyle(.white)

                    Spacer()

                    if hasActiveFilters {
                        Button("Limpiar") {
                            clearFilters()
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.controlAccent)
                    }
                }

                TextField("Buscar descripción", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(12)
                    .foregroundStyle(.white)
                    .background(Color.controlField, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(alignment: .trailing) {
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.white.opacity(0.58))
                                    .padding(.trailing, 12)
                            }
                        }
                    }

                VStack(spacing: 10) {
                    FilterPicker(
                        title: "Cuenta",
                        systemName: "wallet.pass",
                        selection: $selectedAccountId,
                        options: accounts.map { FilterOption(id: $0.id, title: accountOptionTitle($0)) }
                    )

                    FilterPicker(
                        title: "Tipo de gasto",
                        systemName: "creditcard",
                        selection: $selectedPaymentMethod,
                        options: PaymentMethod.allCases.map { FilterOption(id: $0.rawValue, title: $0.label) }
                    )

                    FilterPicker(
                        title: "Tarjeta",
                        systemName: "creditcard.viewfinder",
                        selection: $selectedCardId,
                        options: cards.map { FilterOption(id: $0.id, title: cardOptionTitle($0)) }
                    )

                    FilterPicker(
                        title: "Clasificación",
                        systemName: "sparkles",
                        selection: $selectedClassification,
                        options: CategoryClassificationSource.allCases.map { FilterOption(id: $0.rawValue, title: $0.label) }
                    )

                    FilterPicker(
                        title: "Categoría",
                        systemName: "tag",
                        selection: $selectedCategoryId,
                        options: categories.map { FilterOption(id: $0.id, title: categoryOptionTitle($0)) }
                    )
                }

                if isLoading {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(.controlAccent)

                        Text("Cargando transacciones...")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.72))
                    }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(Color.controlDanger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var resultsPanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    RoundedIcon(systemName: "list.bullet.rectangle", color: .controlAccent, size: 42)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Resultados")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)

                        Text(hasActiveFilters ? "Coincidencias para los filtros seleccionados" : "Todas las transacciones")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Spacer()
                }

                if filteredTransactions.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "tray")
                            .font(.system(size: 34, weight: .semibold))
                            .foregroundStyle(Color.controlAccent)

                        Text("No hay transacciones para estos filtros.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.72))
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredTransactions) { transaction in
                            TransactionRowView(
                                transaction: transaction,
                                accountName: accountName(for: transaction.accountId),
                                destinationAccountName: accountName(for: transaction.destinationAccountId),
                                categoryName: categoryName(for: transaction.categoryId),
                                cardName: cardName(for: transaction.cardId),
                                onEdit: {
                                    onEdit(transaction)
                                },
                                onDelete: {
                                    onDelete(transaction)
                                }
                            )
                        }
                    }
                }
            }
        }
    }

    private func clearFilters() {
        selectedAccountId = ""
        selectedPaymentMethod = ""
        selectedCardId = ""
        selectedCategoryId = ""
        searchText = ""
        selectedClassification = ""
    }

    private func accountName(for id: String?) -> String? {
        guard let id else { return nil }
        return accounts.first { $0.id == id }?.name
    }

    private func cardName(for id: String?) -> String? {
        guard let id else { return nil }
        return cards.first { $0.id == id }?.name
    }

    private func categoryName(for id: String?) -> String? {
        guard let id else { return nil }
        return categories.first { $0.id == id }?.name
    }

    private func accountOptionTitle(_ account: Account) -> String {
        account.isActive ? account.name : "\(account.name) - Inactiva"
    }

    private func cardOptionTitle(_ card: CreditCard) -> String {
        let title = "\(card.name) - \(card.bank)"
        return card.isActive ? title : "\(title) - Inactiva"
    }

    private func categoryOptionTitle(_ category: Category) -> String {
        let title = "\(category.name) - \(category.type.label)"
        return category.isActive ? title : "\(title) - Inactiva"
    }
}

struct FilterOption: Identifiable {
    let id: String
    let title: String
}

struct FilterPicker: View {
    let title: String
    let systemName: String
    @Binding var selection: String
    let options: [FilterOption]

    var body: some View {
        Menu {
            Button("Todos") {
                selection = ""
            }

            ForEach(options) { option in
                Button(option.title) {
                    selection = option.id
                }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: systemName)
                    .foregroundStyle(Color.controlAccent)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.58))

                    Text(selectedTitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .padding(12)
            .background(Color.controlField, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var selectedTitle: String {
        guard !selection.isEmpty else {
            return "Todos"
        }

        return options.first { $0.id == selection }?.title ?? "Todos"
    }
}


struct TransactionRowView: View {
    let transaction: Transaction
    let accountName: String?
    let destinationAccountName: String?
    let categoryName: String?
    let cardName: String?
    var onEdit: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil

    private var detail: String {
        switch transaction.type {
        case .transfer:
            return "\(accountName ?? "Origen") -> \(destinationAccountName ?? "Destino")"
        case .cardPayment:
            return "\(accountName ?? "Cuenta") -> \(cardName ?? "Tarjeta")"
        case .cardPurchase:
            return cardName ?? "Tarjeta"
        case .income, .expense:
            return categoryName ?? accountName ?? transaction.paymentMethod?.label ?? "Movimiento"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            RoundedIcon(systemName: transaction.type.iconName, color: transaction.type.tint, size: 42)

            VStack(alignment: .leading, spacing: 4) {
                Text(transaction.descriptionText)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if transaction.isRecurring && transaction.type.isExpense {
                    Label("Recurrente", systemImage: "repeat")
                        .font(.caption2).foregroundStyle(Color.controlAccent)
                }

                if transaction.classificationSource != .notApplicable {
                    Label(transaction.classificationLabel, systemImage: transaction.classificationSource.icon)
                        .font(.caption2).foregroundStyle(transaction.classificationSource.tint)
                        .lineLimit(2)
                        .accessibilityLabel("Clasificación: \(transaction.classificationLabel)")
                }

                Text("\(transaction.formattedDate) - \(transaction.type.label) - \(detail)")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 8) {
                Text(transaction.signedAmount)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(transaction.type.amountColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if let onEdit, let onDelete {
                    HStack(spacing: 2) {
                        Button(action: onEdit) {
                            Image(systemName: "pencil")
                                .frame(width: 28, height: 28)
                        }
                        .accessibilityLabel("Editar transacción")

                        Button(role: .destructive, action: onDelete) {
                            Image(systemName: "trash")
                                .frame(width: 28, height: 28)
                        }
                        .accessibilityLabel("Eliminar transacción")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white.opacity(0.72))
                }
            }
        }
        .padding(12)
        .background(Color.controlListItem, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}
