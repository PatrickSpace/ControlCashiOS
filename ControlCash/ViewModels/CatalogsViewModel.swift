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

    private var listeners: [ListenerRegistration] = []
    private var userId: String?

    func startListening(userId: String) {
        guard self.userId != userId else { return }

        stopListening()
        self.userId = userId
        errorMessage = nil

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
                }
            },
            userDocument.collection("cards").addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }

                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }

                    self.cards = snapshot?.documents
                        .compactMap { CreditCard(id: $0.documentID, data: $0.data()) }
                        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } ?? []
                }
            },
            userDocument.collection("categories").addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }

                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }

                    self.categories = snapshot?.documents
                        .compactMap { Category(id: $0.documentID, data: $0.data()) }
                        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } ?? []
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
        categories = []
        budgets = []
    }
}
