import Foundation

struct GmailConnectionStatus: Equatable {
    let connected: Bool
    let email: String?
    let requiresReauthorization: Bool

    init(connected: Bool, email: String?, requiresReauthorization: Bool) {
        self.connected = connected
        self.email = email
        self.requiresReauthorization = requiresReauthorization
    }

    nonisolated init(callableData: Any) throws {
        guard let data = callableData as? [String: Any] else {
            throw GmailServiceError.invalidResponse
        }
        connected = data["connected"] as? Bool ?? false
        email = data["email"] as? String
        requiresReauthorization = data["requiresReauthorization"] as? Bool ?? false
    }
}

struct GmailExpenseImportResult {
    let scanned: Int
    let matched: Int
    let processed: Int
    let ready: Int
    let imported: Int
    let duplicates: Int
    let skipped: Int
    let missingAssociation: Int
    let categoryReviews: Int
    let categoryFailures: Int
    let unsupported: Int
    let failed: Int
    let previewOnly: Bool
    let truncated: Bool
    let remaining: Int
    let previews: [GmailExpensePreview]

    init(callableData: Any) throws {
        guard let data = callableData as? [String: Any] else {
            throw GmailServiceError.invalidResponse
        }

        scanned = data.integer("scanned")
        matched = data.integer("matched")
        processed = data.integer("processed")
        ready = data.integer("ready")
        imported = data.integer("imported")
        duplicates = data.integer("duplicates")
        skipped = data.integer("skipped")
        missingAssociation = data.integer("missingAssociation")
        categoryReviews = data.integer("categoryReviews")
        categoryFailures = data.integer("categoryFailures")
        unsupported = data.integer("unsupported")
        failed = data.integer("failed")
        previewOnly = data["previewOnly"] as? Bool ?? false
        truncated = data["truncated"] as? Bool ?? false
        remaining = data.integer("remaining")
        previews = (data["previews"] as? [[String: Any]] ?? []).compactMap(GmailExpensePreview.init)
    }
}

struct GmailExpensePreview: Identifiable {
    let id: String
    let from: String
    let subject: String
    let receivedAt: Date?
    let status: String
    let transaction: GmailTransactionDraft?
    let category: GmailCategoryAssignment?
    let association: GmailAssociation?
    let matchedRule: GmailMatchedRule?

    nonisolated init?(data: [String: Any]) {
        guard let id = data["id"] as? String else { return nil }
        self.id = id
        from = data["from"] as? String ?? "Remitente desconocido"
        subject = data["subject"] as? String ?? "Sin asunto"
        receivedAt = (data["receivedAt"] as? String).flatMap(ISO8601DateFormatter().date)
        status = data["status"] as? String ?? "unsupported"
        transaction = (data["transaction"] as? [String: Any]).flatMap(GmailTransactionDraft.init)
        category = (data["category"] as? [String: Any]).flatMap(GmailCategoryAssignment.init)
        association = (data["association"] as? [String: Any]).flatMap(GmailAssociation.init)
        matchedRule = (data["matchedRule"] as? [String: Any]).flatMap(GmailMatchedRule.init)
    }

    var canChooseCategory: Bool {
        transaction != nil && association != nil && status != "duplicate" && status != "imported"
    }
}

struct GmailTransactionDraft {
    let amount: Double
    let currency: String
    let date: String
    let time: String?
    let merchant: String?
    let description: String
    let bank: String?
    let cardLastFour: String?
    let bankOperationId: String?

    nonisolated init?(data: [String: Any]) {
        guard let amount = data.double("amount"), let date = data["date"] as? String else {
            return nil
        }
        self.amount = amount
        currency = data["currency"] as? String ?? "PEN"
        self.date = date
        time = data["time"] as? String
        merchant = data["merchant"] as? String
        description = data["description"] as? String ?? merchant ?? "Gasto desde Gmail"
        bank = data["bank"] as? String
        cardLastFour = data["cardLastFour"] as? String
        bankOperationId = data["bankOperationId"] as? String
    }
}

struct GmailCategoryAssignment {
    let id: String
    let name: String
    let source: String
    let confidence: String
    let reason: String?

    nonisolated init?(data: [String: Any]) {
        guard let id = data["id"] as? String, let name = data["name"] as? String else {
            return nil
        }
        self.id = id
        self.name = name
        source = data["source"] as? String ?? "unknown"
        confidence = data["confidence"] as? String ?? "unknown"
        reason = data["reason"] as? String
    }
}

struct GmailAssociation {
    let accountId: String?
    let cardId: String?
    let paymentMethod: String

    nonisolated init?(data: [String: Any]) {
        guard let paymentMethod = data["paymentMethod"] as? String else { return nil }
        accountId = data["accountId"] as? String
        cardId = data["cardId"] as? String
        self.paymentMethod = paymentMethod
    }
}

struct GmailMatchedRule {
    let id: String
    let name: String
    let associationType: String?
    let associationId: String?
    let associationValid: Bool

    nonisolated init?(data: [String: Any]) {
        guard let id = data["id"] as? String, let name = data["name"] as? String else {
            return nil
        }
        self.id = id
        self.name = name
        associationType = data["associationType"] as? String
        associationId = data["associationId"] as? String
        associationValid = data["associationValid"] as? Bool ?? false
    }
}

struct GmailEmailBody {
    let html: String
    let truncated: Bool

    init(callableData: Any) throws {
        guard let data = callableData as? [String: Any], let html = data["html"] as? String else {
            throw GmailServiceError.invalidResponse
        }
        self.html = html
        truncated = data["truncated"] as? Bool ?? false
    }
}

struct GmailFilterRule: Identifiable {
    var id: String
    var name: String
    var bank: String
    var enabled: Bool
    var priority: Int
    var senderEmails: [String]
    var senderDomains: [String]
    var useExactSubject: Bool
    var exactSubject: String
    var subjectIncludesAny: [String]
    var subjectExcludesAny: [String]
    var associationType: String?
    var associationId: String?

    static var empty: GmailFilterRule {
        GmailFilterRule(
            id: "",
            name: "",
            bank: "",
            enabled: true,
            priority: 10,
            senderEmails: [],
            senderDomains: [],
            useExactSubject: false,
            exactSubject: "",
            subjectIncludesAny: [],
            subjectExcludesAny: [],
            associationType: nil,
            associationId: nil
        )
    }

    init(id: String, data: [String: Any]) {
        self.id = id
        name = data["name"] as? String ?? "Regla"
        bank = data["bank"] as? String ?? ""
        enabled = data["enabled"] as? Bool ?? true
        priority = data.integer("priority", fallback: 999_999)
        senderEmails = data["senderEmails"] as? [String] ?? []
        senderDomains = data["senderDomains"] as? [String] ?? []
        useExactSubject = data["useExactSubject"] as? Bool ?? false
        exactSubject = data["exactSubject"] as? String ?? ""
        subjectIncludesAny = data["subjectIncludesAny"] as? [String] ?? []
        subjectExcludesAny = data["subjectExcludesAny"] as? [String] ?? []
        associationType = data["associationType"] as? String
        associationId = data["associationId"] as? String
    }

    init(
        id: String,
        name: String,
        bank: String,
        enabled: Bool,
        priority: Int,
        senderEmails: [String],
        senderDomains: [String],
        useExactSubject: Bool,
        exactSubject: String,
        subjectIncludesAny: [String],
        subjectExcludesAny: [String],
        associationType: String?,
        associationId: String?
    ) {
        self.id = id
        self.name = name
        self.bank = bank
        self.enabled = enabled
        self.priority = priority
        self.senderEmails = senderEmails
        self.senderDomains = senderDomains
        self.useExactSubject = useExactSubject
        self.exactSubject = exactSubject
        self.subjectIncludesAny = subjectIncludesAny
        self.subjectExcludesAny = subjectExcludesAny
        self.associationType = associationType
        self.associationId = associationId
    }

    var firestoreData: [String: Any] {
        [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines),
            "bank": bank.trimmingCharacters(in: .whitespacesAndNewlines),
            "enabled": enabled,
            "priority": priority,
            "senderEmails": senderEmails,
            "senderDomains": senderDomains,
            "useExactSubject": useExactSubject,
            "exactSubject": useExactSubject ? exactSubject : NSNull(),
            "subjectIncludesAny": useExactSubject ? [] : subjectIncludesAny,
            "subjectExcludesAny": useExactSubject ? [] : subjectExcludesAny,
            "associationType": associationType ?? NSNull(),
            "associationId": associationId ?? NSNull(),
            "source": "user",
            "version": 1
        ]
    }
}

struct GmailCategoryRule: Identifiable {
    var id: String
    var name: String
    var matchText: String
    var categoryId: String
    var priority: Int
    var isActive: Bool

    static var empty: GmailCategoryRule {
        GmailCategoryRule(id: "", name: "", matchText: "", categoryId: "", priority: 100, isActive: true)
    }

    init(id: String, data: [String: Any]) {
        self.id = id
        name = data["name"] as? String ?? "Regla"
        matchText = data["matchText"] as? String ?? ""
        categoryId = data["categoryId"] as? String ?? ""
        priority = data.integer("priority", fallback: 999_999)
        isActive = data["isActive"] as? Bool ?? true
    }

    init(id: String, name: String, matchText: String, categoryId: String, priority: Int, isActive: Bool) {
        self.id = id
        self.name = name
        self.matchText = matchText
        self.categoryId = categoryId
        self.priority = priority
        self.isActive = isActive
    }

    var firestoreData: [String: Any] {
        [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines),
            "matchText": matchText.trimmingCharacters(in: .whitespacesAndNewlines),
            "categoryId": categoryId,
            "priority": priority,
            "isActive": isActive,
            "source": "user",
            "version": 1
        ]
    }
}

enum GmailServiceError: LocalizedError {
    case invalidResponse
    case message(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "La respuesta de Gmail no tiene el formato esperado."
        case .message(let message):
            return message
        }
    }
}

private extension Dictionary where Key == String, Value == Any {
    nonisolated func integer(_ key: String, fallback: Int = 0) -> Int {
        if let value = self[key] as? Int { return value }
        if let value = self[key] as? NSNumber { return value.intValue }
        return fallback
    }

    nonisolated func double(_ key: String) -> Double? {
        if let value = self[key] as? Double { return value }
        if let value = self[key] as? NSNumber { return value.doubleValue }
        return nil
    }
}
