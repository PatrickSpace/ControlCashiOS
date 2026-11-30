import Foundation

struct QuickPaymentDraft: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let userId: String
    let cardId: String
    let cardName: String
    // Optional when decoding payments pending from versions without categories.
    let categoryId: String?
    let categoryName: String?
    let currency: String
    let amount: Double
    let description: String
    let date: String
    // Optional in persisted drafts from older app versions.
    let isRecurring: Bool?

    init(userId: String, cardId: String, cardName: String, currency: String,
         categoryId: String, categoryName: String,
         amountText: String, description: String, now: Date = Date(),
         timeZone: TimeZone = .current, isRecurring: Bool = false) throws {
        guard !userId.isEmpty else { throw QuickPaymentError.signedOut }
        guard !cardId.isEmpty else { throw QuickPaymentError.unavailableCard }
        guard !categoryId.isEmpty else { throw QuickPaymentError.unavailableCategory }
        guard let amount = Self.parseAmount(amountText) else { throw QuickPaymentError.invalidAmount }
        let detail = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !detail.isEmpty, detail.count <= 180 else { throw QuickPaymentError.invalidDescription }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        self.id = UUID().uuidString
        self.userId = userId
        self.cardId = cardId
        self.cardName = cardName
        self.categoryId = categoryId
        self.categoryName = categoryName
        self.currency = currency
        self.amount = amount
        self.description = detail
        self.date = formatter.string(from: now)
        self.isRecurring = isRecurring
    }

    // Accept a decimal comma or point, but never guess grouping or round money silently.
    static func parseAmount(_ text: String) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard normalized.range(of: #"^[0-9]{1,9}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
              let decimal = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")),
              decimal > 0 else { return nil }
        return NSDecimalNumber(decimal: decimal).doubleValue
    }

    var formattedAmount: String {
        amount.formatted(.currency(code: currency).locale(Locale(identifier: "es_PE")))
    }
}

enum QuickPaymentError: LocalizedError {
    case signedOut, unavailableCard, invalidAmount, invalidDescription, mismatchedRequest, unavailableCategory

    var errorDescription: String? {
        switch self {
        case .signedOut: return "Inicia sesión para registrar el pago."
        case .unavailableCard: return "Esta tarjeta ya no está disponible. Revisa tus tarjetas en Configuración."
        case .invalidAmount: return "Ingresa un importe mayor a cero, con un máximo de dos decimales y sin separadores de miles."
        case .invalidDescription: return "Escribe una descripción de entre 1 y 180 caracteres."
        case .mismatchedRequest: return "El registro pendiente no coincide con la transacción guardada. Revisa tus transacciones antes de continuar."
        case .unavailableCategory: return "Elige una categoría de gasto activa para registrar el pago."
        }
    }
}
