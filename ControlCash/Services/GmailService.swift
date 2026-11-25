import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions
import Foundation

struct GmailService: @unchecked Sendable {
    private let functions = Functions.functions(region: AppConfiguration.functionsRegion)
    private let firestore = Firestore.firestore()

    func connectionStatus() async throws -> GmailConnectionStatus {
        let response = try await call("getGmailConnectionStatus")
        return try GmailConnectionStatus(callableData: response)
    }

    func connect(serverAuthCode: String) async throws -> GmailConnectionStatus {
        let response = try await call("connectGmail", data: [
            "code": serverAuthCode,
            "platform": "ios"
        ])
        return try GmailConnectionStatus(callableData: response)
    }

    func disconnect() async throws {
        _ = try await call("disconnectGmail")
    }

    func preview(days: Int) async throws -> GmailExpenseImportResult {
        let response = try await call("importGmailExpenseTransactions", data: [
            "days": min(max(days, 1), 60),
            "maxResults": 100,
            "previewOnly": true
        ])
        return try GmailExpenseImportResult(callableData: response)
    }

    func importTransactions(days: Int, items: [(messageId: String, categoryId: String)]) async throws -> GmailExpenseImportResult {
        let response = try await call("importGmailExpenseTransactions", data: [
            "days": min(max(days, 1), 60),
            "maxResults": 100,
            "previewOnly": false,
            "items": items.map { [
                "gmailMessageId": $0.messageId,
                "categoryId": $0.categoryId
            ] }
        ])
        return try GmailExpenseImportResult(callableData: response)
    }

    func emailBody(messageId: String) async throws -> GmailEmailBody {
        let response = try await call("getGmailEmailHtml", data: ["messageId": messageId])
        return try GmailEmailBody(callableData: response)
    }

    func listFilterRules() async throws -> [GmailFilterRule] {
        let snapshot = try await userCollection("gmailFilterRules").getDocuments()
        return snapshot.documents
            .map { GmailFilterRule(id: $0.documentID, data: $0.data()) }
            .sorted { $0.priority == $1.priority ? $0.id < $1.id : $0.priority < $1.priority }
    }

    func saveFilterRule(_ rule: GmailFilterRule) async throws {
        let collection = try userCollection("gmailFilterRules")
        let document = rule.id.isEmpty ? collection.document() : collection.document(rule.id)
        var data = rule.firestoreData
        data["updatedAt"] = FieldValue.serverTimestamp()
        if rule.id.isEmpty { data["createdAt"] = FieldValue.serverTimestamp() }
        try await document.setData(data, merge: true)
    }

    func deleteFilterRule(id: String) async throws {
        try await userCollection("gmailFilterRules").document(id).delete()
    }

    func reorderFilterRules(_ rules: [GmailFilterRule]) async throws {
        let collection = try userCollection("gmailFilterRules")
        let batch = firestore.batch()
        for (index, rule) in rules.enumerated() {
            batch.updateData([
                "priority": (index + 1) * 10,
                "updatedAt": FieldValue.serverTimestamp()
            ], forDocument: collection.document(rule.id))
        }
        try await batch.commit()
    }

    func listCategoryRules() async throws -> [GmailCategoryRule] {
        let snapshot = try await userCollection("gmailCategoryRules").getDocuments()
        return snapshot.documents
            .map { GmailCategoryRule(id: $0.documentID, data: $0.data()) }
            .sorted { $0.priority == $1.priority ? $0.id < $1.id : $0.priority < $1.priority }
    }

    func saveCategoryRule(_ rule: GmailCategoryRule) async throws {
        let collection = try userCollection("gmailCategoryRules")
        let document = rule.id.isEmpty ? collection.document() : collection.document(rule.id)
        var data = rule.firestoreData
        data["updatedAt"] = FieldValue.serverTimestamp()
        if rule.id.isEmpty { data["createdAt"] = FieldValue.serverTimestamp() }
        try await document.setData(data, merge: true)
    }

    func deleteCategoryRule(id: String) async throws {
        try await userCollection("gmailCategoryRules").document(id).delete()
    }

    private func call(_ name: String, data: [String: Any] = [:]) async throws -> Any {
        do {
            return try await functions.httpsCallable(name).call(data).data
        } catch {
            throw GmailServiceError.message(error.localizedDescription)
        }
    }

    private func userCollection(_ name: String) throws -> CollectionReference {
        guard let uid = Auth.auth().currentUser?.uid else {
            throw GmailServiceError.message("Inicia sesión para administrar Gmail.")
        }
        return firestore.collection("users").document(uid).collection(name)
    }
}
