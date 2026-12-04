import FirebaseAuth
import FirebaseFirestore

enum QuickPaymentService {
    /// The document ID is durable across retries. Card/category validation and creation are atomic.
    static func save(_ draft: QuickPaymentDraft) async throws {
        guard Auth.auth().currentUser?.uid == draft.userId else { throw QuickPaymentError.signedOut }
        let db = Firestore.firestore()
        let user = db.collection("users").document(draft.userId)
        let document = user.collection("transactions").document(draft.id)
        let card = user.collection("cards").document(draft.cardId)
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let existing = try transaction.getDocument(document)
                if existing.exists {
                    let data = existing.data() ?? [:]
                    guard data["source"] as? String == "ios_widget",
                          data["cardId"] as? String == draft.cardId,
                          data["categoryId"] as? String == draft.categoryId,
                          data["amount"] as? Double == draft.amount,
                          data["description"] as? String == draft.description,
                          data["date"] as? String == draft.date,
                          (data["isRecurring"] as? Bool ?? false) == (draft.isRecurring ?? false) else {
                        throw QuickPaymentError.mismatchedRequest
                    }
                    return nil
                }
                let cardSnapshot = try transaction.getDocument(card)
                guard let cardData = cardSnapshot.data(),
                      (cardData["isActive"] as? Bool ?? true),
                      (cardData["currency"] as? String ?? "PEN") == draft.currency else {
                    throw QuickPaymentError.unavailableCard
                }
                if let categoryId = draft.categoryId {
                    let category = user.collection("categories").document(categoryId)
                    let categorySnapshot = try transaction.getDocument(category)
                    guard let categoryData = categorySnapshot.data(),
                          (categoryData["isActive"] as? Bool ?? true),
                          (categoryData["type"] as? String ?? "expense") == "expense" else {
                        throw QuickPaymentError.unavailableCategory
                    }
                }
                var data: [String: Any] = [
                    "id": draft.id,
                    "type": "expense",
                    "paymentMethod": "credit",
                    "cardId": draft.cardId,
                    "amount": draft.amount,
                    "currency": draft.currency,
                    "description": draft.description,
                    "date": draft.date,
                    "source": "ios_widget",
                    "isRecurring": draft.isRecurring ?? false,
                    "createdAt": FieldValue.serverTimestamp(),
                    "updatedAt": FieldValue.serverTimestamp()
                ]
                if let categoryId = draft.categoryId {
                    data["categoryId"] = categoryId
                    data["categorySource"] = "manual"
                }
                transaction.setData(data, forDocument: document)
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }
}
