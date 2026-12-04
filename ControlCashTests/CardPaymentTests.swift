import XCTest
@testable import ControlCash

@MainActor
final class CardPaymentTests: XCTestCase {
    func testAvailableAcceptsZeroAndDecimalCommaWithoutGuessingOrRounding() {
        XCTAssertEqual(CardPaymentCalculation.parseAvailable("0"), 0)
        XCTAssertEqual(CardPaymentCalculation.parseAvailable(" 12,50 "), Decimal(string: "12.50"))
        XCTAssertEqual(CardPaymentCalculation.parseAvailable("0.01"), Decimal(string: "0.01"))
        for input in ["", " ", "-1", "NaN", "inf", "1e3", "1.234", "1,234.56", "1000000000", "1.2.3"] {
            XCTAssertNil(CardPaymentCalculation.parseAvailable(input), input)
        }
    }

    func testPartialAndFullPaymentsMatchWebCalculation() throws {
        let calculation = try XCTUnwrap(CardPaymentCalculation(card: card(), transactions: [purchase(2000)]))
        XCTAssertEqual(calculation.debt, 2000)
        XCTAssertEqual(calculation.registeredAvailable, 3000)
        XCTAssertEqual(calculation.paymentAmount(available: 3500), 500)
        XCTAssertEqual(calculation.paymentAmount(available: 5000), 2000)
        XCTAssertEqual(calculation.paymentAmount(available: 3000), 0)
        XCTAssertEqual(calculation.paymentAmount(available: 2500), 0)
        XCTAssertEqual(calculation.paymentAmount(available: 0), 0)
        XCTAssertNil(calculation.paymentAmount(available: -1))
        XCTAssertNil(calculation.paymentAmount(available: 5001))
    }

    func testAllHistoryAndLegacyPurchasesCountButOtherCardsAndDebitDoNot() throws {
        let transactions = [
            purchase(1000, date: "2025-01-01"),
            purchase(500, type: .cardPurchase),
            purchase(250, type: .cardPayment),
            purchase(999, cardId: "other"),
            purchase(888, method: .debit),
            purchase(777, type: .income),
            purchase(666, type: .transfer)
        ]
        let calculation = try XCTUnwrap(CardPaymentCalculation(card: card(), transactions: transactions))
        XCTAssertEqual(calculation.debt, 1250)
        XCTAssertEqual(calculation.registeredAvailable, 3750)
        XCTAssertEqual(calculation.paymentAmount(available: 4000), 250)
    }

    func testOverLimitDebtAndCreditBalance() throws {
        let overLimit = try XCTUnwrap(CardPaymentCalculation(card: card(), transactions: [purchase(5500)]))
        XCTAssertEqual(overLimit.registeredAvailable, 0)
        XCTAssertEqual(overLimit.paymentAmount(available: 0), 500)
        XCTAssertEqual(overLimit.paymentAmount(available: 5000), 5500)
        let credit = try XCTUnwrap(CardPaymentCalculation(card: card(), transactions: [purchase(100, type: .cardPayment)]))
        XCTAssertEqual(credit.debt, 0)
        XCTAssertEqual(credit.paymentAmount(available: 5000), 0)
    }

    func testCentPrecisionDoesNotCreatePhantomPayments() throws {
        let calculation = try XCTUnwrap(CardPaymentCalculation(card: card(limit: 1), transactions: [
            purchase(0.1), purchase(0.2), purchase(0.3, type: .cardPayment)
        ]))
        XCTAssertEqual(calculation.debt, 0)
        XCTAssertEqual(calculation.paymentAmount(available: 1), 0)
        let oneCent = try XCTUnwrap(CardPaymentCalculation(card: card(limit: 1), transactions: [purchase(0.1), purchase(0.2)]))
        XCTAssertEqual(oneCent.paymentAmount(available: Decimal(string: "0.71")!), Decimal(string: "0.01"))
    }

    func testInvalidStoredMoneyCannotProduceAPayment() {
        XCTAssertNil(CardPaymentCalculation(card: card(limit: .infinity), transactions: []))
        XCTAssertNil(CardPaymentCalculation(card: card(limit: -1), transactions: []))
        XCTAssertNil(CardPaymentCalculation(card: card(), transactions: [purchase(.nan)]))
        XCTAssertNil(CardPaymentCalculation(card: card(), transactions: [purchase(-10)]))
    }

    func testDraftUsesExistingTransactionContractAndDoesNotDoubleCountSpending() throws {
        let purchases = [purchase(2000)]
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-04T12:30:00Z"))
        let draft = try CardPaymentDraft(userId: "u1", card: card(), account: account(),
                                         transactions: purchases, availableText: "3500", date: date)
        let transaction = draft.transaction
        XCTAssertEqual(transaction.type, .cardPayment)
        XCTAssertEqual(transaction.amount, 500)
        XCTAssertEqual(transaction.cardId, "visa")
        XCTAssertEqual(transaction.accountId, "bank")
        XCTAssertEqual(transaction.description, "Pago Visa")
        XCTAssertEqual(transaction.date, DateFormatter.controlCashDate.string(from: date))
        XCTAssertNil(transaction.categoryId)
        XCTAssertNil(transaction.paymentMethod)
        XCTAssertNil(transaction.destinationAccountId)
        XCTAssertFalse(transaction.type.isExpense)
        XCTAssertFalse(transaction.isRecurring)
        let calculation = try XCTUnwrap(CardPaymentCalculation(card: card(), transactions: purchases + [transaction]))
        XCTAssertEqual(calculation.debt, 1500)
        XCTAssertEqual(calculation.registeredAvailable, 3500)
        XCTAssertThrowsError(try CardPaymentDraft(userId: "u1", card: card(), account: account(),
                                                 transactions: purchases + [transaction], availableText: "3500", date: date),
                             "After the listener updates, the same available credit must not create another payment")
        let before = MonthlySpending(transactions: purchases, categories: [], year: 2026, month: 12)
        let after = MonthlySpending(transactions: purchases + [transaction], categories: [], year: 2026, month: 12)
        XCTAssertEqual(after.total, before.total)
        XCTAssertEqual(after.transactionCount, before.transactionCount)
    }

    func testDraftRejectsUnavailableSelectionsUnsupportedCurrencyAndNoPayment() {
        let invalidSelections: [(String, CreditCard, Account, String)] = [
            ("", card(), account(), "3500"),
            ("u1", card(active: false), account(), "3500"),
            ("u1", card(currency: "USD"), account(), "3500"),
            ("u1", card(), account(active: false), "3500"),
            ("u1", card(), account(), "5001"),
            ("u1", card(), account(), "3000"),
            ("u1", card(), account(), "-1")
        ]
        for (userId, card, account, available) in invalidSelections {
            XCTAssertThrowsError(try CardPaymentDraft(userId: userId, card: card, account: account,
                                                     transactions: [purchase(2000)], availableText: available, date: Date()))
        }
    }

    func testFailureSurvivesRelaunchAndRetriesTheSameFrozenPayment() async throws {
        let suite = "CardPaymentTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let failing = CardPaymentViewModel(defaults: defaults, savePayment: { _ in throw URLError(.notConnectedToInternet) })
        failing.setSession("u1")
        await submit(failing)
        let original = try XCTUnwrap(failing.pending)
        XCTAssertNil(failing.receipt)
        XCTAssertNotNil(failing.errorMessage)
        XCTAssertFalse(failing.isSaving)
        var saves = 0
        let recovered = CardPaymentViewModel(defaults: defaults, savePayment: { draft in
            XCTAssertEqual(draft, original)
            saves += 1
        })
        recovered.setSession("u1")
        XCTAssertEqual(recovered.pending, original)
        await submit(recovered, availableText: "5000")
        XCTAssertEqual(saves, 0, "An unresolved payment cannot be replaced by another submission")
        await recovered.retry()
        XCTAssertEqual(recovered.receipt, original)
        XCTAssertNil(recovered.pending)
        XCTAssertNil(defaults.data(forKey: "cardPayment.pending.u1"))
        await recovered.retry()
        await submit(recovered)
        XCTAssertEqual(saves, 1)
    }

    func testDoubleTapAndSessionChangeDoNotDuplicateOrLeakConfirmation() async throws {
        let suite = "CardPaymentTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var continuation: CheckedContinuation<Void, Never>?
        var saves = 0
        let model = CardPaymentViewModel(defaults: defaults, savePayment: { _ in
            saves += 1
            await withCheckedContinuation { continuation = $0 }
        })
        model.setSession("u1")
        let task = Task { await self.submit(model) }
        while continuation == nil { await Task.yield() }
        await submit(model)
        XCTAssertEqual(saves, 1)
        model.setSession("u2")
        XCTAssertNil(model.pending)
        continuation?.resume()
        await task.value
        XCTAssertNil(model.receipt)
        model.setSession("u1")
        XCTAssertNotNil(model.pending, "The old session must be able to confirm its original ID")
    }

    func testDefinitiveServerRejectionAllowsCorrectingAccountOrCard() async throws {
        for rejection in [CardPaymentError.unavailableAccount, .unavailableCard] {
            let suite = "CardPaymentTests.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let model = CardPaymentViewModel(defaults: defaults, savePayment: { _ in throw rejection as NSError })
            model.setSession("u1")
            await submit(model)
            XCTAssertNil(model.pending)
            XCTAssertNil(model.receipt)
            XCTAssertEqual(model.errorMessage, rejection.localizedDescription)
            XCTAssertNil(defaults.data(forKey: "cardPayment.pending.u1"))
        }
    }

    private func submit(_ model: CardPaymentViewModel, availableText: String = "3500") async {
        await model.submit(card: card(), account: account(), transactions: [purchase(2000)],
                           availableText: availableText, date: Date())
    }

    private func card(limit: Double = 5000, active: Bool = true, currency: String = "PEN") -> CreditCard {
        CreditCard(id: "visa", data: ["name": "Visa", "bank": "Banco", "creditLimit": limit,
                                    "isActive": active, "currency": currency])!
    }

    private func account(active: Bool = true) -> Account {
        Account(id: "bank", data: ["name": "Cuenta banco", "isActive": active])!
    }

    private func purchase(_ amount: Double, type: TransactionType = .expense, cardId: String = "visa",
                          method: PaymentMethod = .credit, date: String = "2026-12-01") -> Transaction {
        Transaction(id: UUID().uuidString, type: type, amount: amount, date: date,
                    description: "Movimiento", categoryId: nil, accountId: nil,
                    destinationAccountId: nil, cardId: cardId, paymentMethod: method)
    }
}
