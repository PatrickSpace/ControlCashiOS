import Foundation
import Combine

@MainActor
final class CardPaymentViewModel: ObservableObject {
    @Published private(set) var userId: String?
    @Published private(set) var pending: CardPaymentDraft?
    @Published private(set) var receipt: CardPaymentDraft?
    @Published private(set) var isSaving = false
    @Published private(set) var errorMessage: String?

    private let defaults: UserDefaults
    private let savePayment: (CardPaymentDraft) async throws -> Void
    private var sessionID = UUID()

    init(defaults: UserDefaults = .standard,
         savePayment: @escaping (CardPaymentDraft) async throws -> Void = { try await CardPaymentService.save($0) }) {
        self.defaults = defaults
        self.savePayment = savePayment
    }

    func setSession(_ userId: String?) {
        guard self.userId != userId else { return }
        sessionID = UUID()
        self.userId = userId
        isSaving = false
        receipt = nil
        errorMessage = nil
        pending = userId.flatMap { defaults.data(forKey: "cardPayment.pending.\($0)") }
            .flatMap { try? JSONDecoder().decode(CardPaymentDraft.self, from: $0) }
        if pending?.userId != userId { pending = nil }
    }

    func clearReceipt() {
        receipt = nil
        errorMessage = nil
    }

    func submit(card: CreditCard, account: Account, transactions: [Transaction], availableText: String, date: Date) async {
        guard !isSaving, pending == nil, receipt == nil else { return }
        do {
            guard let userId else { throw CardPaymentError.signedOut }
            let draft = try CardPaymentDraft(userId: userId, card: card, account: account,
                                             transactions: transactions, availableText: availableText, date: date)
            defaults.set(try JSONEncoder().encode(draft), forKey: "cardPayment.pending.\(userId)")
            pending = draft
            await retry()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func retry() async {
        guard !isSaving, let draft = pending, draft.userId == userId else { return }
        let currentSession = sessionID
        isSaving = true
        errorMessage = nil
        do {
            try await savePayment(draft)
            guard currentSession == sessionID else { return }
            defaults.removeObject(forKey: "cardPayment.pending.\(draft.userId)")
            pending = nil
            receipt = draft
        } catch {
            guard currentSession == sessionID else { return }
            let failure = error as NSError
            let rejected = [CardPaymentError.unavailableCard, .unavailableAccount].contains {
                let expected = $0 as NSError
                return failure.domain == expected.domain && failure.code == expected.code
            }
            if rejected {
                // The server read the payment first and established that it was never created.
                defaults.removeObject(forKey: "cardPayment.pending.\(draft.userId)")
                pending = nil
                errorMessage = error.localizedDescription
            } else {
                errorMessage = "No se pudo confirmar el pago. \(error.localizedDescription) El registro está conservado; reintenta con conexión para evitar duplicados."
            }
        }
        isSaving = false
    }
}
