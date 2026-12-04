import Foundation

enum BudgetWidget {
    static let groupIdentifier = "group.boxell.Control-Cash"
    static let summaryKind = "ControlCashBudgetSummary"
    static let detailKind = "ControlCashBudgetDetail"
    static let url = URL(string: "controlcash://budgets")!

    static func matches(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "controlcash" &&
        url.host?.lowercased() == "budgets" &&
        (url.path.isEmpty || url.path == "/") &&
        url.query == nil && url.fragment == nil &&
        url.user == nil && url.password == nil && url.port == nil
    }
}

struct BudgetWidgetMonth: Codable, Equatable, Sendable {
    let month: Int
    let year: Int

    init(date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) {
        month = calendar.component(.month, from: date)
        year = calendar.component(.year, from: date)
    }
}

struct BudgetWidgetSnapshot: Codable, Equatable, Sendable {
    struct Period: Codable, Equatable, Sendable {
        let month: BudgetWidgetMonth
        let usage: MonthlyBudgetUsage
    }

    let userID: String
    let periods: [Period]

    func usage(for date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> MonthlyBudgetUsage? {
        let month = BudgetWidgetMonth(date: date, calendar: calendar)
        return periods.first { $0.month == month }?.usage
    }
}

struct BudgetWidgetStore {
    private let fileURL: URL?

    static var shared: Self {
        Self(containerURL: FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: BudgetWidget.groupIdentifier
        ))
    }

    init(containerURL: URL?) {
        fileURL = containerURL?.appending(path: "Library/Caches/BudgetWidget-v1.json")
    }

    func load() -> BudgetWidgetSnapshot? {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(BudgetWidgetSnapshot.self, from: data)
    }

    func save(_ snapshot: BudgetWidgetSnapshot) throws -> Bool {
        guard let fileURL, load() != snapshot else { return false }
        let data = try JSONEncoder().encode(snapshot)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return true
    }

    func clear(unlessOwnedBy userID: String?) throws -> Bool {
        guard let fileURL, FileManager.default.fileExists(atPath: fileURL.path) else { return false }
        if let userID, load()?.userID == userID { return false }
        try FileManager.default.removeItem(at: fileURL)
        return true
    }
}
