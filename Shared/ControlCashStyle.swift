import SwiftUI

extension Color {
    static let controlAccent = Color(red: 0.05, green: 0.70, blue: 0.74)
    static let controlBackgroundStart = Color(red: 0.13, green: 0.16, blue: 0.20)
    static let controlBackgroundEnd = Color(red: 0.25, green: 0.33, blue: 0.46)
    static let controlDanger = Color(red: 1.00, green: 0.40, blue: 0.45)
    static let controlField = Color(red: 0.32, green: 0.40, blue: 0.52).opacity(0.48)
    static let controlInk = Color(red: 0.09, green: 0.13, blue: 0.16)
    static let controlListItem = Color(red: 0.28, green: 0.36, blue: 0.48).opacity(0.62)
    static let controlPanel = Color(red: 0.18, green: 0.23, blue: 0.30).opacity(0.80)
    static let controlSuccess = Color(red: 0.26, green: 0.84, blue: 0.56)
    static let controlWarning = Color(red: 1.00, green: 0.72, blue: 0.25)

    static func budgetUsageTint(_ usage: Double) -> Color {
        if usage >= 90 { return .controlDanger }
        if usage >= 70 { return .controlWarning }
        return .controlAccent
    }
}
