import Foundation

enum GmailPreviewFilter: String, CaseIterable, Identifiable {
    case all
    case uncategorized
    case lowAIConfidence

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "Todos"
        case .uncategorized: return "Sin categoría"
        case .lowAIConfidence: return "Confianza baja (IA)"
        }
    }

    func matches(_ preview: GmailExpensePreview, categorySelections: [String: String],
                 activeCategoryIds: Set<String>) -> Bool {
        guard self != .all else { return true }
        guard preview.transaction != nil, preview.status != "duplicate", preview.status != "imported" else { return false }

        switch self {
        case .all: return true
        case .uncategorized:
            let categoryId = categorySelections[preview.id] ?? preview.category?.id ?? ""
            return !activeCategoryIds.contains(categoryId)
        case .lowAIConfidence:
            // Category confidence is separate from the bank parser's confidence.
            return preview.category?.source.lowercased() == "ai" && preview.category?.confidence.lowercased() == "low"
        }
    }
}
