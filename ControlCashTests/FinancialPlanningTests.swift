import XCTest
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

    func testPlanningSubtractsActiveFixedExpensesAndOnlySelectedPeriodsBudgets() {
        let summary = PlanningSummary(
            incomes: [entry(5000), entry(9000, active: false)],
            expenses: [entry(1200), entry(120, frequency: "annual"), entry(1000, active: false)],
            budgets: [budget("food", limit: 800), budget("old", limit: 700, month: 10),
                      budget("prior-year", limit: 500, year: 2025), budget("inactive", limit: 900, active: false)],
            month: 11, year: 2026)
        XCTAssertEqual(summary.income, 5000)
        XCTAssertEqual(summary.fixedExpenses, 1210)
        XCTAssertEqual(summary.available, 3790)
        XCTAssertEqual(summary.allocated, 800)
        XCTAssertEqual(summary.unallocated, 2990)
    }

    func testDeficitAndOverAllocationRemainNegativeAndEditingReleasesOriginalLimit() {
        let budgets = [budget("food", limit: 300), budget("transport", limit: 200)]
        let deficit = PlanningSummary(incomes: [entry(100)], expenses: [entry(250)], budgets: budgets, month: 11, year: 2026)
        XCTAssertEqual(deficit.available, -150)
        XCTAssertEqual(deficit.unallocated, -650)
        let edit = PlanningSummary(incomes: [entry(1000)], expenses: [], budgets: budgets,
                                   month: 11, year: 2026, excludingBudgetId: "food")
        XCTAssertEqual(edit.allocated, 200)
        XCTAssertEqual(edit.unallocated, 800)
        let empty = PlanningSummary(incomes: [], expenses: [], budgets: [], month: 11, year: 2026)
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
                      budget("other", limit: 200, month: 10)], month: 11, year: 2026)
        XCTAssertEqual(report.income, 3000)
        XCTAssertEqual(report.totalExpenses, 1270)
        XCTAssertEqual(report.budgetLimit, 600)
        XCTAssertEqual(report.budgetSpent, 300)
        XCTAssertEqual(report.spent(categoryId: "food"), 300)
        XCTAssertEqual(Set(report.unbudgetedExpenses.map(\.id)), ["outside", "missing"])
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
        let legacy = Transaction(id: "legacy", data: data)!
        XCTAssertEqual(legacy.type, .cardPurchase)
        XCTAssertFalse(legacy.isRecurring)
        XCTAssertNil(legacy.gmailCategoryConfidence)
        data["isRecurring"] = true
        data["gmailCategoryConfidence"] = "low"
        data["gmailCategoryReviewed"] = true
        let record = Transaction(id: "new", data: data)!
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
                        year: Int = 2026, active: Bool = true) -> Budget {
        Budget(id: id, data: ["name": id, "categoryId": category ?? id, "limitAmount": limit,
                              "month": month, "year": year, "isActive": active])!
    }

    private func transaction(_ id: String, type: TransactionType = .expense, amount: Double = 10,
                             category: String? = nil, recurring: Bool = false,
                             date: String = "2026-11-29") -> Transaction {
        Transaction(id: id, type: type, amount: amount, date: date, description: nil, categoryId: category,
                    accountId: nil, destinationAccountId: nil, cardId: nil, paymentMethod: nil, isRecurring: recurring)
    }
}
