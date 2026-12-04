import Foundation

struct CardPaymentCalculation {
    let creditLimit: Decimal
    let debt: Decimal
    var registeredAvailable: Decimal { max(creditLimit - debt, 0) }

    init?(card: CreditCard, transactions: [Transaction]) {
        guard let limit = Self.money(card.creditLimit), limit >= 0 else { return nil }
        var balance: Decimal = 0
        for transaction in transactions where transaction.cardId == card.id {
            let isPurchase = transaction.type == .cardPurchase ||
                (transaction.type == .expense && transaction.paymentMethod == .credit)
            guard isPurchase || transaction.type == .cardPayment else { continue }
            guard let amount = Self.money(transaction.amount), amount >= 0 else { return nil }
            balance += isPurchase ? amount : -amount
        }
        creditLimit = limit
        debt = max(balance, 0)
    }

    func paymentAmount(available: Decimal) -> Decimal? {
        guard available >= 0, available <= creditLimit else { return nil }
        return max(debt - max(creditLimit - available, 0), 0)
    }

    // Unlike a payment amount, available credit can legitimately be zero.
    static func parseAvailable(_ text: String) -> Decimal? {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard normalized.range(of: #"^[0-9]{1,9}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil else { return nil }
        return Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX"))
    }

    static func money(_ value: Double) -> Decimal? {
        guard value.isFinite,
              var decimal = Decimal(string: String(value), locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        var rounded = Decimal()
        NSDecimalRound(&rounded, &decimal, 2, .plain)
        return rounded
    }

    static func double(_ value: Decimal) -> Double {
        NSDecimalNumber(decimal: value).doubleValue
    }
}
