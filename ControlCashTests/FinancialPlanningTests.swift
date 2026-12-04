import XCTest
import FirebaseFirestore
@testable import ControlCash

@MainActor
final class FinancialPlanningTests: XCTestCase {
    func testProrationMatchesExistingWebSchemaAndRoundsEachEntry() {
        let expected: [RecurrenceFrequency: Double] = [
            .weekly: 433.33, .biweekly: 216.67, .semimonthly: 200, .monthly: 100,
            .bimonthly: 50, .quarterly: 33.33, .fourMonthly: 25, .semiannual: 16.67, .annual: 8.33
        ]
        for frequency in RecurrenceFrequency.allCases {
            let entry = PlannedEntry(id: frequency.id, data: [
                "description": "Servicio", "amount": 100, "frequency": frequency.rawValue,
                "type": "subscription", "monthlyAmount": 999 // Recompute stale derived values.
            ])!
            XCTAssertEqual(entry.monthlyAmount, expected[frequency]!, accuracy: 0.001)
            XCTAssertEqual(entry.kind, .subscription)
        }
    }

    func testPlanningIncludesActiveBudgetsFromEveryLegacyPeriod() {
        let summary = PlanningSummary(
            incomes: [entry(5000), entry(9000, active: false)],
            expenses: [entry(1200), entry(120, frequency: "annual"), entry(1000, active: false)],
            budgets: [budget("food", limit: 800), budget("old", limit: 700, month: 10),
                      budget("prior-year", limit: 500, year: 2025), budget("inactive", limit: 900, active: false)],
            excludingBudgetId: nil)
        XCTAssertEqual(summary.income, 5000)
        XCTAssertEqual(summary.fixedExpenses, 1210)
        XCTAssertEqual(summary.available, 3790)
        XCTAssertEqual(summary.allocated, 2000)
        XCTAssertEqual(summary.unallocated, 1790)
    }

    func testDeficitAndOverAllocationRemainNegativeAndEditingReleasesOriginalLimit() {
        let budgets = [budget("food", limit: 300), budget("transport", limit: 200)]
        let deficit = PlanningSummary(incomes: [entry(100)], expenses: [entry(250)], budgets: budgets)
        XCTAssertEqual(deficit.available, -150)
        XCTAssertEqual(deficit.unallocated, -650)
        let edit = PlanningSummary(incomes: [entry(1000)], expenses: [], budgets: budgets,
                                   excludingBudgetId: "food")
        XCTAssertEqual(edit.allocated, 200)
        XCTAssertEqual(edit.unallocated, 800)
        let empty = PlanningSummary(incomes: [], expenses: [], budgets: [])
        XCTAssertEqual(empty.available, 0)
    }

    func testActualMonthlyTotalsAndVariableBudgetSpendingAvoidDoubleCounting() {
        let transactions = [
            transaction("income", type: .income, amount: 3000),
            transaction("food", amount: 100, category: "food"),
            transaction("card", type: .cardPurchase, amount: 200, category: "food"),
            transaction("fixed", amount: 900, category: "food", recurring: true),
            transaction("outside", amount: 50, category: "other"),
            transaction("missing", amount: 20),
            transaction("transfer", type: .transfer, amount: 600),
            transaction("payment", type: .cardPayment, amount: 700),
            transaction("old", amount: 500, category: "food", date: "2026-10-30"),
            transaction("old-year", amount: 500, date: "2025-11-15"),
            transaction("invalid", amount: .nan), transaction("negative", amount: -10)
        ]
        // Duplicate legacy budgets must never count the same transaction twice in the total.
        let report = MonthlyFinance(transactions: transactions,
            budgets: [budget("food", limit: 500), budget("duplicate", category: "food", limit: 100),
                      budget("other", limit: 200, month: 10, active: false)], month: 11, year: 2026)
        XCTAssertEqual(report.income, 3000)
        XCTAssertEqual(report.totalExpenses, 1270)
        XCTAssertEqual(report.budgetLimit, 500)
        XCTAssertEqual(report.budgetSpent, 300)
        XCTAssertEqual(report.spent(categoryId: "food"), 300)
        XCTAssertEqual(Set(report.unbudgetedExpenses.map(\.id)), ["outside", "missing"])
    }

    func testEditingMonthlyLimitAppliesToPastCurrentAndFuturePeriods() {
        let transactions = [transaction("oct", amount: 100, category: "food", date: "2026-10-15"),
                            transaction("nov", amount: 200, category: "food"),
                            transaction("dec", amount: 300, category: "food", date: "2026-12-15")]
        for (month, spent) in [(10, 100.0), (11, 200.0), (12, 300.0)] {
            let before = MonthlyFinance(transactions: transactions, budgets: [budget("food", limit: 500)], month: month, year: 2026)
            let after = MonthlyFinance(transactions: transactions, budgets: [budget("food", limit: 800)], month: month, year: 2026)
            XCTAssertEqual(before.budgetLimit, 500)
            XCTAssertEqual(after.budgetLimit, 800)
            XCTAssertEqual(before.budgetSpent, spent)
            XCTAssertEqual(after.budgetSpent, spent)
        }
        let nextYear = MonthlyFinance(transactions: [], budgets: [budget("food", limit: 800)], month: 1, year: 2027)
        XCTAssertEqual(nextYear.budgetLimit, 800)
        XCTAssertEqual(nextYear.budgetSpent, 0)
    }

    func testBudgetUsageDetailAndSummaryUseTheSameActiveBudgets() {
        let transactions = [
            transaction("food", amount: 120, category: "food"),
            transaction("bus", type: .cardPurchase, amount: 25, category: "bus"),
            transaction("fixed", amount: 200, category: "bus", recurring: true),
            transaction("inactive", amount: 100, category: "inactive"),
            transaction("other-month", amount: 100, category: "food", date: "2026-10-31")
        ]
        let budgets = [budget("bus", limit: 100), budget("food", limit: 100),
                       budget("inactive", limit: 200, active: false)]
        let categories = [Category(id: "food", data: ["name": "Comida", "type": "expense"])!]
        let finance = MonthlyFinance(transactions: transactions, budgets: budgets, month: 11, year: 2026)

        let report = MonthlyBudgetUsage(finance: finance, categories: categories)

        XCTAssertEqual(report.totals, BudgetUsageAmounts(limit: 200, spent: 145))
        XCTAssertEqual(report.totals.remaining, 55)
        XCTAssertEqual(report.rows.map(\.id), ["food", "bus"])
        XCTAssertEqual(report.rows.map(\.categoryName), ["Comida", "Sin categoría"])
        XCTAssertTrue(report.rows[0].amounts.isExceeded)
        XCTAssertEqual(report.rows[0].amounts.usage, 120)
        XCTAssertEqual(report.rows[0].amounts.progress, 100)
        XCTAssertFalse(BudgetUsageAmounts(limit: 0.30, spent: 0.10 + 0.20).isExceeded)
    }

    func testBudgetWidgetSnapshotUsesCalendarMonthAndClearsWhenTheAccountChanges() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Lima"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23)))
        let nextMonth = try XCTUnwrap(calendar.dateInterval(of: .month, for: now)?.end)
        let later = try XCTUnwrap(calendar.dateInterval(of: .month, for: nextMonth)?.end)
        let december = MonthlyBudgetUsage(totals: BudgetUsageAmounts(limit: 100, spent: 120), rows: [])
        let january = MonthlyBudgetUsage(totals: BudgetUsageAmounts(limit: 100, spent: 10), rows: [])
        let snapshot = BudgetWidgetSnapshot(userID: "first", periods: [
            .init(month: .init(date: now, calendar: calendar), usage: december),
            .init(month: .init(date: nextMonth, calendar: calendar), usage: january)
        ])
        let container = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: container) }
        let store = BudgetWidgetStore(containerURL: container)

        XCTAssertTrue(try store.save(snapshot))
        XCTAssertFalse(try store.save(snapshot))
        XCTAssertFalse(try store.clear(unlessOwnedBy: "first"))
        let saved = try XCTUnwrap(store.load())
        XCTAssertEqual(saved.usage(for: now, calendar: calendar), december)
        XCTAssertEqual(saved.usage(for: nextMonth, calendar: calendar), january)
        XCTAssertNil(saved.usage(for: later, calendar: calendar))
        XCTAssertTrue(try store.clear(unlessOwnedBy: "second"))
        XCTAssertNil(store.load())
        XCTAssertTrue(try store.save(snapshot))
        XCTAssertTrue(try store.clear(unlessOwnedBy: nil))
        XCTAssertNil(store.load())
    }

    func testLegacyCopiesUseLatestConfigurationWithoutDoubleCountingOrRevivingInactiveCopy() {
        let old = budget("old", category: "food", limit: 100, month: 1, updated: 1)
        let latest = budget("latest", category: "food", limit: 300, updated: 2)
        XCTAssertEqual(Budget.monthlyTemplates(from: [latest, old]).map(\.id), ["latest"])
        let summary = PlanningSummary(incomes: [], expenses: [], budgets: [old, latest])
        XCTAssertEqual(summary.allocated, 300)
        let editing = PlanningSummary(incomes: [], expenses: [], budgets: [old, latest], excludingBudgetId: latest.id)
        XCTAssertEqual(editing.allocated, 0)
        let inactive = budget("inactive", category: "food", limit: 300, active: false, updated: 3)
        let report = MonthlyFinance(transactions: [], budgets: [old, latest, inactive], month: 1, year: 2027)
        XCTAssertEqual(report.budgetLimit, 0)
        XCTAssertTrue(report.budgets.isEmpty)
        let tied = budget("zzz", category: "food", limit: 500, updated: 2)
        XCTAssertEqual(Budget.monthlyTemplates(from: [latest, tied]).map(\.id), ["zzz"])
        XCTAssertEqual(Budget.monthlyTemplates(from: [tied, latest]).map(\.id), ["zzz"])
    }

    func testReviewUsesOnlyStoredLowConfidenceAndDetectsMissingOrDeletedCategory() {
        let categories = [Category(id: "food", data: ["name": "Comida", "type": "expense", "isActive": false])!]
        let legacy = transaction("legacy", category: "food")
        XCTAssertFalse(legacy.isRecurring)
        XCTAssertFalse(ExpenseReview.needsReview(legacy, categories: categories))
        for confidence in ["high", "medium", "unknown"] {
            var record = legacy
            record.gmailCategoryConfidence = confidence
            XCTAssertFalse(ExpenseReview.needsReview(record, categories: categories))
        }
        var low = legacy
        low.gmailCategoryConfidence = "low"
        XCTAssertTrue(ExpenseReview.needsReview(low, categories: categories))
        low.gmailCategoryReviewed = true
        XCTAssertFalse(ExpenseReview.needsReview(low, categories: categories))
        low.categoryId = "deleted"
        XCTAssertTrue(ExpenseReview.needsReview(low, categories: categories))
        XCTAssertTrue(ExpenseReview.needsReview(transaction("missing"), categories: categories))
        XCTAssertFalse(ExpenseReview.needsReview(transaction("income", type: .income), categories: categories))
        XCTAssertFalse(ExpenseReview.needsReview(transaction("payment", type: .cardPayment), categories: categories))
    }

    func testTransactionDecodesLegacyDefaultsAndPersistsRecurrenceAndReview() {
        var data: [String: Any] = ["type": "cardPurchase", "amount": 25, "date": "2026-11-29"]
        let legacy = ControlCash.Transaction(id: "legacy", data: data)!
        XCTAssertEqual(legacy.type, .cardPurchase)
        XCTAssertFalse(legacy.isRecurring)
        XCTAssertNil(legacy.gmailCategoryConfidence)
        data["isRecurring"] = true
        data["gmailCategoryConfidence"] = "low"
        data["gmailCategoryReviewed"] = true
        let record = ControlCash.Transaction(id: "new", data: data)!
        let saved = record.firestoreData(isNew: false)
        XCTAssertEqual(saved["isRecurring"] as? Bool, true)
        XCTAssertEqual(saved["gmailCategoryReviewed"] as? Bool, true)
        XCTAssertFalse(record.hasLowCategoryConfidence)
        // The original Gmail classification metadata is retained by Firestore merge.
        XCTAssertNil(saved["gmailCategoryConfidence"])
    }

    func testRecurringQuickPaymentSurvivesPendingDraftRoundTripAndLegacyDecoding() throws {
        let draft = try QuickPaymentDraft(userId: "user", cardId: "visa", cardName: "Visa", currency: "PEN",
            categoryId: "food", categoryName: "Comida", amountText: "25", description: "Suscripción", isRecurring: true)
        let decoded = try JSONDecoder().decode(QuickPaymentDraft.self, from: JSONEncoder().encode(draft))
        XCTAssertEqual(decoded.isRecurring, true)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as? [String: Any])
        json.removeValue(forKey: "isRecurring")
        let legacy = try JSONDecoder().decode(QuickPaymentDraft.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(legacy.isRecurring)
        XCTAssertEqual(legacy.id, draft.id)
    }

    private func entry(_ amount: Double, frequency: String = "monthly", active: Bool = true) -> PlannedEntry {
        PlannedEntry(id: UUID().uuidString, data: ["description": "Plan", "amount": amount,
                                                  "frequency": frequency, "isActive": active])!
    }

    private func budget(_ id: String, category: String? = nil, limit: Double, month: Int = 11,
                        year: Int = 2026, active: Bool = true, updated: Double = 0) -> Budget {
        Budget(id: id, data: ["name": id, "categoryId": category ?? id, "limitAmount": limit,
                              "month": month, "year": year, "isActive": active, "updatedAt": Timestamp(date: Date(timeIntervalSince1970: updated))])!
    }

    private func transaction(_ id: String, type: TransactionType = .expense, amount: Double = 10,
                             category: String? = nil, recurring: Bool = false,
                             date: String = "2026-11-29") -> ControlCash.Transaction {
        ControlCash.Transaction(id: id, type: type, amount: amount, date: date, description: nil, categoryId: category,
                    accountId: nil, destinationAccountId: nil, cardId: nil, paymentMethod: nil, isRecurring: recurring)
    }
}
