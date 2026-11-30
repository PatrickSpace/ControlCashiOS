import SwiftUI
import Foundation

enum MoneyFormatter {
    static func string(_ value: Double, currency: String = "PEN") -> String {
        let symbol = currency == "PEN" ? "S/." : currency == "USD" ? "US$" : currency
        let amount = value.formatted(.number.locale(Locale(identifier: "en_US"))
            .grouping(.automatic).precision(.fractionLength(2)))
        return "\(symbol) \(amount)"
    }
}

extension DateFormatter {
    static let controlCashDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

extension Double {
    var cleanString: String {
        truncatingRemainder(dividingBy: 1) == 0 ? String(Int(self)) : String(self)
    }
}

extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }

    var controlCashNormalized: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
