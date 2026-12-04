import Foundation

// Matches the existing recurringExpenses schema and the web's monthly proration.
enum RecurrenceFrequency: String, CaseIterable, Identifiable {
    case weekly, biweekly, semimonthly, monthly, bimonthly, quarterly
    case fourMonthly = "four_monthly"
    case semiannual, annual

    var id: String { rawValue }
    var label: String {
        switch self {
        case .weekly: return "Semanal"
        case .biweekly: return "Quincenal"
        case .semimonthly: return "Dos veces al mes"
        case .monthly: return "Mensual"
        case .bimonthly: return "Bimestral"
        case .quarterly: return "Trimestral"
        case .fourMonthly: return "Cuatrimestral"
        case .semiannual: return "Semestral"
        case .annual: return "Anual"
        }
    }
    var proration: Double {
        switch self {
        case .weekly: return 52.0 / 12
        case .biweekly: return 26.0 / 12
        case .semimonthly: return 2
        case .monthly: return 1
        case .bimonthly: return 1.0 / 2
        case .quarterly: return 1.0 / 3
        case .fourMonthly: return 1.0 / 4
        case .semiannual: return 1.0 / 6
        case .annual: return 1.0 / 12
        }
    }
    func monthlyAmount(_ amount: Double) -> Double {
        (amount * proration * 100).rounded() / 100
    }
}

enum RecurringExpenseKind: String, CaseIterable, Identifiable {
    case necessary, pet, leisure, optional, subscription
    var id: String { rawValue }
    var label: String {
        switch self {
        case .necessary: return "Necesario"
        case .pet: return "Mascota"
        case .leisure: return "Ocio"
        case .optional: return "Opcional"
        case .subscription: return "Suscripción"
        }
    }
}

struct PlannedEntry: Identifiable {
    let id: String
    let description: String
    let amount: Double
    let frequency: RecurrenceFrequency
    let kind: RecurringExpenseKind
    let isActive: Bool

    var monthlyAmount: Double { frequency.monthlyAmount(amount) }

    init?(id: String, data: [String: Any]) {
        guard let description = data["description"] as? String,
              let amount = Transaction.amountValue(from: data["amount"]),
              amount.isFinite, amount > 0 else { return nil }
        self.id = id
        self.description = description
        self.amount = amount
        frequency = RecurrenceFrequency(rawValue: data["frequency"] as? String ?? "monthly") ?? .monthly
        kind = RecurringExpenseKind(rawValue: data["type"] as? String ?? "necessary") ?? .necessary
        isActive = data["isActive"] as? Bool ?? true
    }
}

struct PlanningSummary {
    let income: Double
    let fixedExpenses: Double
    let allocated: Double
    var available: Double { income - fixedExpenses }
    var unallocated: Double { available - allocated }

    init(incomes: [PlannedEntry], expenses: [PlannedEntry], budgets: [Budget],
         excludingBudgetId: String? = nil) {
        income = incomes.filter(\.isActive).reduce(0) { $0 + $1.monthlyAmount }
        fixedExpenses = expenses.filter(\.isActive).reduce(0) { $0 + $1.monthlyAmount }
        allocated = Budget.monthlyTemplates(from: budgets).filter {
            $0.isActive && $0.id != excludingBudgetId
        }.reduce(0) { $0 + $1.limitAmount }
    }
}

extension Budget {
    // Legacy copies from different months represent one shared monthly configuration.
    // Choose before filtering isActive so disabling the latest never revives an old copy.
    static func monthlyTemplates(from budgets: [Budget]) -> [Budget] {
        let grouped = Dictionary(grouping: budgets.filter { $0.period == "monthly" }, by: \.categoryId)
        return grouped.values.compactMap { copies in
            copies.max {
                if $0.updatedAt != $1.updatedAt { return $0.updatedAt < $1.updatedAt }
                return $0.id < $1.id
            }
        }.sorted {
            if $0.name != $1.name { return $0.name < $1.name }
            return $0.id < $1.id
        }
    }
}

struct MonthlyFinance {
    let transactions: [Transaction]
    let budgets: [Budget]
    var expenses: [Transaction] { transactions.filter { $0.type.isExpense } }
    var variableExpenses: [Transaction] { expenses.filter { !$0.isRecurring } }
    var income: Double { transactions.filter { $0.type == .income }.reduce(0) { $0 + $1.amount } }
    var totalExpenses: Double { expenses.reduce(0) { $0 + $1.amount } }
    var budgetLimit: Double { budgets.reduce(0) { $0 + $1.limitAmount } }
    var budgetSpent: Double {
        let categories = Set(budgets.map(\.categoryId))
        return variableExpenses.filter { categories.contains($0.categoryId ?? "") }.reduce(0) { $0 + $1.amount }
    }
    var unbudgetedExpenses: [Transaction] {
        let categories = Set(budgets.map(\.categoryId))
        return variableExpenses.filter { !categories.contains($0.categoryId ?? "") }
    }

    init(transactions: [Transaction], budgets: [Budget], month: Int, year: Int) {
        let prefix = String(format: "%04d-%02d-", year, month)
        self.transactions = transactions.filter { $0.date.hasPrefix(prefix) && $0.amount.isFinite && $0.amount > 0 }
        self.budgets = Budget.monthlyTemplates(from: budgets).filter(\.isActive)
    }

    func spent(categoryId: String) -> Double {
        variableExpenses.filter { $0.categoryId == categoryId }.reduce(0) { $0 + $1.amount }
    }
}

extension MonthlyBudgetUsage {
    init(finance: MonthlyFinance, categories: [Category]) {
        let categoryNames = Dictionary(categories.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let expensesByCategory = Dictionary(grouping: finance.variableExpenses, by: \.categoryId)
        let rows = finance.budgets.map { budget in
            let spent = expensesByCategory[budget.categoryId, default: []].reduce(0) { $0 + $1.amount }
            return BudgetUsageRow(
                id: budget.id,
                name: budget.name,
                categoryName: categoryNames[budget.categoryId] ?? "Sin categoría",
                amounts: BudgetUsageAmounts(limit: budget.limitAmount, spent: spent)
            )
        }
        self.init(
            totals: BudgetUsageAmounts(limit: finance.budgetLimit, spent: finance.budgetSpent),
            rows: rows.sorted { $0.amounts.usage > $1.amounts.usage }
        )
    }
}

enum ExpenseReview {
    static func missingCategory(_ transaction: Transaction, categories: [Category]) -> Bool {
        guard transaction.type.isExpense else { return false }
        return !categories.contains { $0.id == transaction.categoryId && $0.type == .expense }
    }

    static func needsReview(_ transaction: Transaction, categories: [Category]) -> Bool {
        transaction.type.isExpense && (missingCategory(transaction, categories: categories) || transaction.hasLowCategoryConfidence)
    }
}
