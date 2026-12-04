import Foundation

struct CardPaymentDraft: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let userId: String
    let cardId: String
    let cardName: String
    let accountId: String
    let accountName: String
    let creditLimit: Double
    let amount: Double
    let date: String

    init(userId: String, card: CreditCard, account: Account, transactions: [Transaction],
         availableText: String, date: Date) throws {
        guard !userId.isEmpty else { throw CardPaymentError.signedOut }
        guard card.isActive, (card.currency ?? "PEN") == "PEN" else { throw CardPaymentError.unavailableCard }
        guard account.isActive else { throw CardPaymentError.unavailableAccount }
        guard let calculation = CardPaymentCalculation(card: card, transactions: transactions) else {
            throw CardPaymentError.invalidData
        }
        guard let available = CardPaymentCalculation.parseAvailable(availableText),
              let payment = calculation.paymentAmount(available: available) else {
            throw CardPaymentError.invalidAvailable
        }
        guard payment > 0 else { throw CardPaymentError.noPayment }
        self.id = UUID().uuidString
        self.userId = userId
        self.cardId = card.id
        self.cardName = card.name
        self.accountId = account.id
        self.accountName = account.name
        self.creditLimit = CardPaymentCalculation.double(calculation.creditLimit)
        self.amount = CardPaymentCalculation.double(payment)
        self.date = DateFormatter.controlCashDate.string(from: date)
    }

    var transaction: Transaction {
        Transaction(id: id, type: .cardPayment, amount: amount, date: date,
                    description: "Pago \(cardName)", categoryId: nil, accountId: accountId,
                    destinationAccountId: nil, cardId: cardId, paymentMethod: nil)
    }
}

enum CardPaymentError: LocalizedError {
    case signedOut, unavailableCard, unavailableAccount, invalidData
    case invalidAvailable, noPayment, mismatchedRequest

    var errorDescription: String? {
        switch self {
        case .signedOut: return "Inicia sesión para registrar el pago."
        case .unavailableCard: return "La tarjeta ya no está activa, cambió de línea o no está en soles. Revisa tus tarjetas."
        case .unavailableAccount: return "La cuenta de cargo ya no está activa. Selecciona otra cuenta."
        case .invalidData: return "No se pudo calcular la deuda. Revisa los importes de la tarjeta y sus movimientos."
        case .invalidAvailable: return "Ingresa un disponible entre cero y la línea de crédito, con un máximo de dos decimales."
        case .noPayment: return "El disponible ingresado no genera un pago a registrar. Si es menor al registrado, primero faltan consumos por cargar."
        case .mismatchedRequest: return "El pago pendiente no coincide con el movimiento guardado. Revisa tus transacciones antes de continuar."
        }
    }
}
