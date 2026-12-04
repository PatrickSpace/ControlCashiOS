import Foundation

struct BudgetUsageAmounts: Codable, Equatable, Sendable {
    let limit: Double
    let spent: Double

    var remaining: Double { ((limit - spent) * 100).rounded() / 100 }
    var isExceeded: Bool { remaining < 0 }
    var usage: Double { limit > 0 ? (spent / limit) * 100 : 0 }
    var percentage: String { usage.formatted(.number.precision(.fractionLength(0))) + "%" }
    var progress: Double { min(max(usage, 0), 100) }
}

struct BudgetUsageRow: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let categoryName: String
    let amounts: BudgetUsageAmounts
}

struct MonthlyBudgetUsage: Codable, Equatable, Sendable {
    let totals: BudgetUsageAmounts
    let rows: [BudgetUsageRow]
}
