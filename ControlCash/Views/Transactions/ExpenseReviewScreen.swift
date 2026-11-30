import SwiftUI

struct ExpenseReviewScreen: View {
    let transactions: [Transaction]
    let categories: [Category]
    let budgets: [Budget]
    var isLoading = false
    var errorMessage: String?
    let onEdit: (Transaction) -> Void
    @State private var filter: ReviewFilter = .pending

    private enum ReviewFilter: String, CaseIterable, Identifiable {
        case pending = "Por revisar"
        case missing = "Sin categoría"
        case low = "Baja confianza"
        case unbudgeted = "Sin presupuesto este mes"
        var id: String { rawValue }
    }

    private var expenses: [Transaction] {
        transactions.filter { $0.type.isExpense && $0.amount.isFinite && $0.amount > 0 }.sorted { $0.date > $1.date }
    }
    private var results: [Transaction] {
        switch filter {
        case .pending: return expenses.filter { ExpenseReview.needsReview($0, categories: categories) }
        case .missing: return expenses.filter { ExpenseReview.missingCategory($0, categories: categories) }
        case .low: return expenses.filter(\.hasLowCategoryConfidence)
        case .unbudgeted:
            return MonthlyFinance(transactions: expenses, budgets: budgets,
                month: Calendar.current.component(.month, from: Date()),
                year: Calendar.current.component(.year, from: Date())).unbudgetedExpenses
        }
    }

    var body: some View {
        List {
            Section {
                Picker("Mostrar", selection: $filter) {
                    ForEach(ReviewFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                Text(filter == .unbudgeted
                     ? "Gastos no recurrentes del mes que no tienen un presupuesto activo para su categoría."
                     : "Incluye todos los meses. La baja confianza se muestra solo si el registro guarda ese dato; no se infiere para registros antiguos.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(Color.controlWarning) }
            }
            Section("\(results.count) gastos · \(MoneyFormatter.string(results.reduce(0) { $0 + $1.amount }))") {
                if isLoading {
                    ProgressView("Cargando gastos…")
                } else if results.isEmpty {
                    ContentUnavailableView("Sin gastos pendientes", systemImage: "checkmark.circle",
                        description: Text("No hay gastos para este filtro."))
                } else {
                    ForEach(results) { transaction in
                        Button {
                            onEdit(transaction)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(transaction.descriptionText).font(.headline)
                                    Spacer()
                                    Text(MoneyFormatter.string(transaction.amount)).font(.subheadline.weight(.semibold))
                                }
                                Text("\(transaction.date) · \(categories.first { $0.id == transaction.categoryId }?.name ?? "Sin categoría")")
                                    .font(.caption).foregroundStyle(.secondary)
                                if ExpenseReview.missingCategory(transaction, categories: categories) {
                                    Label("Categoría ausente o eliminada", systemImage: "tag.slash")
                                        .font(.caption).foregroundStyle(Color.controlWarning)
                                }
                                if transaction.hasLowCategoryConfidence {
                                    Label("Confianza baja en la categoría", systemImage: "exclamationmark.triangle")
                                        .font(.caption).foregroundStyle(Color.controlWarning)
                                }
                                if transaction.isRecurring {
                                    Label("Recurrente", systemImage: "repeat")
                                        .font(.caption).foregroundStyle(Color.controlAccent)
                                }
                                Text("Toca para revisar y editar").font(.caption2).foregroundStyle(.secondary)
                            }
                            .foregroundStyle(.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle("Revisar gastos")
    }
}
