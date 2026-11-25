import XCTest
@testable import ControlCash

@MainActor
final class QuickPaymentTests: XCTestCase {
    func testAmountValidationDoesNotGuessOrSilentlyRound() {
        for input in ["0", "-1", "NaN", "inf", "1e3", "1.234", "1,234.56", "", "  ", "1000000000", "1.2.3"] {
            XCTAssertNil(QuickPaymentDraft.parseAmount(input), input)
        }
        XCTAssertEqual(QuickPaymentDraft.parseAmount(" 12,50 "), 12.5)
        XCTAssertEqual(QuickPaymentDraft.parseAmount("0.01"), 0.01)
        XCTAssertEqual(QuickPaymentDraft.parseAmount("125"), 125)
    }

    func testLocalDateAndDescriptionValidation() throws {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-09-13T02:30:00Z"))
        let draft = try QuickPaymentDraft(userId: "u1", cardId: "c1", cardName: "Visa", currency: "PEN",
                                         categoryId: "food", categoryName: "Comida",
                                         amountText: "10", description: " Café ", now: date,
                                         timeZone: try XCTUnwrap(TimeZone(identifier: "America/Lima")))
        XCTAssertEqual(draft.date, "2026-09-12")
        XCTAssertEqual(draft.description, "Café")
        for description in [" \n ", String(repeating: "a", count: 181)] {
            XCTAssertThrowsError(try QuickPaymentDraft(userId: "u1", cardId: "c1", cardName: "Visa", currency: "PEN",
                                         categoryId: "food", categoryName: "Comida",
                                                     amountText: "10", description: description))
        }
    }

    func testRouteOnlyAcceptsExpectedDestination() throws {
        XCTAssertTrue(QuickPaymentRoute.matches(QuickPaymentRoute.url))
        for url in ["https://quick-payment", "controlcash://other", "controlcash://quick-payment/delete",
                    "controlcash://quick-payment?amount=100", "controlcash://user@quick-payment"] {
            XCTAssertFalse(QuickPaymentRoute.matches(try XCTUnwrap(URL(string: url))))
        }
    }

    func testFailurePersistsRequestAndRelaunchRetriesSameIDBeforeNotification() async throws {
        let suite = "QuickPaymentTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var calls: [String] = []
        let failing = QuickPaymentViewModel(defaults: defaults, savePayment: { draft in
            calls.append("failed:\(draft.id)")
            throw URLError(.notConnectedToInternet)
        }, notify: { _ in XCTFail("A failed write must not notify"); return nil })
        failing.setSession("u1")
        failing.selectDefaultCard("c1")
        await failing.submit(amountText: "15,50", description: "Taxi", card: card(), category: category())
        let original = try XCTUnwrap(failing.pending)
        XCTAssertEqual(original.categoryId, "food")
        XCTAssertEqual(original.categoryName, "Comida")
        XCTAssertNil(failing.receipt)
        XCTAssertFalse(failing.isSaving)

        let recovered = QuickPaymentViewModel(defaults: defaults, savePayment: { draft in
            XCTAssertEqual(draft, original)
            calls.append("saved:\(draft.id)")
        }, notify: { draft in
            XCTAssertEqual(calls.last, "saved:\(draft.id)")
            calls.append("notified:\(draft.id)")
            return "Notifications denied"
        })
        recovered.setSession("u1")
        XCTAssertEqual(recovered.defaultCardId, "c1")
        XCTAssertEqual(recovered.pending, original)
        await recovered.retry()
        XCTAssertEqual(recovered.receipt, original)
        XCTAssertNil(recovered.pending)
        XCTAssertEqual(recovered.notificationMessage, "Notifications denied")
        await recovered.retry()
        XCTAssertEqual(calls.count, 3)
        XCTAssertNil(defaults.data(forKey: "quickPayment.pending.u1"))
    }

    func testDoubleTapAndSessionChangeCannotLeakConfirmation() async throws {
        let suite = "QuickPaymentTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var continuation: CheckedContinuation<Void, Never>?
        var saves = 0
        var notifications = 0
        let model = QuickPaymentViewModel(defaults: defaults, savePayment: { _ in
            saves += 1
            await withCheckedContinuation { continuation = $0 }
        }, notify: { _ in notifications += 1; return nil })
        model.setSession("u1")
        model.selectDefaultCard("c1")
        let first = Task { await model.submit(amountText: "20", description: "Compra", card: card(), category: category()) }
        while continuation == nil { await Task.yield() }
        await model.submit(amountText: "20", description: "Compra", card: card(), category: category())
        XCTAssertEqual(saves, 1)
        model.setSession("u2")
        XCTAssertEqual(model.defaultCardId, "")
        XCTAssertNil(model.pending)
        continuation?.resume()
        await first.value
        XCTAssertEqual(notifications, 0)
        XCTAssertNil(model.receipt)
        model.setSession("u1")
        XCTAssertNotNil(model.pending)
        XCTAssertEqual(model.defaultCardId, "c1")
    }

    func testInactiveCardCannotSave() async throws {
        let suite = "QuickPaymentTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = QuickPaymentViewModel(defaults: defaults, savePayment: { _ in XCTFail("Inactive card saved") },
                                          notify: { _ in XCTFail("Inactive card notified"); return nil })
        model.setSession("u1")
        model.selectDefaultCard("c1")
        await model.submit(amountText: "10", description: "Compra", card: card(active: false), category: category())
        XCTAssertNil(model.pending)
        XCTAssertNotNil(model.errorMessage)
    }

    func testServerRejectingDeletedCardAllowsChoosingAnotherCard() async throws {
        let suite = "QuickPaymentTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = QuickPaymentViewModel(defaults: defaults, savePayment: { _ in
            throw QuickPaymentError.unavailableCard as NSError
        }, notify: { _ in XCTFail("Rejected payment notified"); return nil })
        model.setSession("u1")
        model.selectDefaultCard("c1")
        await model.submit(amountText: "10", description: "Compra", card: card(), category: category())
        XCTAssertNil(model.pending)
        XCTAssertNil(model.receipt)
        XCTAssertEqual(model.defaultCardId, "")
        XCTAssertNotNil(model.errorMessage)
        XCTAssertNil(defaults.data(forKey: "quickPayment.pending.u1"))
    }

    func testCategoryMustBeAnActiveExpense() async throws {
        let suite = "QuickPaymentTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = QuickPaymentViewModel(defaults: defaults, savePayment: { _ in
            XCTFail("Invalid category saved")
        }, notify: { _ in XCTFail("Invalid category notified"); return nil })
        model.setSession("u1")
        model.selectDefaultCard("c1")
        for category in [nil, category(active: false), category(type: "income")] {
            await model.submit(amountText: "10", description: "Compra", card: card(), category: category)
            XCTAssertNil(model.pending)
            XCTAssertNil(model.receipt)
            XCTAssertNotNil(model.errorMessage)
        }
    }

    func testRejectedCategoryAllowsReselectionWithoutResettingCard() async throws {
        let suite = "QuickPaymentTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var reject = true
        let model = QuickPaymentViewModel(defaults: defaults, savePayment: { draft in
            if reject { throw QuickPaymentError.unavailableCategory as NSError }
            XCTAssertEqual(draft.categoryId, "transport")
        }, notify: { _ in nil })
        model.setSession("u1")
        model.selectDefaultCard("c1")
        await model.submit(amountText: "10", description: "Compra", card: card(), category: category())
        XCTAssertNil(model.pending)
        XCTAssertNil(model.receipt)
        XCTAssertEqual(model.defaultCardId, "c1")
        XCTAssertNotNil(model.errorMessage)
        XCTAssertNil(defaults.data(forKey: "quickPayment.pending.u1"))
        reject = false
        let replacement = Category(id: "transport", data: ["name": "Transporte", "type": "expense", "isActive": true])
        await model.submit(amountText: "10", description: "Compra", card: card(), category: replacement)
        XCTAssertEqual(model.receipt?.categoryId, "transport")
    }

    func testLegacyPendingPaymentWithoutCategoryRecoversOriginalID() async throws {
        let suite = "QuickPaymentTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let legacy: [String: Any] = [
            "id": "legacy-payment", "userId": "u1", "cardId": "c1", "cardName": "Visa",
            "currency": "PEN", "amount": 25.5, "description": "Compra anterior", "date": "2026-09-12"
        ]
        defaults.set(try JSONSerialization.data(withJSONObject: legacy), forKey: "quickPayment.pending.u1")
        let model = QuickPaymentViewModel(defaults: defaults, savePayment: { draft in
            XCTAssertEqual(draft.id, "legacy-payment")
            XCTAssertNil(draft.categoryId)
        }, notify: { _ in nil })
        model.setSession("u1")
        XCTAssertEqual(model.pending?.id, "legacy-payment")
        await model.retry()
        XCTAssertEqual(model.receipt?.id, "legacy-payment")
        XCTAssertNil(model.receipt?.categoryName)
        XCTAssertNil(model.pending)
    }

    private func category(active: Bool = true, type: String = "expense") -> ControlCash.Category {
        Category(id: "food", data: ["name": "Comida", "isActive": active, "type": type])!
    }

    private func card(active: Bool = true) -> CreditCard {
        CreditCard(id: "c1", data: ["name": "Visa", "isActive": active, "currency": "PEN"])!
    }
}
