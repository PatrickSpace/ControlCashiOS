import SwiftUI
import UserNotifications

struct QuickPaymentView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: QuickPaymentViewModel
    @ObservedObject var catalogs: CatalogsViewModel
    @State private var amountText = ""
    @State private var description = ""
    @State private var categoryId = ""
    @State private var isRecurring = false
    @FocusState private var focusedField: Field?

    private enum Field { case amount, description }
    private var selectedCard: CreditCard? {
        catalogs.cards.first { $0.id == model.defaultCardId && $0.isActive }
    }
    private var expenseCategories: [Category] {
        catalogs.categories.filter { $0.isActive && $0.type == .expense }
    }
    private var selectedCategory: Category? {
        expenseCategories.first { $0.id == categoryId }
    }
    private var categorySelection: Binding<String> {
        Binding(get: { selectedCategory?.id ?? "" }, set: { categoryId = $0 })
    }
    private var canSave: Bool {
        selectedCard != nil && selectedCategory != nil && QuickPaymentDraft.parseAmount(amountText) != nil &&
        !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && description.count <= 180
    }

    var body: some View {
        NavigationStack {
            ZStack {
                ControlCashBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if let receipt = model.receipt {
                            confirmation(receipt)
                        } else if let pending = model.pending {
                            pendingPayment(pending)
                        } else {
                            editor
                        }
                        if let error = model.errorMessage {
                            Label(error, systemImage: "exclamationmark.triangle")
                                .font(.subheadline)
                                .foregroundStyle(Color.controlWarning)
                                .accessibilityIdentifier("quickPayment.error")
                        }
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Pago rápido")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.receipt == nil ? "Cerrar" : "Listo") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Listo") { focusedField = nil }
                }
            }
            .tint(.controlAccent)
            .preferredColorScheme(.dark)
        }
        .onAppear {
            if let pending = model.pending {
                amountText = pending.amount.cleanString
                description = pending.description
                categoryId = pending.categoryId ?? ""
                isRecurring = pending.isRecurring ?? false
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 20) {
            Label("Registra tu pago", systemImage: "creditcard.fill")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(.white)

            QuickPaymentCardPicker(model: model, catalogs: catalogs)

            ControlPanel {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Importe · \(selectedCard?.currency ?? "PEN")")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.7))
                    TextField("0.00", text: $amountText)
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .amount)
                        .accessibilityLabel("Importe")
                        .accessibilityIdentifier("quickPayment.amount")
                    Divider().overlay(.white.opacity(0.12))
                    TextField("Descripción del pago", text: $description, axis: .vertical)
                        .lineLimit(2...4)
                        .textInputAutocapitalization(.sentences)
                        .focused($focusedField, equals: .description)
                        .accessibilityIdentifier("quickPayment.description")
                    if description.count > 180 {
                        Text("Máximo 180 caracteres")
                            .font(.caption).foregroundStyle(Color.controlWarning)
                    }
                }
                .foregroundStyle(.white)
            }
            categoryPicker
            Toggle("Gasto recurrente", isOn: $isRecurring)
                .foregroundStyle(.white)
            Label("Se registrará con la fecha de hoy", systemImage: "calendar")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))

            Button {
                focusedField = nil
                Task {
                    await model.submit(amountText: amountText, description: description,
                                       card: selectedCard, category: selectedCategory, isRecurring: isRecurring)
                }
            } label: {
                Label("Registrar pago", systemImage: "plus.circle.fill")
                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(Color.controlInk)
            .disabled(!canSave)
            .accessibilityIdentifier("quickPayment.save")

            QuickPaymentNotificationSettings()
        }
    }

    private var categoryPicker: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 10) {
                Label("Categoría", systemImage: "tag")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.7))
                if !catalogs.areCategoriesLoaded && catalogs.errorMessage == nil {
                    ProgressView("Cargando categorías…").tint(.controlAccent)
                } else if expenseCategories.isEmpty {
                    Text(catalogs.errorMessage ?? "Agrega una categoría de gasto activa en Configuración → Categorías para registrar el pago.")
                        .font(.subheadline).foregroundStyle(Color.controlWarning)
                } else {
                    Picker("Categoría", selection: categorySelection) {
                        Text("Elegir categoría").tag("")
                        ForEach(expenseCategories) { category in
                            Text(category.name).tag(category.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .tint(.controlAccent)
                    .accessibilityIdentifier("quickPayment.category")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func pendingPayment(_ draft: QuickPaymentDraft) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            paymentSummary(draft, symbol: "clock.arrow.circlepath", title: "Confirmando tu pago")
            Text("El registro está conservado en este iPhone. Puedes cerrar esta pantalla y volver a abrir el widget para comprobarlo o reintentar.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.7))
            if model.isSaving {
                ProgressView("Esperando confirmación…")
                    .tint(.controlAccent).foregroundStyle(.white)
            } else {
                Button("Reintentar registro") { Task { await model.retry() } }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("quickPayment.retry")
            }
        }
    }

    private func confirmation(_ draft: QuickPaymentDraft) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            paymentSummary(draft, symbol: "checkmark.circle.fill", title: "Pago registrado")
            Text(model.notificationMessage ?? "La confirmación se envió a tus notificaciones.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.7))
            Button("Listo") { dismiss() }
                .buttonStyle(.borderedProminent)
        }
        .accessibilityIdentifier("quickPayment.success")
    }

    private func paymentSummary(_ draft: QuickPaymentDraft, symbol: String, title: String) -> some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 14) {
                Label(title, systemImage: symbol)
                    .font(.headline).foregroundStyle(Color.controlAccent)
                Text(draft.formattedAmount)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                Text(draft.description).font(.title3)
                Label(draft.cardName, systemImage: "creditcard")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.7))
                if let categoryName = draft.categoryName {
                    Label(categoryName, systemImage: "tag")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.7))
                }
                Text(draft.date).font(.caption).foregroundStyle(.white.opacity(0.6))
                if draft.isRecurring == true {
                    Label("Gasto recurrente", systemImage: "repeat").font(.caption)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct QuickPaymentCardPicker: View {
    @ObservedObject var model: QuickPaymentViewModel
    @ObservedObject var catalogs: CatalogsViewModel

    private var activeCards: [CreditCard] { catalogs.cards.filter(\.isActive) }
    private var selection: Binding<String> {
        Binding(get: {
            activeCards.contains { $0.id == model.defaultCardId } ? model.defaultCardId : ""
        }, set: model.selectDefaultCard)
    }

    var body: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 10) {
                Label("Tarjeta predeterminada", systemImage: "creditcard")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.7))
                if !catalogs.areCardsLoaded && catalogs.errorMessage == nil {
                    ProgressView("Cargando tarjetas…").tint(.controlAccent)
                } else if activeCards.isEmpty {
                    Text(catalogs.errorMessage ?? "Agrega una tarjeta activa en Configuración → Tarjetas para comenzar.")
                        .font(.subheadline).foregroundStyle(Color.controlWarning)
                } else {
                    Picker("Tarjeta predeterminada", selection: selection) {
                        Text("Elegir tarjeta").tag("")
                        ForEach(activeCards) { card in
                            Text("\(card.name)\(card.lastFour.map { " · ••" + $0 } ?? "") · \(card.currency ?? "PEN")")
                                .tag(card.id)
                        }
                    }
                    .labelsHidden().tint(.controlAccent)
                    .accessibilityIdentifier("quickPayment.card")
                    Text("Se usará en tus próximos pagos rápidos.")
                        .font(.caption).foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct QuickPaymentNotificationSettings: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var status: UNAuthorizationStatus?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Confirmación local", systemImage: "bell.badge")
                .font(.subheadline.weight(.semibold))
            Text("Recibe el importe y la descripción cuando el pago se haya registrado.")
                .font(.caption).foregroundStyle(.white.opacity(0.65))
            if status == .notDetermined {
                Button("Activar notificaciones") {
                    Task {
                        do {
                            _ = try await LocalPaymentNotifications.shared.requestAuthorization()
                            await refresh()
                        } catch { errorMessage = error.localizedDescription }
                    }
                }
            } else if status == .denied {
                Button("Permitir notificaciones en Ajustes") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            } else if status != nil {
                Label("Notificaciones permitidas", systemImage: "checkmark.circle")
                    .font(.caption).foregroundStyle(Color.controlAccent)
            }
            if let errorMessage { Text(errorMessage).font(.caption).foregroundStyle(Color.controlWarning) }
        }
        .foregroundStyle(.white)
        .task { await refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refresh() } }
        }
    }

    private func refresh() async {
        status = await LocalPaymentNotifications.shared.authorizationStatus()
    }
}
