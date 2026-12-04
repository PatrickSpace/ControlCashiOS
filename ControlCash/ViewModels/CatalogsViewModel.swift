import SwiftUI
import Combine
import FirebaseFirestore

@MainActor
final class CatalogsViewModel: ObservableObject {
    @Published var accounts: [Account] = []
    @Published var cards: [CreditCard] = []
    @Published var categories: [Category] = []
    @Published var budgets: [Budget] = []
    @Published var recurringExpenses: [PlannedEntry] = []
    @Published var monthlyIncomes: [PlannedEntry] = []
    @Published private(set) var areBudgetsLoaded = false
    @Published private(set) var areRecurringExpensesLoaded = false
    @Published private(set) var areMonthlyIncomesLoaded = false
    var isPlanningLoaded: Bool { areRecurringExpensesLoaded && areMonthlyIncomesLoaded && areBudgetsLoaded }
    @Published var errorMessage: String?
    @Published private(set) var isLoaded = false
    @Published private(set) var areCardsLoaded = false
    @Published private(set) var areCategoriesLoaded = false

    private var listeners: [ListenerRegistration] = []
    private var userId: String?

    func hasLoadedBudgetCatalogs(for userID: String) -> Bool {
        userId == userID && areBudgetsLoaded && areCategoriesLoaded
    }

    func startListening(userId: String) {
        guard self.userId != userId else { return }

        stopListening()
        self.userId = userId
        errorMessage = nil
        isLoaded = false
        loadedCatalogs = []

        let userDocument = Firestore.firestore().collection("users").document(userId)

        listeners = [
            userDocument.collection("accounts").addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor [weak self] in
                    guard let self, self.userId == userId else { return }

                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }

                    self.accounts = snapshot?.documents
                        .compactMap { Account(id: $0.documentID, data: $0.data()) }
                        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } ?? []
                    self.markLoaded("accounts")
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
                    self.markLoaded("cards")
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
                    self.markLoaded("categories")
                }
            },
            userDocument.collection("budgets").addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor [weak self] in
                    guard let self, self.userId == userId else { return }

                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }

                    self.budgets = snapshot?.documents
                        .compactMap { Budget(id: $0.documentID, data: $0.data()) }
                        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } ?? []
                    self.areBudgetsLoaded = true
                }
            }
        ]
        for collection in ["recurringExpenses", "monthlyIncomes"] {
            listeners.append(userDocument.collection(collection).addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor [weak self] in
                    guard let self, self.userId == userId else { return }
                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }
                    let entries = snapshot?.documents.compactMap { PlannedEntry(id: $0.documentID, data: $0.data()) }
                        .sorted { $0.description.localizedCaseInsensitiveCompare($1.description) == .orderedAscending } ?? []
                    if collection == "recurringExpenses" {
                        self.recurringExpenses = entries
                        self.areRecurringExpensesLoaded = true
                    } else {
                        self.monthlyIncomes = entries
                        self.areMonthlyIncomesLoaded = true
                    }
                }
            })
        }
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
        recurringExpenses = []
        monthlyIncomes = []
        areBudgetsLoaded = false
        areRecurringExpensesLoaded = false
        areMonthlyIncomesLoaded = false
        isLoaded = false
        loadedCatalogs = []
    }

    private var loadedCatalogs: Set<String> = []

    func savePlannedEntry(id: String?, isIncome: Bool, description: String, amount: Double,
                          frequency: RecurrenceFrequency, kind: RecurringExpenseKind, isActive: Bool) async throws {
        guard !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              description.count <= 180, amount.isFinite, amount > 0 else {
            throw CatalogConfigurationError.invalidPlanningEntry
        }
        try await saveDocument(collection: isIncome ? "monthlyIncomes" : "recurringExpenses", id: id, data: [
            "description": description.trimmingCharacters(in: .whitespacesAndNewlines),
            "amount": amount, "frequency": frequency.rawValue, "proration": frequency.proration,
            "monthlyAmount": frequency.monthlyAmount(amount), "type": kind.rawValue, "isActive": isActive
        ])
    }

    func deletePlannedEntry(id: String, isIncome: Bool) async throws {
        try await deleteDocument(collection: isIncome ? "monthlyIncomes" : "recurringExpenses", id: id)
    }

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
        id: String?, name: String, categoryId: String, limitAmount: Double, isActive: Bool
    ) async throws {
        let collection = try userCollection("budgets")
        let document = id.map(collection.document) ?? collection.document()
        let originalCategory = budgets.first { $0.id == id }?.categoryId
        let snapshot = try await collection.getDocuments()
        let copies = snapshot.documents.filter { $0.data()["categoryId"] as? String == originalCategory && originalCategory != nil }
        let batch = Firestore.firestore().batch()
        var data: [String: Any] = [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines),
            "categoryId": categoryId, "period": "monthly", "limitAmount": limitAmount,
            "isActive": isActive, "updatedAt": FieldValue.serverTimestamp()
        ]
        if id == nil { data["createdAt"] = FieldValue.serverTimestamp() }
        // Existing period copies share one configuration without rewriting transactions.
        for copy in copies where copy.documentID != document.documentID {
            batch.setData(data, forDocument: copy.reference, merge: true)
        }
        batch.setData(data, forDocument: document, merge: true)
        try await batch.commit()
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
        let collection = try userCollection("budgets")
        let snapshot = try await collection.getDocuments()
        let categoryId = snapshot.documents.first { $0.documentID == id }?.data()["categoryId"] as? String
        let batch = Firestore.firestore().batch()
        for copy in snapshot.documents where copy.documentID == id || (categoryId != nil && copy.data()["categoryId"] as? String == categoryId) {
            batch.deleteDocument(copy.reference)
        }
        try await batch.commit()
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

    private func markLoaded(_ collection: String) {
        loadedCatalogs.insert(collection)
        isLoaded = loadedCatalogs.count >= 3
    }
}

private enum CatalogConfigurationError: LocalizedError {
    case sessionUnavailable
    case invalidPlanningEntry

    var errorDescription: String? {
        switch self {
        case .sessionUnavailable: return "La sesión terminó. Inicia sesión nuevamente para guardar cambios."
        case .invalidPlanningEntry: return "Ingresa una descripción de hasta 180 caracteres y un importe mayor que cero."
        }
    }
}
