import FirebaseAuth
import FirebaseFirestore

enum CardPaymentService {
    static func save(_ draft: CardPaymentDraft) async throws {
        guard Auth.auth().currentUser?.uid == draft.userId else { throw CardPaymentError.signedOut }
        guard draft.amount.isFinite, draft.amount > 0 else { throw CardPaymentError.invalidData }
        let db = Firestore.firestore()
        let user = db.collection("users").document(draft.userId)
        let document = user.collection("transactions").document(draft.id)

        // Read the durable ID first: a retry after a lost response must not pay twice.
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let existing = try transaction.getDocument(document)
                if existing.exists {
                    guard let data = existing.data(),
                          data["source"] as? String == "ios_card_payment",
                          data["type"] as? String == "card_payment",
                          data["cardId"] as? String == draft.cardId,
                          data["accountId"] as? String == draft.accountId,
                          data["amount"] as? Double == draft.amount,
                          data["date"] as? String == draft.date,
                          data["description"] as? String == "Pago \(draft.cardName)" else {
                        throw CardPaymentError.mismatchedRequest
                    }
                    return nil
                }
                let cardSnapshot = try transaction.getDocument(user.collection("cards").document(draft.cardId))
                guard let data = cardSnapshot.data(),
                      let card = CreditCard(id: draft.cardId, data: data), card.isActive,
                      (card.currency ?? "PEN") == "PEN",
                      CardPaymentCalculation.money(card.creditLimit) == CardPaymentCalculation.money(draft.creditLimit) else {
                    throw CardPaymentError.unavailableCard
                }
                let accountSnapshot = try transaction.getDocument(user.collection("accounts").document(draft.accountId))
                guard let data = accountSnapshot.data(),
                      let account = Account(id: draft.accountId, data: data), account.isActive else {
                    throw CardPaymentError.unavailableAccount
                }
                transaction.setData([
                    "id": draft.id,
                    "type": "card_payment",
                    "amount": draft.amount,
                    "date": draft.date,
                    "description": "Pago \(draft.cardName)",
                    "accountId": draft.accountId,
                    "cardId": draft.cardId,
                    "paymentMethod": NSNull(),
                    "categoryId": NSNull(),
                    "destinationAccountId": NSNull(),
                    "isRecurring": false,
                    "source": "ios_card_payment",
                    "createdAt": FieldValue.serverTimestamp(),
                    "updatedAt": FieldValue.serverTimestamp()
                ], forDocument: document)
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }
}
