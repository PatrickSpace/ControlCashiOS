import SwiftUI

struct BudgetsScreen: View {
    let budgets: [Budget]
    let transactions: [Transaction]
    let categories: [Category]
    @ObservedObject var catalogs: CatalogsViewModel

    @State private var selectedMonth = Calendar(identifier: .gregorian).component(.month, from: Date())
    @State private var selectedYear = Calendar(identifier: .gregorian).component(.year, from: Date())

    private static let monthNames: [String] = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_PE")
        return formatter.monthSymbols.map { $0.capitalized }
    }()

    private var years: [Int] {
        let currentYear = Calendar(identifier: .gregorian).component(.year, from: Date())
        let transactionYears = transactions.compactMap { Int($0.date.prefix(4)) }
        let earliest = min(transactionYears.min() ?? currentYear, currentYear, selectedYear)
        let latest = max(transactionYears.max() ?? currentYear, currentYear, selectedYear)
        return Array(earliest...latest).reversed()
    }

    private var periodLabel: String {
        "\(Self.monthNames[selectedMonth - 1]) de \(selectedYear)"
    }

    var body: some View {
        let finance = MonthlyFinance(transactions: transactions, budgets: budgets, month: selectedMonth, year: selectedYear)
        let report = MonthlyBudgetUsage(finance: finance, categories: categories)

        ZStack {
            ControlCashBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header(budgetCount: report.rows.count)
                    periodFilter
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
                    metricsGrid(totals: report.totals, budgetCount: report.rows.count)
                    totalUsagePanel(report.totals)
                    budgetsPanel(report.rows)
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func header(budgetCount: Int) -> some View {
        HStack(spacing: 14) {
            RoundedIcon(systemName: "chart.pie", color: .controlAccent, size: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text("Presupuestos")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)

                Text("\(budgetCount) presupuestos activos")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer()
        }
    }

    private var periodFilter: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 12) {
                Label("Periodo", systemImage: "calendar")
                    .font(.headline)
                    .foregroundStyle(.white)

                HStack {
                    Picker("Mes", selection: $selectedMonth) {
                        ForEach(Self.monthNames.indices, id: \.self) { index in
                            Text(Self.monthNames[index]).tag(index + 1)
                        }
                    }
                    .accessibilityLabel("Mes del presupuesto")

                    Spacer(minLength: 0)

                    Picker("Año", selection: $selectedYear) {
                        ForEach(years, id: \.self) { year in
                            Text(String(year)).tag(year)
                        }
                    }
                    .accessibilityLabel("Año del presupuesto")
                }
                .pickerStyle(.menu)
                .tint(.white)
                .padding(6)
                .background(Color.controlField, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func metricsGrid(totals: BudgetUsageAmounts, budgetCount: Int) -> some View {
        VStack(spacing: 12) {
            SummaryMetricCard(
                title: "Presupuesto total",
                value: MoneyFormatter.string(totals.limit),
                caption: "\(budgetCount) categorías presupuestadas",
                systemName: "target",
                tint: .controlAccent
            )

            HStack(spacing: 12) {
                SummaryMetricCard(
                    title: "Consumido",
                    value: MoneyFormatter.string(totals.spent),
                    caption: "\(totals.percentage) usado",
                    systemName: "cart",
                    tint: .budgetUsageTint(totals.usage)
                )

                SummaryMetricCard(
                    title: totals.isExceeded ? "Excedido" : "Restante",
                    value: MoneyFormatter.string(abs(totals.remaining)),
                    caption: periodLabel,
                    systemName: totals.isExceeded ? "exclamationmark.triangle" : "checkmark.circle",
                    tint: totals.isExceeded ? .controlDanger : .controlSuccess
                )
            }
        }
    }

    private func totalUsagePanel(_ totals: BudgetUsageAmounts) -> some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    RoundedIcon(systemName: "chart.line.uptrend.xyaxis", color: .budgetUsageTint(totals.usage), size: 42)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Consumo de presupuestos del mes")
                            .font(.headline)
                            .foregroundStyle(.white)

                        Text("\(MoneyFormatter.string(totals.spent)) de \(MoneyFormatter.string(totals.limit))")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Spacer()
                }

                ProgressView(value: totals.progress, total: 100)
                    .tint(.budgetUsageTint(totals.usage))

                HStack {
                    Label(statusText(for: totals), systemImage: totals.isExceeded ? "exclamationmark.triangle" : "checkmark.circle")
                    Spacer()
                    Text(totals.percentage)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.72))
            }
        }
    }

    private func budgetsPanel(_ rows: [BudgetUsageRow]) -> some View {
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

                if rows.isEmpty {
                    emptyState
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(rows) { row in
                            BudgetUsageCard(row: row)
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

    private func statusText(for totals: BudgetUsageAmounts) -> String {
        if totals.isExceeded {
            return "Presupuesto mensual excedido"
        }

        if totals.usage >= 90 {
            return "Cerca del límite mensual"
        }

        if totals.usage >= 70 {
            return "Consumo elevado"
        }

        return "Hay margen en el presupuesto"
    }
}

private struct BudgetUsageCard: View {
    let row: BudgetUsageRow
    private var tint: Color { .budgetUsageTint(row.amounts.usage) }

    var body: some View {
        let amounts = row.amounts
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                RoundedIcon(systemName: amounts.isExceeded ? "exclamationmark.triangle" : "target", color: tint, size: 40)

                VStack(alignment: .leading, spacing: 4) {
                    Text(row.name)
                        .font(.headline)
                        .foregroundStyle(.white)

                    Text(row.categoryName)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.62))
                }

                Spacer()

                Text(amounts.percentage)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(tint)
            }

            ProgressView(value: amounts.progress, total: 100)
                .tint(tint)

            VStack(spacing: 10) {
                BudgetAmountRow(
                    title: "Límite",
                    value: MoneyFormatter.string(amounts.limit),
                    systemName: "target"
                )

                BudgetAmountRow(
                    title: "Consumido",
                    value: MoneyFormatter.string(amounts.spent),
                    systemName: "cart",
                    valueColor: tint
                )

                BudgetAmountRow(
                    title: amounts.isExceeded ? "Excedido" : "Restante",
                    value: MoneyFormatter.string(abs(amounts.remaining)),
                    systemName: amounts.isExceeded ? "exclamationmark.triangle" : "checkmark.circle",
                    valueColor: amounts.isExceeded ? .controlDanger : .controlSuccess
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
