import SwiftUI
import UIKit

struct GmailScreen: View {
    @Environment(\.openURL) private var openURL
    @ObservedObject var viewModel: GmailViewModel
    @ObservedObject var authViewModel: AuthViewModel
    @ObservedObject private var gmailPush = GmailPushNotifications.shared
    let accounts: [Account]
    let cards: [CreditCard]
    let categories: [Category]

    @State private var selectedEmail: GmailExpensePreview?
    @State private var showingDisconnectConfirmation = false
    @State private var previewFilter: GmailPreviewFilter = .all

    private var expenseCategories: [Category] {
        categories.filter { $0.isActive && $0.type == .expense }
    }

    private var activeCategoryIds: Set<String> { Set(expenseCategories.map(\.id)) }

    private var missingCategoryCount: Int {
        viewModel.importablePreviews.filter {
            !activeCategoryIds.contains(viewModel.categorySelections[$0.id] ?? "")
        }.count
    }

    private func filteredPreviews(_ previews: [GmailExpensePreview], by filter: GmailPreviewFilter) -> [GmailExpensePreview] {
        previews.filter { filter.matches($0, categorySelections: viewModel.categorySelections, activeCategoryIds: activeCategoryIds) }
    }

    var body: some View {
        ZStack {
            ControlCashBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    connectionPanel
                    rulesPanel
                    queryPanel

                    if let result = viewModel.result {
                        resultsSummary(result)
                        previewsPanel(result.previews)
                    }
                }
                .padding(18)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Correos")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.refreshConnection()
        }
        .sheet(item: $selectedEmail) { preview in
            GmailEmailHTMLView(preview: preview) {
                try await viewModel.loadEmailBody(messageId: preview.id)
            }
        }
        .confirmationDialog(
            "Desconectar Gmail",
            isPresented: $showingDisconnectConfirmation,
            titleVisibility: .visible
        ) {
            Button("Desconectar", role: .destructive) {
                Task { await viewModel.disconnect() }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("La sincronización automática se detendrá hasta que vuelvas a autorizar Gmail.")
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            RoundedIcon(systemName: "envelope.badge", color: .controlAccent, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text("Correos")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                Text("Revisa los gastos detectados antes de importarlos")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.68))
            }
        }
    }

    private var connectionPanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    RoundedIcon(
                        systemName: viewModel.connection.connected ? "checkmark.icloud" : "icloud.slash",
                        color: viewModel.connection.connected ? .controlSuccess : .controlWarning,
                        size: 42
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(viewModel.connection.connected ? "Gmail conectado" : "Conecta Gmail")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text(connectionCaption)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    Spacer()
                    if viewModel.isLoadingConnection || viewModel.isAuthorizing {
                        ProgressView().tint(.white)
                    }
                }

                if viewModel.connection.connected {
                    Button("Desconectar", role: .destructive) {
                        showingDisconnectConfirmation = true
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button("Autorizar Gmail") {
                        authorizeGmail()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isAuthorizing)
                }

                if let message = viewModel.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(Color.controlWarning)
                }

                if let message = viewModel.successMessage {
                    Label(message, systemImage: "checkmark.circle")
                        .font(.caption)
                        .foregroundStyle(Color.controlSuccess)
                }

                if viewModel.connection.connected || gmailPush.isEnabled || gmailPush.status == .removalFailed {
                    Divider()
                    notificationSettings
                }
            }
        }
    }

    private var notificationSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Notificaciones de sincronización", systemImage: "bell")
                .font(.headline)
                .foregroundStyle(.white)
            Text("Recibe un aviso en este dispositivo cuando termine cada sincronización automática de Gmail.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.68))

            switch gmailPush.status {
            case .registered:
                Label("Activadas en este dispositivo", systemImage: "checkmark.circle")
                    .foregroundStyle(Color.controlSuccess)
            case .registering:
                ProgressView("Registrando el dispositivo…").tint(.white)
            case .permissionDenied:
                Button("Permitir notificaciones en Ajustes") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.bordered)
            case .failed:
                Text("No se pudo registrar el dispositivo.")
                    .foregroundStyle(Color.controlWarning)
                if gmailPush.isEnabled {
                    Button("Reintentar registro") { Task { await gmailPush.refresh() } }
                        .buttonStyle(.bordered)
                }
            case .removalFailed:
                Text("No se pudo dar de baja el dispositivo. Vuelve a intentarlo.")
                    .foregroundStyle(Color.controlWarning)
            case .disabled:
                EmptyView()
            }

            if gmailPush.isEnabled || gmailPush.status == .removalFailed {
                Button("Desactivar notificaciones") { Task { await gmailPush.disable() } }
                    .buttonStyle(.bordered)
            } else {
                Button("Activar notificaciones") { Task { await gmailPush.enable() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(gmailPush.status == .registering)
            }
        }
    }

    private var rulesPanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text("Configuración")
                    .font(.headline)
                    .foregroundStyle(.white)

                NavigationLink {
                    GmailFilterRulesScreen(accounts: accounts, cards: cards)
                } label: {
                    settingsRow(
                        title: "Reglas de filtrado",
                        caption: "Remitente, asunto y tarjeta o cuenta",
                        icon: "line.3.horizontal.decrease.circle"
                    )
                }
                .buttonStyle(.plain)

                NavigationLink {
                    GmailCategoryRulesScreen(categories: expenseCategories)
                } label: {
                    settingsRow(
                        title: "Reglas de categorías",
                        caption: "Asigna categorías a comercios conocidos",
                        icon: "tag"
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func settingsRow(title: String, caption: String, icon: String) -> some View {
        HStack(spacing: 12) {
            RoundedIcon(systemName: icon, color: .controlAccent, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Text(caption).font(.caption).foregroundStyle(.white.opacity(0.62))
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.45))
        }
        .padding(10)
        .background(Color.controlListItem, in: RoundedRectangle(cornerRadius: 12))
    }

    private var queryPanel: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 14) {
                Text("Periodo de consulta")
                    .font(.headline)
                    .foregroundStyle(.white)

                Stepper(value: $viewModel.days, in: 1...60) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(viewModel.days) \(viewModel.days == 1 ? "día" : "días")")
                            .foregroundStyle(.white)
                        Text("Últimas \(viewModel.days * 24) horas")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.62))
                    }
                }

                Button {
                    Task { await viewModel.preparePreview() }
                } label: {
                    Label("Preparar vista previa", systemImage: "doc.text.magnifyingglass")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!viewModel.connection.connected || viewModel.isPreparing)

                if viewModel.isPreparing {
                    ProgressView("Analizando correos…")
                        .tint(.controlAccent)
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
        }
    }

    private func resultsSummary(_ result: GmailExpenseImportResult) -> some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 10) {
                Text(result.previewOnly ? "Vista previa" : "Resultado de importación")
                    .font(.headline)
                    .foregroundStyle(.white)

                Text("\(result.matched) coincidencias · \(result.ready) listas · \(result.duplicates) duplicadas")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))

                if result.truncated {
                    Label("Quedan \(result.remaining) correos sin analizar.", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(Color.controlWarning)
                }

                if result.previewOnly && !viewModel.importablePreviews.isEmpty {
                    Button {
                        Task { await viewModel.importPreparedTransactions() }
                    } label: {
                        Label(
                            "Importar \(viewModel.importablePreviews.count)",
                            systemImage: "square.and.arrow.down"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!viewModel.canImport || missingCategoryCount > 0 || viewModel.isImporting)

                    if missingCategoryCount > 0 {
                        Text("Falta elegir una categoría válida en \(missingCategoryCount) transacciones.")
                            .font(.caption).foregroundStyle(Color.controlWarning)
                    }
                    if previewFilter != .all {
                        Text("Importar incluye todas las transacciones preparadas, también las ocultas por el filtro.")
                            .font(.caption).foregroundStyle(.white.opacity(0.68))
                    }
                }
            }
        }
    }

    private func previewsPanel(_ previews: [GmailExpensePreview]) -> some View {
        let visiblePreviews = filteredPreviews(previews, by: previewFilter)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Correos analizados")
                .font(.headline)
                .foregroundStyle(.white)

            ControlPanel {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Mostrar", selection: $previewFilter) {
                        ForEach(GmailPreviewFilter.allCases) { filter in
                            Text("\(filter.label) (\(filteredPreviews(previews, by: filter).count))").tag(filter)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(.controlAccent)
                    .accessibilityIdentifier("gmail.previewFilter")
                    Text("\(visiblePreviews.count) de \(previews.count) correos analizados")
                        .font(.caption).foregroundStyle(.white.opacity(0.68))
                    if previewFilter == .lowAIConfidence {
                        Text("Sugerencias originales de IA con confianza baja en la categoría.")
                            .font(.caption).foregroundStyle(.white.opacity(0.68))
                    }
                }
                .foregroundStyle(.white)
            }

            if visiblePreviews.isEmpty {
                Text(previews.isEmpty ? "Ningún correo coincide con tus reglas activas." : "No hay transacciones para este filtro.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.68))
                    .frame(maxWidth: .infinity)
                    .padding(24)
                    .background(Color.controlPanel, in: RoundedRectangle(cornerRadius: 16))
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(visiblePreviews) { preview in
                        previewCard(preview)
                    }
                }
            }
        }
    }

    private func previewCard(_ preview: GmailExpensePreview) -> some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(preview.transaction?.merchant ?? preview.subject)
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text(preview.transaction?.bank ?? preview.from)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.62))
                    }
                    Spacer()
                    statusBadge(preview.status)
                }

                if let transaction = preview.transaction {
                    HStack {
                        Text(formatAmount(transaction.amount, currency: transaction.currency))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text(formatTransactionDate(transaction))
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.68))
                    }
                }

                if preview.canChooseCategory {
                    Picker("Categoría", selection: categoryBinding(for: preview.id)) {
                        Text("Selecciona una categoría").tag("")
                        ForEach(expenseCategories) { category in
                            Text(category.name).tag(category.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(.controlAccent)
                } else if let category = preview.category {
                    Label(category.name, systemImage: "tag")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                }

                if preview.category?.source.lowercased() == "ai", preview.category?.confidence.lowercased() == "low" {
                    Label("Sugerencia original de IA: confianza baja", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(Color.controlWarning)
                }

                HStack {
                    Text(preview.matchedRule?.name ?? "Sin regla")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.58))
                    Spacer()
                    Button("Ver correo") { selectedEmail = preview }
                        .font(.caption.weight(.semibold))
                }
            }
        }
    }

    private func statusBadge(_ status: String) -> some View {
        Text(statusLabel(status))
            .font(.caption2.weight(.bold))
            .foregroundStyle(statusColor(status))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(statusColor(status).opacity(0.15), in: Capsule())
    }

    private func categoryBinding(for previewId: String) -> Binding<String> {
        Binding(
            get: { viewModel.categorySelections[previewId] ?? "" },
            set: { viewModel.categorySelections[previewId] = $0 }
        )
    }

    private var connectionCaption: String {
        if viewModel.connection.requiresReauthorization { return "La autorización venció; conecta Gmail nuevamente." }
        if let email = viewModel.connection.email { return email }
        return "Una autorización sirve para web, iOS y el scheduler."
    }

    private func authorizeGmail() {
        Task {
            do {
                let code = try await authViewModel.requestGmailServerAuthorizationCode()
                await viewModel.connect(serverAuthCode: code)
            } catch {
                viewModel.errorMessage = error.localizedDescription
            }
        }
    }

    private func formatAmount(_ amount: Double, currency: String) -> String {
        MoneyFormatter.string(amount, currency: currency == "USD" ? "USD" : "PEN")
    }

    private func formatTransactionDate(_ transaction: GmailTransactionDraft) -> String {
        let time = transaction.time.map { " · \($0.prefix(5))" } ?? ""
        return "\(transaction.date)\(time)"
    }

    private func statusLabel(_ status: String) -> String {
        switch status {
        case "ready": return "Listo"
        case "imported": return "Importado"
        case "duplicate": return "Ya importado"
        case "missing-association": return "Sin asociación"
        case "needs-review": return "Revisar"
        case "needs-category-review": return "Revisar categoría"
        case "missing-category": return "Sin categoría"
        case "category-classification-error": return "Error de categoría"
        case "missing-fields": return "Datos incompletos"
        default: return "No compatible"
        }
    }

    private func statusColor(_ status: String) -> Color {
        switch status {
        case "ready", "imported": return .controlSuccess
        case "duplicate": return .controlAccent
        case "missing-association", "needs-review", "needs-category-review": return .controlWarning
        default: return .controlDanger
        }
    }
}
