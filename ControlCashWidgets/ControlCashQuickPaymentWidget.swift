import SwiftUI
import WidgetKit

struct QuickPaymentEntry: TimelineEntry {
    let date: Date
}

struct QuickPaymentProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuickPaymentEntry { QuickPaymentEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (QuickPaymentEntry) -> Void) {
        completion(QuickPaymentEntry(date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<QuickPaymentEntry>) -> Void) {
        completion(Timeline(entries: [QuickPaymentEntry(date: .now)], policy: .never))
    }
}

struct QuickPaymentWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var accent: Color { renderingMode == .fullColor ? .controlAccent : .primary }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "creditcard.fill")
                    .foregroundStyle(accent)
                    .widgetAccentable()
                Text("ControlCash")
                    .font(.caption.weight(.semibold))
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            if family == .systemMedium {
                HStack(alignment: .center, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Pago rápido")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                        Text("Con tu tarjeta predeterminada")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Importe", systemImage: "banknote")
                        Label("Descripción", systemImage: "text.alignleft")
                        Label("Categoría", systemImage: "tag")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            } else {
                Text("Pago rápido")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                Text("Importe, descripción y categoría")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Image(systemName: "plus.circle.fill")
                Text("Registrar pago")
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(accent)
            .widgetAccentable()
        }
        .foregroundStyle(renderingMode == .fullColor ? .white : .primary)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [.controlBackgroundStart, .controlBackgroundEnd],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .widgetURL(QuickPaymentRoute.url)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("ControlCash. Registrar pago con tu tarjeta predeterminada.")
        .accessibilityHint("Abre el importe, la descripción y la categoría en ControlCash.")
    }
}

@main
struct ControlCashQuickPaymentWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: QuickPaymentRoute.widgetKind, provider: QuickPaymentProvider()) { _ in
            QuickPaymentWidgetView()
        }
        .configurationDisplayName("Pago rápido")
        .description("Registra un pago con tu tarjeta predeterminada. Elige importe, descripción y categoría.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .disfavoredLocations([.standBy], for: [.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemSmall) {
    ControlCashQuickPaymentWidget()
} timeline: {
    QuickPaymentEntry(date: .now)
}

#Preview(as: .systemMedium) {
    ControlCashQuickPaymentWidget()
} timeline: {
    QuickPaymentEntry(date: .now)
}
