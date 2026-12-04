import Foundation

enum MoneyFormatter {
    static func string(_ value: Double, currency: String = "PEN") -> String {
        let symbol = currency == "PEN" ? "S/." : currency == "USD" ? "US$" : currency
        let amount = value.formatted(.number.locale(Locale(identifier: "en_US"))
            .grouping(.automatic).precision(.fractionLength(2)))
        return "\(symbol) \(amount)"
    }
}
