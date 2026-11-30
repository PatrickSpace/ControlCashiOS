import SwiftUI

struct CategoriesSettingsScreen: View {
    @ObservedObject var viewModel: CatalogsViewModel
    @State private var editor: CategoryEditorContext?
    @State private var categoryToDelete: Category?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                Text("Las categorías clasifican ingresos y gastos. Solo las categorías de gasto se usan en presupuestos y correos.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Categorías") {
                if viewModel.categories.isEmpty {
                    ContentUnavailableView(
                        "Sin categorías",
                        systemImage: "square.grid.2x2",
                        description: Text("Crea categorías para clasificar tus movimientos.")
                    )
                } else {
                    ForEach(viewModel.categories) { category in
                        Button {
                            editor = CategoryEditorContext(category: category)
                        } label: {
                            categoryRow(category)
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("Eliminar", role: .destructive) {
                                categoryToDelete = category
                            }
                        }
                    }
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
        }
        .navigationTitle("Configurar categorías")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editor = CategoryEditorContext(category: nil)
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $editor) { context in
            CategorySettingsEditor(draft: context.draft) { draft in
                try await viewModel.saveCategory(
                    id: draft.documentId,
                    name: draft.name,
                    type: draft.type,
                    isActive: draft.isActive
                )
            }
        }
        .confirmationDialog(
            "Eliminar categoría",
            isPresented: categoryDeleteBinding,
            titleVisibility: .visible,
            presenting: categoryToDelete
        ) { category in
            Button("Eliminar \(category.name)", role: .destructive) {
                deleteCategory(category)
            }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in
            Text("Puede quedar referenciada por transacciones, presupuestos o reglas de correo anteriores.")
        }
    }

    private func categoryRow(_ category: Category) -> some View {
        HStack(spacing: 12) {
            Image(systemName: category.type == .expense ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                .foregroundStyle(category.type == .expense ? Color.controlDanger : Color.controlSuccess)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text(category.name).font(.headline)
                Text(category.type.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
            Text(category.isActive ? "Activa" : "Inactiva")
                .font(.caption.weight(.semibold))
                .foregroundStyle(category.isActive ? Color.controlSuccess : .secondary)
        }
        .contentShape(Rectangle())
    }

    private var categoryDeleteBinding: Binding<Bool> {
        Binding(
            get: { categoryToDelete != nil },
            set: { if !$0 { categoryToDelete = nil } }
        )
    }

    private func deleteCategory(_ category: Category) {
        Task {
            do {
                try await viewModel.deleteCategory(id: category.id)
                categoryToDelete = nil
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct CategoryEditorContext: Identifiable {
    let id = UUID()
    let draft: CategorySettingsDraft

    init(category: Category?) {
        draft = CategorySettingsDraft(category: category)
    }
}

private struct CategorySettingsDraft {
    let documentId: String?
    var name: String
    var type: CategoryType
    var isActive: Bool

    init(category: Category?) {
        documentId = category?.id
        name = category?.name ?? ""
        type = category?.type ?? .expense
        isActive = category?.isActive ?? true
    }
}

private struct CategorySettingsEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: CategorySettingsDraft
    @State private var errorMessage: String?
    @State private var isSaving = false
    let onSave: (CategorySettingsDraft) async throws -> Void

    init(
        draft: CategorySettingsDraft,
        onSave: @escaping (CategorySettingsDraft) async throws -> Void
    ) {
        _draft = State(initialValue: draft)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Categoría") {
                    TextField("Nombre", text: $draft.name)
                    Picker("Tipo", selection: $draft.type) {
                        ForEach(CategoryType.allCases) { type in
                            Text(type.label).tag(type)
                        }
                    }
                    Toggle("Categoría activa", isOn: $draft.isActive)
                }

                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
            }
            .navigationTitle(draft.documentId == nil ? "Nueva categoría" : "Editar categoría")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }.disabled(isSaving)
                }
            }
        }
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            errorMessage = "Ingresa un nombre."
            return
        }

        draft.name = name
        isSaving = true
        Task {
            do {
                try await onSave(draft)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }
}

struct BudgetsSettingsScreen: View {
    @ObservedObject var viewModel: CatalogsViewModel
    @State private var editor: BudgetEditorContext?
    @State private var budgetToDelete: Budget?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                PlanningSummaryView(catalogs: viewModel)
                NavigationLink("Editar planificación") { PlanningScreen(catalogs: viewModel) }
            }
            Section {
                Text("Cada categoría de gasto puede tener un presupuesto mensual para el periodo actual.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Presupuestos") {
                if viewModel.budgets.isEmpty {
                    ContentUnavailableView(
                        "Sin presupuestos",
                        systemImage: "chart.pie",
                        description: Text("Crea un presupuesto mensual por categoría.")
                    )
                } else {
                    ForEach(viewModel.budgets) { budget in
                        Button {
                            editor = makeEditorContext(budget)
                        } label: {
                            budgetRow(budget)
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("Eliminar", role: .destructive) {
                                budgetToDelete = budget
                            }
                        }
                    }
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
        }
        .navigationTitle("Configurar presupuestos")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editor = makeEditorContext(nil)
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $editor) { context in
            BudgetSettingsEditor(
                draft: context.draft,
                categories: context.categories,
                catalogs: viewModel
            ) { draft in
                guard !viewModel.budgets.contains(where: {
                    draft.isActive && $0.id != draft.documentId && $0.categoryId == draft.categoryId &&
                        $0.applies(month: draft.month, year: draft.year)
                }) else {
                    throw BudgetSettingsError.categoryAlreadyUsed
                }

                try await viewModel.saveBudget(
                    id: draft.documentId,
                    name: draft.name,
                    categoryId: draft.categoryId,
                    limitAmount: draft.limitAmount,
                    isActive: draft.isActive,
                    month: draft.month,
                    year: draft.year
                )
            }
        }
        .confirmationDialog(
            "Eliminar presupuesto",
            isPresented: budgetDeleteBinding,
            titleVisibility: .visible,
            presenting: budgetToDelete
        ) { budget in
            Button("Eliminar \(budget.name)", role: .destructive) {
                deleteBudget(budget)
            }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in
            Text("El historial de transacciones no será modificado.")
        }
    }

    private func budgetRow(_ budget: Budget) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "chart.pie.fill")
                .foregroundStyle(budget.isActive ? Color.controlAccent : .secondary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text(budget.name).font(.headline)
                Text(categoryName(budget.categoryId))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(budget.month)/\(budget.year) · \(MoneyFormatter.string(budget.limitAmount))")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Spacer()
            Text(budget.isActive ? "Activo" : "Inactivo")
                .font(.caption.weight(.semibold))
                .foregroundStyle(budget.isActive ? Color.controlSuccess : .secondary)
        }
        .contentShape(Rectangle())
    }

    private func makeEditorContext(_ budget: Budget?) -> BudgetEditorContext {
        let categories = viewModel.categories.filter { category in
            guard category.type == .expense else { return false }
            let selectedByCurrentBudget = category.id == budget?.categoryId
            return category.isActive || selectedByCurrentBudget
        }
        return BudgetEditorContext(budget: budget, categories: categories)
    }

    private func categoryName(_ categoryId: String) -> String {
        viewModel.categories.first { $0.id == categoryId }?.name ?? "Categoría no disponible"
    }

    private var budgetDeleteBinding: Binding<Bool> {
        Binding(
            get: { budgetToDelete != nil },
            set: { if !$0 { budgetToDelete = nil } }
        )
    }

    private func deleteBudget(_ budget: Budget) {
        Task {
            do {
                try await viewModel.deleteBudget(id: budget.id)
                budgetToDelete = nil
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct BudgetEditorContext: Identifiable {
    let id = UUID()
    let draft: BudgetSettingsDraft
    let categories: [Category]

    init(budget: Budget?, categories: [Category]) {
        draft = BudgetSettingsDraft(budget: budget, defaultCategoryId: categories.first?.id)
        self.categories = categories
    }
}

private struct BudgetSettingsDraft {
    let documentId: String?
    var name: String
    var categoryId: String
    var limitText: String
    var isActive: Bool
    var month: Int
    var year: Int

    var limitAmount: Double {
        Double(limitText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    init(budget: Budget?, defaultCategoryId: String?) {
        documentId = budget?.id
        name = budget?.name ?? ""
        categoryId = budget?.categoryId ?? defaultCategoryId ?? ""
        limitText = budget?.limitAmount.cleanString ?? ""
        isActive = budget?.isActive ?? true
        month = budget?.month ?? Calendar.current.component(.month, from: Date())
        year = budget?.year ?? Calendar.current.component(.year, from: Date())
    }
}

private struct BudgetSettingsEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: BudgetSettingsDraft
    @State private var errorMessage: String?
    @State private var isSaving = false
    let categories: [Category]
    @ObservedObject var catalogs: CatalogsViewModel
    let onSave: (BudgetSettingsDraft) async throws -> Void

    init(
        draft: BudgetSettingsDraft,
        categories: [Category],
        catalogs: CatalogsViewModel,
        onSave: @escaping (BudgetSettingsDraft) async throws -> Void
    ) {
        _draft = State(initialValue: draft)
        self.categories = categories
        self.catalogs = catalogs
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PlanningSummaryView(catalogs: catalogs, month: draft.month, year: draft.year,
                                        excludingBudgetId: draft.documentId,
                                        proposedLimit: draft.isActive && draft.limitAmount.isFinite ? max(draft.limitAmount, 0) : 0)
                }
                Section("Periodo") {
                    Picker("Mes", selection: $draft.month) {
                        ForEach(1...12, id: \.self) { month in
                            Text(Calendar.current.monthSymbols[month - 1].capitalized).tag(month)
                        }
                    }
                    Stepper("Año \(String(draft.year))", value: $draft.year, in: 2000...2100)
                }
                Section("Presupuesto") {
                    TextField("Nombre", text: $draft.name)

                    Picker("Categoría", selection: $draft.categoryId) {
                        Text("Selecciona una categoría").tag("")
                        ForEach(categories) { category in
                            Text(category.name).tag(category.id)
                        }
                    }

                    TextField("Límite mensual", text: $draft.limitText)
                        .keyboardType(.decimalPad)
                    Toggle("Presupuesto activo", isOn: $draft.isActive)
                }

                if categories.isEmpty {
                    Section {
                        Text("Crea una categoría de gasto activa o elimina el presupuesto que ya la utiliza.")
                            .foregroundStyle(.orange)
                    }
                }

                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
            }
            .navigationTitle(draft.documentId == nil ? "Nuevo presupuesto" : "Editar presupuesto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }.disabled(isSaving)
                }
            }
        }
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            errorMessage = "Ingresa un nombre."
            return
        }
        guard !draft.categoryId.isEmpty else {
            errorMessage = "Selecciona una categoría de gasto."
            return
        }
        guard QuickPaymentDraft.parseAmount(draft.limitText) != nil else {
            errorMessage = "Ingresa un límite mayor que cero."
            return
        }

        draft.name = name
        isSaving = true
        Task {
            do {
                try await onSave(draft)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }
}

private enum BudgetSettingsError: LocalizedError {
    case categoryAlreadyUsed

    var errorDescription: String? {
        "Esta categoría ya tiene un presupuesto activo para el mismo mes y año."
    }
}
