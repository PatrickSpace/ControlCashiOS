import XCTest
@testable import ControlCash

@MainActor
final class MonthlySpendingTests: XCTestCase {
    func testOnlyConsumptionCountsAndCategoriesAreRankedByAmount() {
        let transactions = [
            transaction(amount: 40, categoryId: "food"),
            transaction(type: .cardPurchase, amount: 60, categoryId: "food", cardId: "visa"),
            transaction(amount: 150, categoryId: "transport"),
            transaction(type: .income, amount: 1000),
            transaction(type: .transfer, amount: 500),
            transaction(type: .cardPayment, amount: 200, cardId: "visa")
        ]
        let report = report(transactions)
        XCTAssertEqual(report.total, 250, accuracy: 0.001)
        XCTAssertEqual(report.transactionCount, 3)
        XCTAssertEqual(report.categories.map(\.name), ["Transporte", "Comida"])
        XCTAssertEqual(report.categories.map(\.transactionCount), [1, 2])
        XCTAssertEqual(report.categories.first?.share ?? 0, 0.6, accuracy: 0.001)
        XCTAssertEqual(report.categories.reduce(0) { $0 + $1.share }, 1, accuracy: 0.001)
    }

    func testCardFilterAlsoAppliesToTotalAndShares() {
        let transactions = [
            transaction(amount: 70, categoryId: "food", cardId: "visa"),
            transaction(type: .cardPurchase, amount: 30, categoryId: "transport", cardId: "visa"),
            transaction(amount: 400, cardId: "mastercard"),
            transaction(amount: 500),
            transaction(type: .cardPayment, amount: 600, cardId: "visa")
        ]
        let report = report(transactions, cardId: "visa")
        XCTAssertEqual(report.total, 100)
        XCTAssertEqual(report.transactionCount, 2)
        XCTAssertEqual(report.categories.first?.name, "Comida")
        XCTAssertEqual(report.categories.first?.share ?? 0, 0.7, accuracy: 0.001)
        XCTAssertEqual(self.report(transactions, cardId: "unknown").total, 0)
    }

    func testMonthAndYearBoundariesUseTheStoredLocalDate() {
        let transactions = [
            transaction(amount: 10, date: "2026-01-01"),
            transaction(amount: 20, date: "2026-01-31"),
            transaction(amount: 40, date: "2025-12-31"),
            transaction(amount: 80, date: "2026-02-01"),
            transaction(amount: 160, date: "2025-01-15"),
            transaction(amount: 320, date: "2027-01-01")
        ]
        let january = MonthlySpending(transactions: transactions, categories: [], year: 2026, month: 1)
        XCTAssertEqual(january.total, 30)
        XCTAssertEqual(january.transactionCount, 2)
        let leapDay = MonthlySpending(transactions: [transaction(amount: 15, date: "2024-02-29")],
                                     categories: [], year: 2024, month: 2)
        XCTAssertEqual(leapDay.total, 15)
    }

    func testMissingAndInactiveCategoriesKeepTheirSpending() {
        let report = report([
            transaction(amount: 10, categoryId: nil),
            transaction(amount: 20, categoryId: ""),
            transaction(amount: 40, categoryId: "deleted"),
            transaction(amount: 80, categoryId: "food")
        ])
        XCTAssertEqual(report.total, 150)
        XCTAssertEqual(report.categories.map(\.name), ["Comida", "Categoría eliminada", "Sin categoría"])
        XCTAssertEqual(report.categories.last?.transactionCount, 2)
    }

    func testEmptyMonthAndInvalidAmountsHaveNoConsumption() {
        let report = report([
            transaction(amount: 0), transaction(amount: -.infinity),
            transaction(amount: .nan), transaction(amount: -10)
        ])
        XCTAssertEqual(report.total, 0)
        XCTAssertEqual(report.transactionCount, 0)
        XCTAssertTrue(report.categories.isEmpty)
        XCTAssertTrue(self.report([]).categories.isEmpty)
    }

    private func report(_ transactions: [Transaction], cardId: String = "") -> MonthlySpending {
        let categories = [
            Category(id: "food", data: ["name": "Comida", "isActive": false])!,
            Category(id: "transport", data: ["name": "Transporte"])!
        ]
        return MonthlySpending(transactions: transactions, categories: categories,
                               year: 2026, month: 11, cardId: cardId)
    }

    private func transaction(type: TransactionType = .expense, amount: Double,
                             date: String = "2026-11-15", categoryId: String? = nil,
                             cardId: String? = nil) -> Transaction {
        Transaction(id: UUID().uuidString, type: type, amount: amount, date: date,
                    description: nil, categoryId: categoryId, accountId: nil,
                    destinationAccountId: nil, cardId: cardId, paymentMethod: nil)
    }
}
