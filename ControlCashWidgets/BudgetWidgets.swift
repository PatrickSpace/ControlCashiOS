import SwiftUI
import WidgetKit

struct BudgetSummaryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: BudgetWidget.summaryKind, provider: BudgetWidgetProvider()) { entry in
            BudgetSummaryWidgetView(entry: entry)
        }
        .configurationDisplayName("Resumen de presupuestos")
        .description("Consulta el total del mes, cuánto has consumido y cuánto te queda.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .disfavoredLocations([.standBy], for: [.systemSmall, .systemMedium])
    }
}

struct BudgetDetailWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: BudgetWidget.detailKind, provider: BudgetWidgetProvider()) { entry in
            BudgetDetailWidgetView(entry: entry)
        }
        .configurationDisplayName("Consumo por presupuesto")
        .description("Revisa el límite, el consumo y el saldo de cada presupuesto del mes.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .disfavoredLocations([.standBy], for: [.systemMedium, .systemLarge])
    }
}

struct BudgetSummaryWidgetView: View {
    let entry: BudgetWidgetEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        BudgetWidgetFrame(title: "Presupuestos", symbol: "chart.pie.fill", entry: entry) { report in
            let totals = report.totals
            let balanceColor: Color = totals.isExceeded ? .controlDanger : .controlSuccess
            let status = totals.isExceeded ? "Excedido" : (totals.remaining > 0 ? "Disponible" : "Al límite")

            if family == .systemSmall {
                VStack(spacing: 4) {
                    summaryRow("Total", amount: totals.limit)
                    summaryRow("Consumido", amount: totals.spent)
                    summaryRow(status, amount: abs(totals.remaining), color: balanceColor)
                    usageBar(totals)
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Presupuesto total")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            WidgetMoney(amount: totals.limit, font: .system(.title2, design: .rounded, weight: .bold))
                        }
                        .accessibilityElement(children: .combine)

                        Spacer(minLength: 0)

                        Text("\(totals.percentage) consumido")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(visibleTint(.budgetUsageTint(totals.usage)))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }

                    usageBar(totals)

                    HStack(spacing: 12) {
                        BudgetWidgetMetric(title: "Consumido", amount: totals.spent, font: .subheadline.weight(.semibold))
                        BudgetWidgetMetric(title: status, amount: abs(totals.remaining),
                                           font: .subheadline.weight(.semibold), color: visibleTint(balanceColor))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }
        }
    }

    private func summaryRow(_ title: String, amount: Double, color: Color = .primary) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            WidgetMoney(amount: amount, font: .caption.weight(.semibold), color: visibleTint(color))
        }
        .accessibilityElement(children: .combine)
    }

    private func usageBar(_ totals: BudgetUsageAmounts) -> some View {
        BudgetWidgetProgress(value: totals.progress, tint: visibleTint(.budgetUsageTint(totals.usage)))
            .accessibilityLabel("Presupuesto consumido")
            .accessibilityValue(totals.percentage)
    }

    private func visibleTint(_ color: Color) -> Color { renderingMode == .fullColor ? color : .primary }
}

struct BudgetDetailWidgetView: View {
    let entry: BudgetWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        BudgetWidgetFrame(title: "Consumo por presupuesto", symbol: "list.bullet", entry: entry) { report in
            let pageSize = BudgetDetailPage.size(for: family)
            let pageCount = BudgetDetailPage.count(for: report.rows.count, pageSize: pageSize)
            let page = min(max(entry.page, 0), pageCount - 1)
            let rows = report.rows.dropFirst(page * pageSize).prefix(pageSize)

            VStack(spacing: family == .systemLarge ? 8 : 4) {
                ForEach(rows) { row in
                    BudgetWidgetDetailRow(row: row)
                }

                Spacer(minLength: 0)

                if pageCount > 1 {
                    pagination(page: page, pageCount: pageCount, pageSize: pageSize)
                }
            }
        }
    }

    private func pagination(page: Int, pageCount: Int, pageSize: Int) -> some View {
        HStack(spacing: 10) {
            pageButton(symbol: "chevron.left", label: "Página anterior", destination: page - 1, pageSize: pageSize)
                .disabled(page == 0)
            Spacer(minLength: 0)
            Text("\(page + 1) de \(pageCount)")
                .foregroundStyle(.secondary)
                .accessibilityLabel("Página \(page + 1) de \(pageCount)")
            Spacer(minLength: 0)
            pageButton(symbol: "chevron.right", label: "Página siguiente", destination: page + 1, pageSize: pageSize)
                .disabled(page == pageCount - 1)
        }
        .font(.caption2.weight(.semibold))
    }

    private func pageButton(symbol: String, label: LocalizedStringKey, destination: Int, pageSize: Int) -> some View {
        Button(intent: ChangeBudgetPageIntent(index: destination, pageSize: pageSize)) {
            Image(systemName: symbol)
                .frame(width: 36, height: 22)
                .background(.primary.opacity(0.12), in: Capsule())
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct BudgetWidgetDetailRow: View {
    let row: BudgetUsageRow
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let amounts = row.amounts
        let tint: Color = renderingMode == .fullColor ? .budgetUsageTint(amounts.usage) : .primary
        let balanceTint: Color = renderingMode == .fullColor
            ? (amounts.isExceeded ? .controlDanger : .controlSuccess) : .primary

        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(row.name)
                    .font(.caption.weight(.bold))
                    .layoutPriority(1)
                if row.name != row.categoryName {
                    Text(row.categoryName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Text(amounts.percentage)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(tint)
                    .layoutPriority(2)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)

            BudgetWidgetProgress(value: amounts.progress, tint: tint)
                .accessibilityHidden(true)

            HStack(spacing: 8) {
                BudgetWidgetMetric(title: "Límite", amount: amounts.limit)
                BudgetWidgetMetric(title: "Consumido", amount: amounts.spent)
                BudgetWidgetMetric(title: amounts.isExceeded ? "Excedido" : "Restante", amount: abs(amounts.remaining),
                                   color: balanceTint)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct BudgetWidgetProgress: View {
    let value: Double
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.16))
                Capsule().fill(tint).frame(width: geometry.size.width * value / 100)
            }
        }
        .frame(height: 4)
        .accessibilityElement(children: .ignore)
    }
}

private struct BudgetWidgetMetric: View {
    let title: String
    let amount: Double
    var font: Font = .caption2.weight(.semibold)
    var color: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            WidgetMoney(amount: amount, font: font, color: color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct WidgetMoney: View {
    let amount: Double
    let font: Font
    var color: Color = .primary

    var body: some View {
        Text(MoneyFormatter.string(amount))
            .font(font)
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
    }
}

private struct BudgetWidgetFrame<Content: View>: View {
    let title: LocalizedStringKey
    let symbol: String
    let entry: BudgetWidgetEntry
    @ViewBuilder let content: (MonthlyBudgetUsage) -> Content
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    heading
                    Spacer(minLength: 6)
                    period
                }
                VStack(alignment: .leading, spacing: 2) {
                    heading
                    period
                }
            }

            if let usage = entry.usage {
                if usage.rows.isEmpty {
                    emptyMessage("Sin presupuestos activos")
                } else {
                    content(usage).privacySensitive()
                }
            } else {
                emptyMessage("Abre ControlCash para actualizar los datos del mes.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(renderingMode == .fullColor ? .white : .primary)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [.controlBackgroundStart, .controlBackgroundEnd],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .widgetURL(BudgetWidget.url)
    }

    private var heading: some View {
        Label {
            Text(title)
                .foregroundStyle(renderingMode == .fullColor ? .white : .primary)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(renderingMode == .fullColor ? Color.controlAccent : .primary)
                .widgetAccentable()
        }
        .font(.caption.weight(.bold))
        .lineLimit(1)
    }

    private var period: some View {
        Text(entry.date.formatted(.dateTime.month(.abbreviated).year().locale(Locale(identifier: "es_PE"))))
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    private func emptyMessage(_ message: LocalizedStringKey) -> some View {
        Text(message)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

#Preview(as: .systemSmall) {
    BudgetSummaryWidget()
} timeline: {
    BudgetWidgetEntry.preview
}

#Preview(as: .systemMedium) {
    BudgetSummaryWidget()
} timeline: {
    BudgetWidgetEntry.preview
}

#Preview(as: .systemMedium) {
    BudgetDetailWidget()
} timeline: {
    BudgetWidgetEntry.preview
}

#Preview(as: .systemLarge) {
    BudgetDetailWidget()
} timeline: {
    BudgetWidgetEntry.preview
}
