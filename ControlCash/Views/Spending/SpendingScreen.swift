import SwiftUI

struct SpendingScreen: View {
    let transactions: [Transaction]
    let categories: [Category]
    let cards: [CreditCard]
    let isLoading: Bool
    let errorMessage: String?

    @State private var selectedMonth = Calendar(identifier: .gregorian).component(.month, from: Date())
    @State private var selectedYear = Calendar(identifier: .gregorian).component(.year, from: Date())
    @State private var selectedCardId = ""

    private let monthNames: [String] = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_PE")
        return formatter.monthSymbols.map { $0.capitalized }
    }()

    private var report: MonthlySpending {
        MonthlySpending(transactions: transactions, categories: categories,
                        year: selectedYear, month: selectedMonth, cardId: selectedCardId)
    }

    private var years: [Int] {
        let currentYear = Calendar(identifier: .gregorian).component(.year, from: Date())
        let transactionYears = transactions.compactMap { Int($0.date.prefix(4)) }
        let earliest = min(transactionYears.min() ?? currentYear, currentYear, selectedYear)
        let latest = max(transactionYears.max() ?? currentYear, currentYear, selectedYear)
        return Array(earliest...latest).reversed()
    }

    private var cardOptions: [FilterOption] {
        let knownCards = cards.map { card in
            let suffix = card.lastFour?.nilIfEmpty.map { " · \($0)" } ?? ""
            return FilterOption(id: card.id, title: "\(card.name)\(suffix)\(card.isActive ? "" : " (inactiva)")")
        }
        var referencedIds = Set(transactions.filter { $0.type.isExpense }.compactMap { $0.cardId?.nilIfEmpty })
        if !selectedCardId.isEmpty { referencedIds.insert(selectedCardId) }
        let missingIds = referencedIds
            .subtracting(cards.map(\.id)).sorted()
        return knownCards + missingIds.enumerated().map { index, id in
            FilterOption(id: id, title: "Tarjeta eliminada \(index + 1)")
        }
    }

    var body: some View {
        let report = self.report
        ZStack {
            ControlCashBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    filtersPanel
                    if let errorMessage {
                        ControlPanel {
                            Label("No se pudo cargar el consumo. \(errorMessage)", systemImage: "exclamationmark.triangle")
                                .font(.subheadline)
                                .foregroundStyle(Color.controlDanger)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else if isLoading {
                        ControlPanel {
                            HStack(spacing: 10) {
                                ProgressView().tint(.controlAccent)
                                Text("Cargando consumo...")
                                    .foregroundStyle(.white.opacity(0.72))
                                Spacer()
                            }
                        }
                    } else {
                        summary(report)
                        categoryPanel(report)
                    }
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
            RoundedIcon(systemName: "chart.bar.xaxis", color: .controlAccent, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text("Consumo")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                Text("Tus gastos por categoría y mes")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
            }
            Spacer()
        }
    }

    private var filtersPanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 14) {
                Label("Periodo y tarjeta", systemImage: "line.3.horizontal.decrease.circle")
                    .font(.headline)
                    .foregroundStyle(.white)

                HStack {
                    Picker("Mes", selection: $selectedMonth) {
                        ForEach(1...12, id: \.self) { month in
                            Text(monthNames[month - 1]).tag(month)
                        }
                    }
                    .accessibilityLabel("Mes del consumo")
                    Spacer(minLength: 0)
                    Picker("Año", selection: $selectedYear) {
                        ForEach(years, id: \.self) { year in
                            Text(String(year)).tag(year)
                        }
                    }
                    .accessibilityLabel("Año del consumo")
                }
                .pickerStyle(.menu)
                .tint(.white)
                .padding(6)
                .background(Color.controlField, in: RoundedRectangle(cornerRadius: 12))

                Menu {
                    Picker("Tarjeta", selection: $selectedCardId) {
                        Text("Todos los medios").tag("")
                        ForEach(cardOptions) { option in
                            Text(option.title).tag(option.id)
                        }
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "creditcard").foregroundStyle(Color.controlAccent)
                        Text(cardOptions.first { $0.id == selectedCardId }?.title ?? "Todos los medios")
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .padding(12)
                    .background(Color.controlField, in: RoundedRectangle(cornerRadius: 12))
                }
                .accessibilityLabel("Filtrar por tarjeta")

                Text(selectedCardId.isEmpty
                     ? "Incluye efectivo, débito y compras con tarjeta."
                     : "Solo las compras realizadas con la tarjeta seleccionada.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
            }
        }
    }

    private func summary(_ report: MonthlySpending) -> some View {
        VStack(spacing: 12) {
            SummaryMetricCard(
                title: "Total consumido",
                value: MoneyFormatter.string(report.total),
                caption: "\(monthNames[selectedMonth - 1]) de \(String(selectedYear)) · \(consumptionCount(report.transactionCount))",
                systemName: "cart",
                tint: .controlAccent
            )
            if let top = report.categories.first {
                ControlPanel {
                    HStack(alignment: .top, spacing: 12) {
                        RoundedIcon(systemName: "chart.bar.fill", color: .controlWarning, size: 40)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Mayor gasto: \(top.name)")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text("\(MoneyFormatter.string(top.amount)) · \(top.share.formatted(.percent.precision(.fractionLength(1)))) del total")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.72))
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private func categoryPanel(_ report: MonthlySpending) -> some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 16) {
                Text("Gastos por categoría")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                Text("De mayor a menor consumo")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.68))

                if report.categories.isEmpty {
                    Label("No hay consumos para este mes y tarjeta. Prueba con otro periodo o selecciona todos los medios.", systemImage: "chart.bar.xaxis")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 12)
                } else {
                    ForEach(Array(report.categories.enumerated()), id: \.element.id) { index, category in
                        categoryRow(category, rank: index + 1)
                    }
                }

                Text("Se calcula por la fecha del consumo. Los pagos de tarjeta y las transferencias no se incluyen.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.58))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func categoryRow(_ category: CategorySpending, rank: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(rank). \(category.name)")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Text(MoneyFormatter.string(category.amount))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .fixedSize()
            }
            .foregroundStyle(.white)
            ProgressView(value: category.share, total: 1)
                .tint(rank == 1 ? .controlWarning : .controlAccent)
                .accessibilityHidden(true)
            HStack {
                Text(consumptionCount(category.transactionCount))
                Spacer()
                Text(category.share.formatted(.percent.precision(.fractionLength(1))))
            }
            .font(.caption)
            .foregroundStyle(.white.opacity(0.68))
        }
        .padding(14)
        .background(Color.controlListItem, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func consumptionCount(_ count: Int) -> String {
        count == 1 ? "1 consumo" : "\(count) consumos"
    }
}
