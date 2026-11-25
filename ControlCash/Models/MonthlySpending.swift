import Foundation

struct CategorySpending: Identifiable {
    let id: String
    let name: String
    let amount: Double
    let transactionCount: Int
    let share: Double
}

struct MonthlySpending {
    let categories: [CategorySpending]
    let total: Double
    let transactionCount: Int

    init(transactions: [Transaction], categories: [Category], year: Int, month: Int, cardId: String = "") {
        // Stored dates are local yyyy-MM-dd strings; do not shift them through UTC.
        let monthPrefix = String(format: "%04d-%02d-", year, month)
        let expenses = transactions.filter {
            $0.type.isExpense && $0.date.hasPrefix(monthPrefix) &&
                (cardId.isEmpty || $0.cardId == cardId) && $0.amount.isFinite && $0.amount > 0
        }
        let total = expenses.reduce(0) { $0 + $1.amount }
        let grouped = Dictionary(grouping: expenses) { $0.categoryId?.nilIfEmpty ?? "" }

        self.total = total
        self.transactionCount = expenses.count
        self.categories = grouped.map { categoryId, transactions in
            let amount = transactions.reduce(0) { $0 + $1.amount }
            let name = categories.first { $0.id == categoryId }?.name ??
                (categoryId.isEmpty ? "Sin categoría" : "Categoría eliminada")
            return CategorySpending(
                id: categoryId,
                name: name,
                amount: amount,
                transactionCount: transactions.count,
                share: total > 0 ? amount / total : 0
            )
        }.sorted {
            if $0.amount != $1.amount { return $0.amount > $1.amount }
            if $0.name != $1.name { return $0.name < $1.name }
            return $0.id < $1.id
        }
    }
}
