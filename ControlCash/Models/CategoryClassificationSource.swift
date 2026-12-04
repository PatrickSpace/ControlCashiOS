import SwiftUI

enum CategoryClassificationSource: String, CaseIterable, Identifiable {
    case ai, manual, rule, unknown, uncategorized, notApplicable
    var id: String { rawValue }
    var label: String {
        switch self {
        case .ai: return "IA"
        case .manual: return "Manual"
        case .rule: return "Regla por nombre"
        case .unknown: return "Sin información"
        case .uncategorized: return "Sin categoría"
        case .notApplicable: return "No aplica"
        }
    }
    var icon: String {
        switch self {
        case .ai: return "sparkles"
        case .manual: return "hand.draw"
        case .rule: return "text.magnifyingglass"
        case .unknown: return "questionmark.circle"
        case .uncategorized: return "tag.slash"
        case .notApplicable: return "minus.circle"
        }
    }
    var tint: Color {
        switch self {
        case .ai: return Color(red: 0.83, green: 0.70, blue: 1)
        case .manual: return .controlSuccess
        case .rule: return .controlAccent
        case .uncategorized: return .controlWarning
        case .unknown, .notApplicable: return .white.opacity(0.7)
        }
    }

    static func stored(_ value: String) -> Self {
        switch value.lowercased() {
        case "ai": return .ai
        case "user", "manual": return .manual
        case "rule": return .rule
        default: return .unknown
        }
    }
}

extension Transaction {
    var classificationSource: CategoryClassificationSource {
        guard type == .income || type.isExpense else { return .notApplicable }
        guard categoryId?.nilIfEmpty != nil else { return .uncategorized }
        if let categorySource { return categorySource }
        let legacy = gmailCategorySource.map(CategoryClassificationSource.stored) ?? .unknown
        // Older reviews did not record whether the category was changed or only confirmed.
        if gmailCategoryReviewed && [.ai, .rule].contains(legacy) { return .unknown }
        return legacy
    }

    var classificationLabel: String {
        if classificationSource == .rule, let name = gmailCategoryRuleName?.nilIfEmpty {
            return "Regla por nombre: \(name)"
        }
        if classificationSource == .ai, let confidence = gmailCategoryConfidence,
           let label = ["high": "alta", "medium": "media", "low": "baja"][confidence.lowercased()] {
            return "IA · confianza \(label)"
        }
        return classificationSource.label
    }

    mutating func setCategoryManually(_ selectedId: String?, isNew: Bool = false) {
        let nextId = selectedId?.nilIfEmpty
        let changed = categoryId?.nilIfEmpty != nextId
        categoryId = nextId
        if nextId == nil {
            categorySource = nil
        } else if isNew || changed {
            categorySource = .manual
            gmailCategoryReviewed = true
        } else if categorySource == nil && !gmailCategoryReviewed {
            categorySource = gmailCategorySource.map(CategoryClassificationSource.stored)
        }
    }
}
