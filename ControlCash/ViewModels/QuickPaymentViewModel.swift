import Foundation
import Combine

@MainActor
final class QuickPaymentViewModel: ObservableObject {
    @Published private(set) var userId: String?
    @Published private(set) var defaultCardId = ""
    @Published private(set) var pending: QuickPaymentDraft?
    @Published private(set) var receipt: QuickPaymentDraft?
    @Published private(set) var isSaving = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var notificationMessage: String?

    private let defaults: UserDefaults
    private let savePayment: (QuickPaymentDraft) async throws -> Void
    private let notify: (QuickPaymentDraft) async -> String?
    private var sessionID = UUID()

    init(defaults: UserDefaults = .standard,
         savePayment: @escaping (QuickPaymentDraft) async throws -> Void = { try await QuickPaymentService.save($0) },
         notify: @escaping (QuickPaymentDraft) async -> String? = { await LocalPaymentNotifications.shared.notify($0) }) {
        self.defaults = defaults
        self.savePayment = savePayment
        self.notify = notify
    }

    func setSession(_ userId: String?) {
        guard self.userId != userId else { return }
        sessionID = UUID()
        self.userId = userId
        isSaving = false
        receipt = nil
        errorMessage = nil
        notificationMessage = nil
        defaultCardId = userId.flatMap { defaults.string(forKey: "quickPayment.card.\($0)") } ?? ""
        pending = userId.flatMap { defaults.data(forKey: "quickPayment.pending.\($0)") }
            .flatMap { try? JSONDecoder().decode(QuickPaymentDraft.self, from: $0) }
        if pending?.userId != userId { pending = nil }
    }

    func selectDefaultCard(_ id: String) {
        guard let userId else { return }
        defaultCardId = id
        defaults.set(id, forKey: "quickPayment.card.\(userId)")
    }

    func clearReceipt() {
        receipt = nil
        notificationMessage = nil
        errorMessage = nil
    }

    func submit(amountText: String, description: String, card: CreditCard?, category: Category?, isRecurring: Bool = false) async {
        guard !isSaving, pending == nil, receipt == nil else { return }
        do {
            guard let userId else { throw QuickPaymentError.signedOut }
            guard let card, card.isActive, card.id == defaultCardId else { throw QuickPaymentError.unavailableCard }
            guard let category, category.isActive, category.type == .expense else {
                throw QuickPaymentError.unavailableCategory
            }
            let draft = try QuickPaymentDraft(
                userId: userId, cardId: card.id, cardName: card.name,
                currency: card.currency ?? "PEN", categoryId: category.id, categoryName: category.name,
                amountText: amountText, description: description, isRecurring: isRecurring
            )
            // Persist before contacting Firestore, so relaunches retry the same document.
            defaults.set(try JSONEncoder().encode(draft), forKey: "quickPayment.pending.\(userId)")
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
            // Never notify for an optimistic cache write or a failed server request.
            let message = await notify(draft)
            guard currentSession == sessionID else { return }
            defaults.removeObject(forKey: "quickPayment.pending.\(draft.userId)")
            pending = nil
            receipt = draft
            notificationMessage = message
        } catch {
            guard currentSession == sessionID else { return }
            let failure = error as NSError
            let unavailable = QuickPaymentError.unavailableCard as NSError
            let unavailableCategory = QuickPaymentError.unavailableCategory as NSError
            let isUnavailableCard = failure.domain == unavailable.domain && failure.code == unavailable.code
            let isUnavailableCategory = failure.domain == unavailableCategory.domain && failure.code == unavailableCategory.code
            if isUnavailableCard || isUnavailableCategory {
                // The server transaction read the payment first and proved it doesn't exist.
                // A deleted/deactivated card or category must not trap the user in an endless retry.
                defaults.removeObject(forKey: "quickPayment.pending.\(draft.userId)")
                pending = nil
                if isUnavailableCard {
                    selectDefaultCard("")
                    errorMessage = "La tarjeta ya no está disponible o cambió de moneda. El pago no se creó; elige una tarjeta y vuelve a registrarlo."
                } else {
                    errorMessage = "La categoría ya no está disponible como gasto. El pago no se creó; elige otra categoría y vuelve a registrarlo."
                }
            } else {
                errorMessage = "No se pudo confirmar el registro. \(error.localizedDescription) Tu pago está conservado; reintenta con conexión para evitar duplicados."
            }
        }
        isSaving = false
    }
}
