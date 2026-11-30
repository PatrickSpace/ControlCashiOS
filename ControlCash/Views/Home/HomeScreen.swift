import SwiftUI

struct HomeScreen: View {
    let authGreeting: String
    let transactions: [Transaction]
    let accounts: [Account]
    let cards: [CreditCard]
    let categories: [Category]
    let budgets: [Budget]
    let onSignOut: () -> Void
    let onAddTransaction: () -> Void
    let onEditTransaction: (Transaction) -> Void
    var isLoading = false
    var errorMessage: String?

    private var currentMonth: Int {
        Calendar.current.component(.month, from: Date())
    }

    private var currentYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    private var finance: MonthlyFinance {
        MonthlyFinance(transactions: transactions, budgets: budgets, month: currentMonth, year: currentYear)
    }

    private var monthlyTransactions: [Transaction] { finance.transactions }
    private var monthlyIncome: Double { finance.income }
    private var monthlyExpenses: Double { finance.totalExpenses }

    private var monthlyBalance: Double {
        monthlyIncome - monthlyExpenses
    }

    private var totalCreditAvailable: Double {
        cards
            .filter(\.isActive)
            .reduce(0) { total, card in
                total + max(card.creditLimit - cardDebt(card.id), 0)
            }
    }

    private var activeBudgets: [Budget] {
        finance.budgets
    }

    private var totalBudgetLimit: Double {
        activeBudgets.reduce(0) { $0 + $1.limitAmount }
    }

    private var totalBudgetSpent: Double {
        finance.budgetSpent
    }

    private var budgetUsage: Double {
        totalBudgetLimit > 0 ? (totalBudgetSpent / totalBudgetLimit) * 100 : 0
    }

    private var budgetRemaining: Double {
        totalBudgetLimit - totalBudgetSpent
    }

    private var recommendedCard: RecommendedCard? {
        var bestRecommendation: RecommendedCard?

        for card in cards where card.isActive {
            let debt = cardDebt(card.id)
            let available = max(card.creditLimit - debt, 0)

            guard available > 0 else {
                continue
            }

            let usage = card.creditLimit > 0 ? min((debt / card.creditLimit) * 100, 100) : 0
            let recommendation = RecommendedCard(
                card: card,
                available: available,
                usage: usage
            )

            if bestRecommendation == nil || available > bestRecommendation!.available {
                bestRecommendation = recommendation
            }
        }

        return bestRecommendation
    }

    var body: some View {
        ZStack {
            ControlCashBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if let errorMessage {
                        Text(errorMessage).font(.footnote).foregroundStyle(Color.controlWarning)
                    }
                    if isLoading { ProgressView("Cargando resumen…").tint(.controlAccent) }
                    dashboard
                    reviewLink
                    recentTransactionsPanel
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            RoundedIcon(systemName: "banknote", color: .controlAccent, size: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text("ControlCash")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)

                Text(authGreeting)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer()

            Button(action: onSignOut) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.headline.weight(.semibold))
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.75))
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityLabel("Cerrar sesión")

            Button(action: onAddTransaction) {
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

    private var dashboard: some View {
        VStack(spacing: 14) {
            monthlyConsumptionPanel
            monthlyBudgetPanel
            SummaryMetricCard(
                title: "Balance",
                value: MoneyFormatter.string(monthlyBalance),
                caption: "\(monthlyTransactions.count) movimientos este mes",
                systemName: "chart.line.uptrend.xyaxis",
                tint: monthlyBalance >= 0 ? .controlSuccess : .controlDanger
            )

            SummaryMetricCard(
                title: "Línea disponible",
                value: MoneyFormatter.string(totalCreditAvailable),
                caption: "\(cards.filter(\.isActive).count) tarjetas activas",
                systemName: "creditcard.and.123",
                tint: .controlAccent
            )

            creditRecommendationCard
        }
    }

    private var monthlyConsumptionPanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 14) {
                Text(Date().formatted(.dateTime.month(.wide).year()).capitalized)
                    .font(.headline).foregroundStyle(.white)
                Text("Consumo e ingresos del mes").font(.subheadline).foregroundStyle(.white.opacity(0.7))
                LabeledContent("Ingresos recibidos", value: MoneyFormatter.string(monthlyIncome))
                LabeledContent("Gastos totales", value: MoneyFormatter.string(monthlyExpenses))
                if monthlyIncome > 0 {
                    ProgressView(value: min(monthlyExpenses / monthlyIncome, 1))
                        .tint(monthlyExpenses > monthlyIncome ? .controlDanger : .controlAccent)
                    Text("\(Int((monthlyExpenses / monthlyIncome * 100).rounded()))% de los ingresos consumidos")
                        .font(.caption).foregroundStyle(.white.opacity(0.72))
                } else {
                    Text("Aún no hay ingresos registrados este mes.").font(.caption).foregroundStyle(Color.controlWarning)
                }
                Text("Incluye gastos recurrentes y compras con tarjeta. Excluye transferencias y pagos de tarjeta.")
                    .font(.caption).foregroundStyle(.white.opacity(0.65))
            }
            .foregroundStyle(.white)
        }
    }

    private var reviewLink: some View {
        NavigationLink {
            ExpenseReviewScreen(transactions: transactions, categories: categories, budgets: budgets,
                                isLoading: isLoading, errorMessage: errorMessage, onEdit: onEditTransaction)
        } label: {
            ControlPanel {
                HStack {
                    Label("Revisar gastos", systemImage: "checklist")
                    Spacer()
                    Text("\(transactions.filter { ExpenseReview.needsReview($0, categories: categories) }.count)")
                    Image(systemName: "chevron.right")
                }
                .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
    }

    private var creditRecommendationCard: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 14) {
                    RoundedIcon(systemName: "creditcard.and.123", color: .controlAccent, size: 46)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Tarjeta recomendada")
                            .font(.headline)
                            .foregroundStyle(.white)

                        Text("Mayor línea disponible para usar")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Spacer()
                }

                if let recommendedCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .lastTextBaseline) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(recommendedCard.card.name)
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(.white)

                                Text(recommendedCard.card.bank)
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.68))
                            }

                            Spacer()

                            Text(MoneyFormatter.string(recommendedCard.available))
                                .font(.title2.weight(.bold))
                                .foregroundStyle(.white)
                        }

                        ProgressView(value: recommendedCard.usage, total: 100)
                            .tint(recommendedCard.usage > 70 ? .controlWarning : .controlAccent)

                        HStack {
                            Label("\(Int(recommendedCard.usage.rounded()))% usado", systemImage: "gauge.with.dots.needle.50percent")
                            Spacer()
                            Text("Disponible completo")
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.72))
                    }
                } else {
                    Text("Agrega una tarjeta activa con línea de crédito para recibir una recomendación.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.72))
                }
            }
        }
    }

    private var monthlyBudgetPanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 14) {
                    RoundedIcon(systemName: "chart.pie", color: budgetTint, size: 46)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Presupuesto del mes")
                            .font(.headline)
                            .foregroundStyle(.white)

                        Text("\(activeBudgets.count) presupuestos · gastos no recurrentes")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Spacer()
                }

                if totalBudgetLimit > 0 {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .lastTextBaseline) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(MoneyFormatter.string(totalBudgetSpent)) consumidos")
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(.white)

                                Text("de \(MoneyFormatter.string(totalBudgetLimit)) presupuestados")
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.68))
                            }

                            Spacer()

                            Text("\(Int(budgetUsage.rounded()))%")
                                .font(.title2.weight(.bold))
                                .foregroundStyle(budgetTint)
                        }

                        ProgressView(value: min(budgetUsage, 100), total: 100)
                            .tint(budgetTint)

                        HStack {
                            Label(budgetStatusText, systemImage: budgetRemaining >= 0 ? "checkmark.circle" : "exclamationmark.triangle")
                            Spacer()
                            Text("\(MoneyFormatter.string(abs(budgetRemaining))) \(budgetRemaining >= 0 ? "restante" : "excedido")")
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.72))
                    }
                } else {
                    Text("Crea presupuestos mensuales desde Presupuestos → Configurar para ver su consumo aquí.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.72))
                }
            }
        }
    }

    private var recentTransactionsPanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    RoundedIcon(systemName: "arrow.left.arrow.right", color: .controlAccent, size: 42)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Últimos movimientos")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)

                        Text("Tus transacciones más recientes")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Spacer()
                }

                LazyVStack(spacing: 10) {
                    ForEach(transactions.prefix(3)) { transaction in
                        TransactionRowView(
                            transaction: transaction,
                            accountName: accountName(for: transaction.accountId),
                            destinationAccountName: accountName(for: transaction.destinationAccountId),
                            categoryName: categoryName(for: transaction.categoryId),
                            cardName: cardName(for: transaction.cardId)
                        )
                    }
                }
            }
        }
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

    private var budgetTint: Color {
        if budgetUsage >= 90 {
            return .controlDanger
        }

        if budgetUsage >= 70 {
            return .controlWarning
        }

        return .controlAccent
    }

    private var budgetStatusText: String {
        if budgetRemaining < 0 {
            return "Presupuesto excedido"
        }

        if budgetUsage >= 90 {
            return "Cerca del límite"
        }

        if budgetUsage >= 70 {
            return "Gasta con cuidado"
        }

        return "Todavía hay margen"
    }

    private func cardDebt(_ cardId: String) -> Double {
        transactions.reduce(0) { debt, transaction in
            switch transaction.type {
            case .cardPurchase:
                return transaction.cardId == cardId ? debt + transaction.amount : debt
            case .cardPayment:
                return transaction.cardId == cardId ? debt - transaction.amount : debt
            case .expense:
                return transaction.paymentMethod == .credit && transaction.cardId == cardId ? debt + transaction.amount : debt
            case .income, .transfer:
                return debt
            }
        }
    }
}
