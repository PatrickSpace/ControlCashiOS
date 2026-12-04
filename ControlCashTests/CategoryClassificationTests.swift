import XCTest
@testable import ControlCash

@MainActor
final class CategoryClassificationTests: XCTestCase {
    func testDecodesGmailAndCurrentClassificationSources() {
        for (stored, expected) in [("ai", CategoryClassificationSource.ai), ("rule", .rule), ("user", .manual), ("manual", .manual)] {
            XCTAssertEqual(record(["gmailCategorySource": stored]).classificationSource, expected)
        }
        XCTAssertEqual(record(["source": "ios_widget"]).classificationSource, .manual)
        XCTAssertEqual(record(["gmailCategorySource": "ai", "gmailCategoryReviewed": true]).classificationSource, .unknown)
        XCTAssertEqual(record(["categorySource": "ai", "gmailCategorySource": "ai", "gmailCategoryReviewed": true]).classificationSource, .ai)
        XCTAssertEqual(record(["source": "gmail", "description": "NETFLIX"]).classificationSource, .unknown)
        XCTAssertEqual(record(["categorySource": "manual", "gmailCategorySource": "ai"]).classificationSource, .manual)
    }

    func testDisplaysRuleNameAndAIConfidenceOnlyForCurrentClassification() {
        XCTAssertEqual(record(["gmailCategorySource": "rule", "gmailCategoryRuleName": "Restaurante"]).classificationLabel,
                       "Regla por nombre: Restaurante")
        XCTAssertEqual(record(["gmailCategorySource": "ai", "gmailCategoryConfidence": "low"]).classificationLabel,
                       "IA · confianza baja")
        XCTAssertEqual(record(["categorySource": "manual", "gmailCategorySource": "rule", "gmailCategoryRuleName": "Restaurante"]).classificationLabel,
                       "Manual")
        XCTAssertEqual(record(["categoryId": "", "gmailCategorySource": "ai"]).classificationSource, .uncategorized)
        XCTAssertEqual(record(["type": "transfer"]).classificationSource, .notApplicable)
        XCTAssertEqual(record(["type": "card_payment"]).classificationSource, .notApplicable)
    }

    func testManualCorrectionPersistsNewOriginAndPreservesOriginalGmailMetadata() {
        var transaction = record(["gmailCategorySource": "ai", "gmailCategoryConfidence": "low"])
        transaction.setCategoryManually("transport")
        XCTAssertEqual(transaction.classificationSource, .manual)
        XCTAssertEqual(transaction.gmailCategorySource, "ai")
        XCTAssertEqual(transaction.gmailCategoryConfidence, "low")
        XCTAssertTrue(transaction.gmailCategoryReviewed)
        XCTAssertFalse(transaction.hasLowCategoryConfidence)
        let data = transaction.firestoreData(isNew: false)
        XCTAssertEqual(data["categorySource"] as? String, "manual")
        XCTAssertNil(data["gmailCategorySource"])
    }

    func testUnchangedCategoryAndReviewPreserveAutomaticOrigin() {
        var transaction = record(["gmailCategorySource": "ai", "gmailCategoryConfidence": "low"])
        transaction.amount = 100
        transaction.setCategoryManually("food")
        XCTAssertEqual(transaction.classificationSource, .ai)
        transaction.gmailCategoryReviewed = true
        XCTAssertEqual(transaction.classificationSource, .ai)
        XCTAssertFalse(transaction.hasLowCategoryConfidence)
    }

    func testNewManualTransactionsAndRemovingCategory() {
        var transaction = record([:])
        transaction.setCategoryManually("food", isNew: true)
        XCTAssertEqual(transaction.classificationSource, .manual)
        transaction.setCategoryManually(nil)
        XCTAssertEqual(transaction.classificationSource, .uncategorized)
        transaction.setCategoryManually("food")
        XCTAssertEqual(transaction.classificationSource, .manual)
    }

    private func record(_ changes: [String: Any]) -> ControlCash.Transaction {
        var data: [String: Any] = ["type": "expense", "amount": 25, "date": "2026-12-04", "categoryId": "food"]
        data.merge(changes) { _, next in next }
        return ControlCash.Transaction(id: "transaction", data: data)!
    }
}
