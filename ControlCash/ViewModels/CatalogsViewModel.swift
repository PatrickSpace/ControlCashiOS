import SwiftUI
import Combine
import FirebaseFirestore

@MainActor
final class CatalogsViewModel: ObservableObject {
    @Published var accounts: [Account] = []
    @Published var cards: [CreditCard] = []
    @Published var categories: [Category] = []
    @Published var budgets: [Budget] = []
    @Published var errorMessage: String?
    @Published private(set) var isLoaded = false
    @Published private(set) var areCardsLoaded = false
    @Published private(set) var areCategoriesLoaded = false

    private var listeners: [ListenerRegistration] = []
    private var userId: String?

    func startListening(userId: String) {
        guard self.userId != userId else { return }

        stopListening()
        self.userId = userId
        errorMessage = nil
        isLoaded = false
        loadedCatalogSnapshots = 0

        let userDocument = Firestore.firestore().collection("users").document(userId)

        listeners = [
            userDocument.collection("accounts").addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }

                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }

                    self.accounts = snapshot?.documents
                        .compactMap { Account(id: $0.documentID, data: $0.data()) }
                        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } ?? []
                    self.markLoaded()
                }
            },
            userDocument.collection("cards").addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor [weak self] in
                    guard let self, self.userId == userId else { return }

                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }

                    self.cards = snapshot?.documents
                        .compactMap { CreditCard(id: $0.documentID, data: $0.data()) }
                        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } ?? []
                    self.areCardsLoaded = true
                    self.markLoaded()
                }
            },
            userDocument.collection("categories").addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor [weak self] in
                    guard let self, self.userId == userId else { return }

                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }

                    self.categories = snapshot?.documents
                        .compactMap { Category(id: $0.documentID, data: $0.data()) }
                        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } ?? []
                    self.areCategoriesLoaded = true
                    self.markLoaded()
                }
            },
            userDocument.collection("budgets").addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }

                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }

                    self.budgets = snapshot?.documents
                        .compactMap { Budget(id: $0.documentID, data: $0.data()) }
                        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } ?? []
                }
            }
        ]
    }

    func stopListening() {
        listeners.forEach { $0.remove() }
        listeners = []
        userId = nil
        accounts = []
        cards = []
        areCardsLoaded = false
        categories = []
        areCategoriesLoaded = false
        budgets = []
        isLoaded = false
        loadedCatalogSnapshots = 0
    }

    private var loadedCatalogSnapshots = 0

    func saveAccount(
        id: String?,
        name: String,
        type: AccountType,
        classification: AccountClassification,
        cardId: String?,
        isActive: Bool
    ) async throws {
        var data: [String: Any] = [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines),
            "type": type.rawValue,
            "classification": classification.rawValue,
            "isActive": isActive
        ]

        if type == .credit, let cardId, !cardId.isEmpty {
            data["cardId"] = cardId
        } else {
            data["cardId"] = FieldValue.delete()
        }

        try await saveDocument(collection: "accounts", id: id, data: data)
    }

    func saveCard(
        id: String?,
        name: String,
        bank: String,
        creditLimit: Double,
        billingDay: Int,
        paymentDueDay: Int,
        lastFour: String?,
        currency: String,
        isActive: Bool
    ) async throws {
        var data: [String: Any] = [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines),
            "bank": bank.trimmingCharacters(in: .whitespacesAndNewlines),
            "creditLimit": creditLimit,
            "billingDay": billingDay,
            "paymentDueDay": paymentDueDay,
            "currency": currency,
            "isActive": isActive
        ]

        if let lastFour, !lastFour.isEmpty {
            data["lastFour"] = lastFour
        } else {
            data["lastFour"] = FieldValue.delete()
        }

        try await saveDocument(collection: "cards", id: id, data: data)
    }

    func saveCategory(
        id: String?,
        name: String,
        type: CategoryType,
        isActive: Bool
    ) async throws {
        try await saveDocument(collection: "categories", id: id, data: [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines),
            "type": type.rawValue,
            "isActive": isActive
        ])
    }

    func saveBudget(
        id: String?,
        name: String,
        categoryId: String,
        limitAmount: Double,
        isActive: Bool
    ) async throws {
        let now = Date()
        try await saveDocument(collection: "budgets", id: id, data: [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines),
            "categoryId": categoryId,
            "period": "monthly",
            "limitAmount": limitAmount,
            "month": Calendar.current.component(.month, from: now),
            "year": Calendar.current.component(.year, from: now),
            "isActive": isActive
        ])
    }

    func deleteAccount(id: String) async throws {
        try await deleteDocument(collection: "accounts", id: id)
    }

    func deleteCard(id: String) async throws {
        try await deleteDocument(collection: "cards", id: id)
    }

    func deleteCategory(id: String) async throws {
        try await deleteDocument(collection: "categories", id: id)
    }

    func deleteBudget(id: String) async throws {
        try await deleteDocument(collection: "budgets", id: id)
    }

    private func saveDocument(
        collection: String,
        id: String?,
        data: [String: Any]
    ) async throws {
        let collectionReference = try userCollection(collection)
        let document = id.map(collectionReference.document) ?? collectionReference.document()
        var payload = data
        payload["updatedAt"] = FieldValue.serverTimestamp()
        if id == nil {
            payload["createdAt"] = FieldValue.serverTimestamp()
        }
        try await document.setData(payload, merge: true)
    }

    private func deleteDocument(collection: String, id: String) async throws {
        try await userCollection(collection).document(id).delete()
    }

    private func userCollection(_ collection: String) throws -> CollectionReference {
        guard let userId else {
            throw CatalogConfigurationError.sessionUnavailable
        }
        return Firestore.firestore()
            .collection("users")
            .document(userId)
            .collection(collection)
    }

    private func markLoaded() {
        loadedCatalogSnapshots += 1
        isLoaded = loadedCatalogSnapshots >= 3
    }
}

private enum CatalogConfigurationError: LocalizedError {
    case sessionUnavailable

    var errorDescription: String? {
        "La sesión terminó. Inicia sesión nuevamente para guardar cambios."
    }
}
