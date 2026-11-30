import SwiftUI

struct PlanningScreen: View {
    @ObservedObject var catalogs: CatalogsViewModel
    @State private var editor: PlanningEditorContext?
    @State private var deleting: PlanningEditorContext?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                PlanningSummaryView(catalogs: catalogs)
            }
            Section {
                Text("Los importes activos se repiten cada mes. La planificación es una estimación: registra los cobros y pagos en Transacciones cuando ocurran.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            entriesSection(isIncome: true)
            entriesSection(isIncome: false)
            if let message = errorMessage ?? catalogs.errorMessage {
                Section { Text(message).foregroundStyle(Color.controlWarning) }
            }
        }
        .navigationTitle("Planificación")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Ingreso mensual", systemImage: "arrow.down.circle") {
                        editor = PlanningEditorContext(isIncome: true, entry: nil)
                    }
                    Button("Gasto recurrente", systemImage: "repeat") {
                        editor = PlanningEditorContext(isIncome: false, entry: nil)
                    }
                } label: { Image(systemName: "plus") }
                .accessibilityLabel("Agregar a planificación")
            }
        }
        .sheet(item: $editor) { context in
            PlanningEntryEditor(context: context, catalogs: catalogs)
        }
        .confirmationDialog("Eliminar registro planificado", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) {
                guard let context = deleting, let entry = context.entry else { return }
                Task {
                    do {
                        try await catalogs.deletePlannedEntry(id: entry.id, isIncome: context.isIncome)
                        errorMessage = nil
                    } catch { errorMessage = error.localizedDescription }
                    deleting = nil
                }
            }
            Button("Cancelar", role: .cancel) { deleting = nil }
        } message: {
            Text("Se eliminará de la planificación. Los movimientos registrados se conservarán.")
        }
    }

    private func entriesSection(isIncome: Bool) -> some View {
        let entries = isIncome ? catalogs.monthlyIncomes : catalogs.recurringExpenses
        return Section(isIncome ? "Ingresos mensuales previstos" : "Gastos recurrentes") {
            if entries.isEmpty {
                Text(isIncome ? "Agrega los ingresos que esperas recibir cada mes." : "Agrega alquiler, servicios, suscripciones y otros gastos fijos.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(entries) { entry in
                Button {
                    editor = PlanningEditorContext(isIncome: isIncome, entry: entry)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(entry.description).font(.headline)
                            Spacer()
                            Text(MoneyFormatter.string(entry.monthlyAmount)).font(.subheadline.weight(.semibold))
                        }
                        Text("\(MoneyFormatter.string(entry.amount)) · \(entry.frequency.label) · \(entry.isActive ? "Activo" : "Inactivo")")
                            .font(.caption).foregroundStyle(.secondary)
                        Text(isIncome ? "Equivalente mensual" : "\(entry.kind.label) · Equivalente mensual")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.primary)
                    .opacity(entry.isActive ? 1 : 0.55)
                }
                .buttonStyle(.plain)
                .swipeActions {
                    Button("Eliminar", role: .destructive) {
                        deleting = PlanningEditorContext(isIncome: isIncome, entry: entry)
                    }
                }
            }
            Button(isIncome ? "Agregar ingreso" : "Agregar gasto recurrente", systemImage: "plus.circle") {
                editor = PlanningEditorContext(isIncome: isIncome, entry: nil)
            }
        }
    }
}

struct PlanningSummaryView: View {
    @ObservedObject var catalogs: CatalogsViewModel
    var month = Calendar.current.component(.month, from: Date())
    var year = Calendar.current.component(.year, from: Date())
    var excludingBudgetId: String? = nil
    var proposedLimit: Double = 0

    private var summary: PlanningSummary {
        PlanningSummary(incomes: catalogs.monthlyIncomes, expenses: catalogs.recurringExpenses,
                        budgets: catalogs.budgets, month: month, year: year, excludingBudgetId: excludingBudgetId)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Disponible para presupuestar").font(.headline)
            if !catalogs.isPlanningLoaded {
                if let error = catalogs.errorMessage {
                    Text(error).font(.footnote).foregroundStyle(Color.controlWarning)
                } else {
                    ProgressView("Cargando planificación…")
                }
            } else {
                amountRow("Ingresos previstos", summary.income)
                amountRow("Gastos fijos mensualizados", summary.fixedExpenses)
                Divider()
                amountRow("Ingresos menos gastos fijos", summary.available, highlight: true)
                amountRow("Asignado a presupuestos", summary.allocated)
                amountRow("Por asignar", summary.unallocated - proposedLimit, highlight: true)
                if summary.available < 0 {
                    Text("Los gastos fijos superan los ingresos previstos.")
                        .font(.caption).foregroundStyle(Color.controlWarning)
                } else if summary.unallocated - proposedLimit < 0 {
                    Text("Los presupuestos superan el monto disponible de tu planificación.")
                        .font(.caption).foregroundStyle(Color.controlWarning)
                }
                if catalogs.monthlyIncomes.isEmpty {
                    Text("Registra tus ingresos previstos en Planificación para calcular tu margen mensual.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func amountRow(_ title: String, _ amount: Double, highlight: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.subheadline)
            Spacer()
            Text(MoneyFormatter.string(amount))
                .font(highlight ? .headline : .subheadline)
                .foregroundStyle(amount < 0 ? Color.controlDanger : (highlight ? Color.controlAccent : .primary))
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct PlanningEditorContext: Identifiable {
    let id = UUID()
    let isIncome: Bool
    let entry: PlannedEntry?
}

private struct PlanningEntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    let context: PlanningEditorContext
    @ObservedObject var catalogs: CatalogsViewModel
    @State private var description: String
    @State private var amountText: String
    @State private var frequency: RecurrenceFrequency
    @State private var kind: RecurringExpenseKind
    @State private var isActive: Bool
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(context: PlanningEditorContext, catalogs: CatalogsViewModel) {
        self.context = context
        self.catalogs = catalogs
        _description = State(initialValue: context.entry?.description ?? "")
        _amountText = State(initialValue: context.entry?.amount.cleanString ?? "")
        _frequency = State(initialValue: context.entry?.frequency ?? .monthly)
        _kind = State(initialValue: context.entry?.kind ?? .necessary)
        _isActive = State(initialValue: context.entry?.isActive ?? true)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(context.isIncome ? "Ingreso previsto" : "Gasto recurrente") {
                    TextField("Descripción", text: $description)
                    TextField("Importe", text: $amountText).keyboardType(.decimalPad)
                    Picker("Frecuencia", selection: $frequency) {
                        ForEach(RecurrenceFrequency.allCases) { Text($0.label).tag($0) }
                    }
                    if !context.isIncome {
                        Picker("Tipo", selection: $kind) {
                            ForEach(RecurringExpenseKind.allCases) { Text($0.label).tag($0) }
                        }
                    }
                    Toggle("Activo cada mes", isOn: $isActive)
                }
                Section("Equivalente mensual") {
                    Text(MoneyFormatter.string(frequency.monthlyAmount(QuickPaymentDraft.parseAmount(amountText) ?? 0)))
                        .font(.title2.weight(.semibold))
                    Text("Se calcula con la frecuencia elegida y se usa para el monto disponible para presupuestar.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let errorMessage { Section { Text(errorMessage).foregroundStyle(.red) } }
            }
            .disabled(isSaving)
            .navigationTitle(context.entry == nil ? "Nuevo registro" : "Editar registro")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isSaving)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() }.disabled(isSaving) }
                ToolbarItem(placement: .confirmationAction) { Button("Guardar", action: save).disabled(isSaving) }
            }
        }
    }

    private func save() {
        guard let amount = QuickPaymentDraft.parseAmount(amountText) else {
            errorMessage = "Ingresa un importe positivo con un máximo de dos decimales."
            return
        }
        isSaving = true
        Task {
            do {
                try await catalogs.savePlannedEntry(id: context.entry?.id, isIncome: context.isIncome,
                    description: description, amount: amount, frequency: frequency, kind: kind, isActive: isActive)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }
}
