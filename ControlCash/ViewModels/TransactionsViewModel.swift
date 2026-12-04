import SwiftUI
import Combine
import FirebaseFirestore

@MainActor
final class TransactionsViewModel: ObservableObject {
    @Published var transactions: [Transaction] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    private var areTransactionsLoaded = false

    private var listener: ListenerRegistration?
    private var userId: String?

    func hasLoadedTransactions(for userID: String) -> Bool {
        userId == userID && areTransactionsLoaded
    }

    func startListening(userId: String) {
        guard self.userId != userId else { return }

        stopListening()
        self.userId = userId
        isLoading = true
        errorMessage = nil

        listener = transactionsCollection(userId: userId)
            .order(by: "date", descending: true)
            .addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor [weak self] in
                    guard let self, self.userId == userId else { return }
                    self.isLoading = false

                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }

                    self.transactions = snapshot?.documents.compactMap { document in
                        Transaction(id: document.documentID, data: document.data())
                    } ?? []
                    self.areTransactionsLoaded = true
                }
            }
    }

    func stopListening() {
        listener?.remove()
        listener = nil
        userId = nil
        areTransactionsLoaded = false
        transactions = []
        isLoading = false
    }

    func save(_ transaction: Transaction) {
        guard let userId else {
            errorMessage = "Inicia sesión para guardar transacciones."
            return
        }

        errorMessage = nil
        let document = transactionsCollection(userId: userId).document(transaction.id)

        document.setData(transaction.firestoreData(isNew: !transactions.contains(where: { $0.id == transaction.id })), merge: true) { [weak self] error in
            Task { @MainActor [weak self] in
                if let error {
                    self?.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func delete(_ transaction: Transaction) {
        guard let userId else {
            errorMessage = "Inicia sesión para borrar transacciones."
            return
        }

        errorMessage = nil

        transactionsCollection(userId: userId).document(transaction.id).delete { [weak self] error in
            Task { @MainActor [weak self] in
                if let error {
                    self?.errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func transactionsCollection(userId: String) -> CollectionReference {
        Firestore.firestore()
            .collection("users")
            .document(userId)
            .collection("transactions")
    }
}
