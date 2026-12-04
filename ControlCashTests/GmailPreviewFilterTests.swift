import XCTest
@testable import ControlCash

@MainActor
final class GmailPreviewFilterTests: XCTestCase {
    private let activeCategories: Set<String> = ["food"]

    func testMissingCategoryIncludesUnassignedAndUnavailableCategories() {
        XCTAssertTrue(matches(.uncategorized, preview()))
        XCTAssertTrue(matches(.uncategorized, preview(categoryId: "deleted")))
        XCTAssertFalse(matches(.uncategorized, preview(categoryId: "food")))
    }

    func testMissingCategoryFollowsCurrentSelectionIncludingClearingIt() {
        let original = preview(categoryId: "food")
        XCTAssertTrue(matches(.uncategorized, original, selections: ["email": ""]))
        XCTAssertTrue(matches(.uncategorized, original, selections: ["email": "deleted"]))
        XCTAssertFalse(matches(.uncategorized, preview(), selections: ["email": "food"]))
    }

    func testLowConfidenceRequiresAnExplicitLowAISuggestion() {
        XCTAssertTrue(matches(.lowAIConfidence, preview(categoryId: "food", source: "ai", confidence: "low")))
        for source in ["rule", "manual", "unknown"] {
            XCTAssertFalse(matches(.lowAIConfidence, preview(categoryId: "food", source: source, confidence: "low")))
        }
        for confidence in ["high", "medium", "unknown"] {
            XCTAssertFalse(matches(.lowAIConfidence, preview(categoryId: "food", source: "ai", confidence: confidence)))
        }
        XCTAssertFalse(matches(.lowAIConfidence, preview()))
    }

    func testFilteredListsExcludeAlreadyProcessedEmailsAndUnreadableTransactions() {
        for status in ["duplicate", "imported"] {
            XCTAssertFalse(matches(.uncategorized, preview(status: status)))
            XCTAssertFalse(matches(.lowAIConfidence, preview(categoryId: "food", source: "ai", confidence: "low", status: status)))
            XCTAssertTrue(matches(.all, preview(status: status)))
        }
        XCTAssertFalse(matches(.uncategorized, preview(hasTransaction: false)))
        XCTAssertTrue(matches(.all, preview(hasTransaction: false)))
    }

    func testFilterKeepsOriginalAIConfidenceAndDoesNotChangeSelections() {
        let suggestion = preview(categoryId: "food", source: "ai", confidence: "low")
        let selections = ["email": "food"]
        XCTAssertTrue(matches(.lowAIConfidence, suggestion, selections: selections))
        XCTAssertFalse(matches(.uncategorized, suggestion, selections: selections))
        XCTAssertTrue(matches(.all, suggestion, selections: selections))
        XCTAssertEqual(selections, ["email": "food"])
        XCTAssertEqual(suggestion.category?.confidence, "low")
    }

    private func matches(_ filter: GmailPreviewFilter, _ preview: GmailExpensePreview,
                         selections: [String: String] = [:]) -> Bool {
        filter.matches(preview, categorySelections: selections, activeCategoryIds: activeCategories)
    }

    private func preview(categoryId: String? = nil, source: String = "unknown", confidence: String = "unknown",
                         status: String = "ready", hasTransaction: Bool = true) -> GmailExpensePreview {
        var data: [String: Any] = ["id": "email", "status": status, "parser": ["confidence": "low"]]
        if hasTransaction { data["transaction"] = ["amount": 10, "date": "2026-12-04"] }
        if let categoryId {
            data["category"] = ["id": categoryId, "name": "Comida", "source": source, "confidence": confidence]
        }
        return GmailExpensePreview(data: data)!
    }
}
