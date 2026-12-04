import AppIntents
import Foundation
import WidgetKit

struct BudgetWidgetEntry: TimelineEntry {
    let date: Date
    let usage: MonthlyBudgetUsage?
    var page = 0

    static var preview: Self {
        let rows = [
            BudgetUsageRow(id: "food", name: "Alimentación", categoryName: "Comida",
                           amounts: BudgetUsageAmounts(limit: 600, spent: 670)),
            BudgetUsageRow(id: "transport", name: "Movilidad", categoryName: "Transporte",
                           amounts: BudgetUsageAmounts(limit: 300, spent: 225)),
            BudgetUsageRow(id: "shopping", name: "Compras", categoryName: "Hogar",
                           amounts: BudgetUsageAmounts(limit: 500, spent: 210)),
            BudgetUsageRow(id: "leisure", name: "Entretenimiento", categoryName: "Ocio",
                           amounts: BudgetUsageAmounts(limit: 200, spent: 64)),
            BudgetUsageRow(id: "health", name: "Bienestar", categoryName: "Salud",
                           amounts: BudgetUsageAmounts(limit: 400, spent: 40))
        ]
        let usage = MonthlyBudgetUsage(totals: BudgetUsageAmounts(limit: 2_000, spent: 1_209), rows: rows)
        return Self(date: .now, usage: usage)
    }
}

struct BudgetWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> BudgetWidgetEntry { .preview }

    func getSnapshot(in context: Context, completion: @escaping (BudgetWidgetEntry) -> Void) {
        let entry = makeEntry(at: .now, snapshot: BudgetWidgetStore.shared.load(), family: context.family)
        completion(context.isPreview && entry.usage == nil ? .preview : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BudgetWidgetEntry>) -> Void) {
        let now = Date.now
        let snapshot = BudgetWidgetStore.shared.load()
        let calendar = Calendar(identifier: .gregorian)
        var entries = [makeEntry(at: now, snapshot: snapshot, family: context.family)]

        if entries[0].usage != nil, let nextMonth = calendar.dateInterval(of: .month, for: now)?.end {
            let nextEntry = makeEntry(at: nextMonth, snapshot: snapshot, family: context.family)
            entries.append(nextEntry)

            // Replace cached figures with the empty state after the last saved month.
            if nextEntry.usage != nil, let cutoff = calendar.dateInterval(of: .month, for: nextMonth)?.end {
                entries.append(BudgetWidgetEntry(date: cutoff, usage: nil))
            }
        }

        completion(Timeline(entries: entries, policy: .never))
    }

    private func makeEntry(at date: Date, snapshot: BudgetWidgetSnapshot?, family: WidgetFamily) -> BudgetWidgetEntry {
        guard let snapshot, let usage = snapshot.usage(for: date) else {
            return BudgetWidgetEntry(date: date, usage: nil)
        }
        let pageSize = BudgetDetailPage.size(for: family)
        let page = BudgetDetailPage.load(userID: snapshot.userID, date: date, pageSize: pageSize)
        return BudgetWidgetEntry(date: date, usage: usage, page: page)
    }
}

enum BudgetDetailPage {
    static func size(for family: WidgetFamily) -> Int { family == .systemLarge ? 4 : 2 }

    static func count(for rowCount: Int, pageSize: Int) -> Int {
        max(1, (rowCount + pageSize - 1) / pageSize)
    }

    private struct Selection: Codable {
        let userID: String
        let month: BudgetWidgetMonth
        let index: Int
    }

    private static func key(_ pageSize: Int) -> String { "BudgetWidgetPage.\(pageSize)" }

    static func load(userID: String, date: Date, pageSize: Int) -> Int {
        guard let data = UserDefaults(suiteName: BudgetWidget.groupIdentifier)?.data(forKey: key(pageSize)),
              let selection = try? JSONDecoder().decode(Selection.self, from: data),
              selection.userID == userID, selection.month == BudgetWidgetMonth(date: date) else { return 0 }
        return selection.index
    }

    static func save(index: Int, userID: String, date: Date, pageSize: Int) {
        let selection = Selection(userID: userID, month: BudgetWidgetMonth(date: date), index: index)
        guard let data = try? JSONEncoder().encode(selection) else { return }
        UserDefaults(suiteName: BudgetWidget.groupIdentifier)?.set(data, forKey: key(pageSize))
    }
}

struct ChangeBudgetPageIntent: AppIntent {
    static let title: LocalizedStringResource = "Cambiar página de presupuestos"
    static let isDiscoverable = false

    @Parameter(title: "Página") var index: Int
    @Parameter(title: "Presupuestos por página") var pageSize: Int

    init() {}

    init(index: Int, pageSize: Int) {
        self.index = index
        self.pageSize = pageSize
    }

    func perform() async throws -> some IntentResult {
        let now = Date.now
        if (pageSize == 2 || pageSize == 4),
           let snapshot = BudgetWidgetStore.shared.load(), let usage = snapshot.usage(for: now) {
            let pages = BudgetDetailPage.count(for: usage.rows.count, pageSize: pageSize)
            let page = min(max(index, 0), pages - 1)
            BudgetDetailPage.save(index: page, userID: snapshot.userID, date: now, pageSize: pageSize)
        }
        return .result()
    }
}
