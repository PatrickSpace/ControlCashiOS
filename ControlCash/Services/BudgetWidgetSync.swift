import Foundation
import OSLog
import WidgetKit

@MainActor
enum BudgetWidgetSync {
    private static let logger = Logger(subsystem: "boxell.Control-Cash", category: "BudgetWidget")

    static func setSession(_ userID: String?) {
        updateStore { try $0.clear(unlessOwnedBy: userID) }
    }

    static func publish(
        userID: String,
        transactions: [Transaction],
        budgets: [Budget],
        categories: [Category],
        now: Date = .now,
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) {
        let nextMonth = calendar.dateInterval(of: .month, for: now)?.end
        let dates = [now] + [nextMonth].compactMap { $0 }
        let periods = dates.map { date in
            let month = BudgetWidgetMonth(date: date, calendar: calendar)
            let finance = MonthlyFinance(transactions: transactions, budgets: budgets, month: month.month, year: month.year)
            return BudgetWidgetSnapshot.Period(month: month, usage: MonthlyBudgetUsage(finance: finance, categories: categories))
        }
        updateStore { try $0.save(BudgetWidgetSnapshot(userID: userID, periods: periods)) }
    }

    private static func updateStore(_ update: (BudgetWidgetStore) throws -> Bool) {
        do {
            guard try update(.shared) else { return }
            WidgetCenter.shared.reloadTimelines(ofKind: BudgetWidget.summaryKind)
            WidgetCenter.shared.reloadTimelines(ofKind: BudgetWidget.detailKind)
        } catch {
            logger.error("Could not update the shared budget snapshot: \(error.localizedDescription, privacy: .private)")
        }
    }
}
