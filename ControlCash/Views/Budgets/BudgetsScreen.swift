import SwiftUI

struct BudgetsScreen: View {
    let budgets: [Budget]
    let transactions: [Transaction]
    let categories: [Category]
    @ObservedObject var catalogs: CatalogsViewModel

    private var currentMonth: Int {
        Calendar.current.component(.month, from: Date())
    }

    private var currentYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    private var finance: MonthlyFinance {
        MonthlyFinance(transactions: transactions, budgets: budgets, month: currentMonth, year: currentYear)
    }

    private var budgetRows: [BudgetUsageRow] {
        finance.budgets
            .map { budget in
                let spent = finance.spent(categoryId: budget.categoryId)
                let usage = budget.limitAmount > 0 ? (spent / budget.limitAmount) * 100 : 0

                return BudgetUsageRow(
                    budget: budget,
                    categoryName: categoryName(for: budget.categoryId),
                    spent: spent,
                    remaining: budget.limitAmount - spent,
                    usage: usage
                )
            }
            .sorted { $0.usage > $1.usage }
    }

    private var totalLimit: Double {
        budgetRows.reduce(0) { $0 + $1.budget.limitAmount }
    }

    private var totalSpent: Double {
        finance.budgetSpent
    }

    private var totalRemaining: Double {
        totalLimit - totalSpent
    }

    private var totalUsage: Double {
        totalLimit > 0 ? (totalSpent / totalLimit) * 100 : 0
    }

    var body: some View {
        ZStack {
            ControlCashBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    NavigationLink {
                        BudgetsSettingsScreen(viewModel: catalogs)
                    } label: {
                        Label("Configurar presupuestos", systemImage: "slider.horizontal.3")
                            .frame(maxWidth: .infinity).padding(12)
                    }
                    .buttonStyle(.bordered)
                    ControlPanel {
                        PlanningSummaryView(catalogs: catalogs)
                            .foregroundStyle(.white)
                            .environment(\.colorScheme, .dark)
                    }
                    Text("El consumo presupuestario incluye gastos no recurrentes. Los gastos fijos se reservan en Planificación.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.7))
                    metricsGrid
                    totalUsagePanel
                    budgetsPanel
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            RoundedIcon(systemName: "chart.pie", color: .controlAccent, size: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text("Presupuestos")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)

                Text("\(budgetRows.count) presupuestos activos")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer()
        }
    }

    private var metricsGrid: some View {
        VStack(spacing: 12) {
            SummaryMetricCard(
                title: "Presupuesto total",
                value: MoneyFormatter.string(totalLimit),
                caption: "\(budgetRows.count) categorías presupuestadas",
                systemName: "target",
                tint: .controlAccent
            )

            HStack(spacing: 12) {
                SummaryMetricCard(
                    title: "Consumido",
                    value: MoneyFormatter.string(totalSpent),
                    caption: "\(Int(totalUsage.rounded()))% usado",
                    systemName: "cart",
                    tint: usageTint(totalUsage)
                )

                SummaryMetricCard(
                    title: totalRemaining >= 0 ? "Restante" : "Excedido",
                    value: MoneyFormatter.string(abs(totalRemaining)),
                    caption: "Mes actual",
                    systemName: totalRemaining >= 0 ? "checkmark.circle" : "exclamationmark.triangle",
                    tint: totalRemaining >= 0 ? .controlSuccess : .controlDanger
                )
            }
        }
    }

    private var totalUsagePanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    RoundedIcon(systemName: "chart.line.uptrend.xyaxis", color: usageTint(totalUsage), size: 42)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Consumo de presupuestos del mes")
                            .font(.headline)
                            .foregroundStyle(.white)

                        Text("\(MoneyFormatter.string(totalSpent)) de \(MoneyFormatter.string(totalLimit))")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Spacer()
                }

                ProgressView(value: min(totalUsage, 100), total: 100)
                    .tint(usageTint(totalUsage))

                HStack {
                    Label(statusText, systemImage: totalRemaining >= 0 ? "checkmark.circle" : "exclamationmark.triangle")
                    Spacer()
                    Text("\(Int(totalUsage.rounded()))%")
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.72))
            }
        }
    }

    private var budgetsPanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    RoundedIcon(systemName: "list.bullet.rectangle", color: .controlAccent, size: 42)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Detalle por presupuesto")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)

                        Text("Límite, consumo y margen de cada categoría")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Spacer()
                }

                if budgetRows.isEmpty {
                    emptyState
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(budgetRows) { row in
                            BudgetUsageCard(row: row, tint: usageTint(row.usage))
                        }
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "chart.pie")
                .font(.title3)
                .foregroundStyle(Color.controlAccent)

            Text("Crea presupuestos mensuales desde Configuración para ver su consumo por categoría.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.controlListItem, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var statusText: String {
        if totalRemaining < 0 {
            return "Presupuesto mensual excedido"
        }

        if totalUsage >= 90 {
            return "Cerca del límite mensual"
        }

        if totalUsage >= 70 {
            return "Gasta con cuidado"
        }

        return "Todavía hay margen este mes"
    }

    private func usageTint(_ usage: Double) -> Color {
        if usage >= 90 {
            return .controlDanger
        }

        if usage >= 70 {
            return .controlWarning
        }

        return .controlAccent
    }

    private func categoryName(for id: String) -> String {
        categories.first { $0.id == id }?.name ?? "Sin categoría"
    }
}

private struct BudgetUsageRow: Identifiable {
    let budget: Budget
    let categoryName: String
    let spent: Double
    let remaining: Double
    let usage: Double

    var id: String {
        budget.id
    }
}

private struct BudgetUsageCard: View {
    let row: BudgetUsageRow
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                RoundedIcon(systemName: row.remaining >= 0 ? "target" : "exclamationmark.triangle", color: tint, size: 40)

                VStack(alignment: .leading, spacing: 4) {
                    Text(row.budget.name)
                        .font(.headline)
                        .foregroundStyle(.white)

                    Text(row.categoryName)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.62))
                }

                Spacer()

                Text("\(Int(row.usage.rounded()))%")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(tint)
            }

            ProgressView(value: min(row.usage, 100), total: 100)
                .tint(tint)

            VStack(spacing: 10) {
                BudgetAmountRow(
                    title: "Límite",
                    value: MoneyFormatter.string(row.budget.limitAmount),
                    systemName: "target"
                )

                BudgetAmountRow(
                    title: "Consumido",
                    value: MoneyFormatter.string(row.spent),
                    systemName: "cart",
                    valueColor: tint
                )

                BudgetAmountRow(
                    title: row.remaining >= 0 ? "Restante" : "Excedido",
                    value: MoneyFormatter.string(abs(row.remaining)),
                    systemName: row.remaining >= 0 ? "checkmark.circle" : "exclamationmark.triangle",
                    valueColor: row.remaining >= 0 ? .controlSuccess : .controlDanger
                )
            }
        }
        .padding(14)
        .background(Color.controlListItem, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct BudgetAmountRow: View {
    let title: String
    let value: String
    let systemName: String
    var valueColor: Color = .white

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.62))
                .frame(width: 18)

            Text(title)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.68))

            Spacer()

            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.74)
        }
    }
}
