import Foundation

enum QuickPaymentRoute {
    static let widgetKind = "ControlCashQuickPayment"
    static let url = URL(string: "controlcash://quick-payment")!

    static func matches(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "controlcash" &&
        url.host?.lowercased() == "quick-payment" &&
        (url.path.isEmpty || url.path == "/") &&
        url.query == nil && url.fragment == nil &&
        url.user == nil && url.password == nil && url.port == nil
    }
}
