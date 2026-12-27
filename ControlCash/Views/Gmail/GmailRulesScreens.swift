import SwiftUI
import FirebaseFunctions

struct GmailFilterRulesScreen: View {
    let accounts: [Account]
    let cards: [CreditCard]

    @State private var rules: [GmailFilterRule] = []
    @State private var draft: GmailFilterRule?
    @State private var isLoading = false
    @State private var errorMessage: String?
    private let service = GmailService()

    var body: some View {
        List {
            Section {
                Text("Las reglas se evalúan por prioridad. La primera coincidencia define la tarjeta o cuenta del gasto.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Reglas") {
                if isLoading && rules.isEmpty {
                    ProgressView("Cargando reglas…")
                } else if rules.isEmpty {
                    ContentUnavailableView(
                        "Sin reglas",
                        systemImage: "line.3.horizontal.decrease.circle",
                        description: Text("Crea una regla para detectar correos transaccionales.")
                    )
                } else {
                    ForEach(rules) { rule in
                        Button {
                            draft = rule
                        } label: {
                            filterRuleRow(rule)
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete(perform: deleteRules)
                    .onMove(perform: moveRules)
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
        }
        .navigationTitle("Reglas de filtrado")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    var newRule = GmailFilterRule.empty
                    newRule.priority = (rules.map(\.priority).max() ?? 0) + 10
                    draft = newRule
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .task { await loadRules() }
        .sheet(item: $draft) { rule in
            GmailFilterRuleEditor(rule: rule, accounts: accounts, cards: cards) { savedRule in
                try await service.saveFilterRule(savedRule)
                await loadRules()
            }
        }
    }

    private func filterRuleRow(_ rule: GmailFilterRule) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: rule.enabled ? "checkmark.circle.fill" : "pause.circle")
                .foregroundStyle(rule.enabled ? Color.controlSuccess : .secondary)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(rule.name).font(.headline)
                    Spacer()
                    Text("#\(rule.priority)").font(.caption).foregroundStyle(.secondary)
                }
                Text(senderSummary(rule))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Text(subjectSummary(rule))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Label(associationSummary(rule), systemImage: rule.associationType == "card" ? "creditcard" : "wallet.pass")
                    .font(.caption)
            }
        }
        .contentShape(Rectangle())
    }

    private func loadRules() async {
        isLoading = true
        defer { isLoading = false }
        do {
            rules = try await service.listFilterRules()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteRules(at offsets: IndexSet) {
        let deleted = offsets.map { rules[$0] }
        rules.remove(atOffsets: offsets)
        Task {
            do {
                for rule in deleted { try await service.deleteFilterRule(id: rule.id) }
            } catch {
                errorMessage = error.localizedDescription
                await loadRules()
            }
        }
    }

    private func moveRules(from source: IndexSet, to destination: Int) {
        rules.move(fromOffsets: source, toOffset: destination)
        Task {
            do {
                try await service.reorderFilterRules(rules)
                await loadRules()
            } catch {
                errorMessage = error.localizedDescription
                await loadRules()
            }
        }
    }

    private func senderSummary(_ rule: GmailFilterRule) -> String {
        (rule.senderEmails + rule.senderDomains).joined(separator: ", ")
    }

    private func subjectSummary(_ rule: GmailFilterRule) -> String {
        rule.useExactSubject
            ? "Asunto exacto: \(rule.exactSubject)"
            : "Contiene: \(rule.subjectIncludesAny.joined(separator: ", "))"
    }

    private func associationSummary(_ rule: GmailFilterRule) -> String {
        if rule.associationType == "card" {
            return cards.first { $0.id == rule.associationId }.map { "\($0.name) · \($0.bank)" } ?? "Tarjeta no disponible"
        }
        if rule.associationType == "account" {
            return accounts.first { $0.id == rule.associationId }?.name ?? "Cuenta no disponible"
        }
        return "Sin asociación"
    }
}

private struct GmailFilterRuleEditor: View {
    @State private var rule: GmailFilterRule
    @State private var errorMessage: String?
    @State private var isSaving = false
    let accounts: [Account]
    let cards: [CreditCard]
    let onSave: (GmailFilterRule) async throws -> Void
    @Environment(\.dismiss) private var dismiss

    init(
        rule: GmailFilterRule,
        accounts: [Account],
        cards: [CreditCard],
        onSave: @escaping (GmailFilterRule) async throws -> Void
    ) {
        _rule = State(initialValue: rule)
        self.accounts = accounts
        self.cards = cards
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Regla") {
                    TextField("Nombre", text: $rule.name)
                    TextField("Banco (opcional)", text: $rule.bank)
                    Toggle("Regla activa", isOn: $rule.enabled)
                }

                Section("Remitente") {
                    TextField("Correos separados por coma", text: listBinding(\.senderEmails))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Dominios separados por coma", text: listBinding(\.senderDomains))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("Asunto") {
                    Toggle("Usar asunto exacto", isOn: $rule.useExactSubject)
                    if rule.useExactSubject {
                        TextField("Asunto exacto", text: $rule.exactSubject, axis: .vertical)
                    } else {
                        TextField("Contiene alguna palabra o frase", text: listBinding(\.subjectIncludesAny), axis: .vertical)
                        TextField("Excluir si contiene", text: listBinding(\.subjectExcludesAny), axis: .vertical)
                    }
                }

                Section("Asociación") {
                    Picker("Asociar a", selection: associationTypeBinding) {
                        Text("Sin asociación").tag("none")
                        Text("Tarjeta de crédito").tag("card")
                        Text("Cuenta").tag("account")
                    }

                    if rule.associationType == "card" {
                        Picker("Tarjeta", selection: associationIdBinding) {
                            Text("Selecciona una tarjeta").tag("")
                            ForEach(cards.filter(\.isActive)) { card in
                                Text("\(card.name) · \(card.bank)").tag(card.id)
                            }
                        }
                    } else if rule.associationType == "account" {
                        Picker("Cuenta", selection: associationIdBinding) {
                            Text("Selecciona una cuenta").tag("")
                            ForEach(accounts.filter(\.isActive)) { account in
                                Text(account.name).tag(account.id)
                            }
                        }
                    }
                }

                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
            }
            .navigationTitle(rule.id.isEmpty ? "Nueva regla" : "Editar regla")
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

    private var associationTypeBinding: Binding<String> {
        Binding(
            get: { rule.associationType ?? "none" },
            set: {
                rule.associationType = $0 == "none" ? nil : $0
                rule.associationId = nil
            }
        )
    }

    private var associationIdBinding: Binding<String> {
        Binding(get: { rule.associationId ?? "" }, set: { rule.associationId = $0.nilIfEmpty })
    }

    private func listBinding(_ keyPath: WritableKeyPath<GmailFilterRule, [String]>) -> Binding<String> {
        Binding(
            get: { rule[keyPath: keyPath].joined(separator: ", ") },
            set: { rule[keyPath: keyPath] = splitList($0) }
        )
    }

    private func splitList(_ value: String) -> [String] {
        value.components(separatedBy: CharacterSet(charactersIn: ",\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func save() {
        errorMessage = validate()
        guard errorMessage == nil else { return }
        isSaving = true
        Task {
            do {
                rule.senderEmails = rule.senderEmails.map { $0.lowercased() }
                rule.senderDomains = rule.senderDomains.map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "@")) }
                try await onSave(rule)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }

    private func validate() -> String? {
        if rule.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Ingresa un nombre." }
        if rule.senderEmails.isEmpty && rule.senderDomains.isEmpty { return "Agrega un correo o dominio remitente." }
        if rule.useExactSubject && rule.exactSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Ingresa el asunto exacto."
        }
        if !rule.useExactSubject && rule.subjectIncludesAny.isEmpty { return "Agrega una palabra o frase del asunto." }
        if rule.associationType != nil && rule.associationId == nil { return "Selecciona la tarjeta o cuenta asociada." }
        return nil
    }
}

struct GmailCategoryRulesScreen: View {
    let categories: [Category]
    @State private var rules: [GmailCategoryRule] = []
    @State private var draft: GmailCategoryRule?
    @State private var isLoading = false
    @State private var errorMessage: String?
    private let service = GmailService()
    @State private var aiSettings: GmailAiConsentSettings?
    @State private var aiBusy = false
    @State private var aiError: String?

    var body: some View {
        List {
            Section {
                Text("Las reglas tienen prioridad. La IA es opcional; también puedes seleccionar una categoría manualmente.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Categorización con IA") {
                Text("Si no coincide ninguna regla, ControlCash puede enviar a OpenAI el nombre del comercio y las etiquetas de tus categorías de gasto para sugerir una categoría. No se envían importes, tarjetas, cuentas, fechas, correos completos ni identificadores. También se aplica en la sincronización programada. Los resultados dudosos requieren revisión. OpenAI puede conservar registros de seguridad hasta 30 días, salvo excepciones aplicables.")
                    .font(.footnote)
                if let aiError {
                    Text(aiError).font(.footnote).foregroundStyle(.orange)
                }
                if aiBusy {
                    ProgressView()
                } else if let settings = aiSettings {
                    Text(settings.available ? "Servicio disponible" : "Servicio todavía no disponible")
                        .font(.caption).foregroundStyle(.secondary)
                    if settings.enabled {
                        Button("Retirar consentimiento", role: .destructive) {
                            Task { await saveAiConsent(false, version: settings.version) }
                        }
                    } else if settings.available && settings.connected && settings.version == "2026-12-v1" {
                        Button("Acepto compartir estos datos con OpenAI") {
                            Task { await saveAiConsent(true, version: "2026-12-v1") }
                        }
                    } else if settings.version != "2026-12-v1" {
                        Text("Actualiza la app para revisar el consentimiento vigente.")
                            .font(.caption)
                    } else if !settings.connected {
                        Text("Conecta Gmail desde Correos primero.")
                            .font(.caption)
                    }
                } else {
                    Button("Comprobar disponibilidad") { Task { await loadAiSettings() } }
                }
            }

            Section("Reglas") {
                if isLoading && rules.isEmpty {
                    ProgressView("Cargando reglas…")
                } else if rules.isEmpty {
                    ContentUnavailableView(
                        "Sin reglas",
                        systemImage: "tag",
                        description: Text("Crea reglas para comercios frecuentes.")
                    )
                } else {
                    ForEach(rules) { rule in
                        Button { draft = rule } label: { categoryRuleRow(rule) }
                            .buttonStyle(.plain)
                    }
                    .onDelete(perform: deleteRules)
                }
            }

            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(.orange) }
            }
        }
        .navigationTitle("Reglas de categorías")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    var rule = GmailCategoryRule.empty
                    rule.priority = (rules.map(\.priority).max() ?? 90) + 10
                    rule.categoryId = categories.first?.id ?? ""
                    draft = rule
                } label: { Image(systemName: "plus") }
            }
        }
        .task {
            await loadRules()
            await loadAiSettings()
        }
        .sheet(item: $draft) { rule in
            GmailCategoryRuleEditor(rule: rule, categories: categories) { savedRule in
                try await service.saveCategoryRule(savedRule)
                await loadRules()
            }
        }
    }

    @MainActor private func loadAiSettings() async {
        aiBusy = true
        aiError = nil
        defer { aiBusy = false }
        do {
            let result = try await Functions.functions(region: AppConfiguration.functionsRegion)
                .httpsCallable("getGmailAiSettings").call()
            guard let value = result.data as? [String: Any],
                  let available = value["available"] as? Bool,
                  let connected = value["connected"] as? Bool,
                  let enabled = value["enabled"] as? Bool,
                  let version = value["version"] as? String else {
                aiSettings = nil
                aiError = "No se pudo verificar el estado de la IA."
                return
            }
            aiSettings = GmailAiConsentSettings(available: available, connected: connected,
                                               enabled: enabled, version: version)
        } catch {
            aiSettings = nil
            aiError = "No se pudo verificar el estado de la IA. Inténtalo más tarde."
        }
    }

    @MainActor private func saveAiConsent(_ enabled: Bool, version: String) async {
        aiBusy = true
        aiError = nil
        defer { aiBusy = false }
        do {
            _ = try await Functions.functions(region: AppConfiguration.functionsRegion)
                .httpsCallable("setGmailAiConsent")
                .call(["enabled": enabled, "version": version])
            await loadAiSettings()
        } catch {
            aiError = "No se pudo guardar tu elección. Vuelve a intentarlo."
        }
    }

    private func categoryRuleRow(_ rule: GmailCategoryRule) -> some View {
        HStack(spacing: 12) {
            Image(systemName: rule.isActive ? "tag.fill" : "tag.slash")
                .foregroundStyle(rule.isActive ? Color.controlAccent : .secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(rule.name).font(.headline)
                Text("Contiene “\(rule.matchText)”")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(categoryName(rule.categoryId))
                    .font(.caption.weight(.semibold))
            }
            Spacer()
            Text("#\(rule.priority)").font(.caption).foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }

    private func categoryName(_ id: String) -> String {
        categories.first { $0.id == id }?.name ?? "Categoría no disponible"
    }

    private func loadRules() async {
        isLoading = true
        defer { isLoading = false }
        do {
            rules = try await service.listCategoryRules()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteRules(at offsets: IndexSet) {
        let deleted = offsets.map { rules[$0] }
        rules.remove(atOffsets: offsets)
        Task {
            do {
                for rule in deleted { try await service.deleteCategoryRule(id: rule.id) }
            } catch {
                errorMessage = error.localizedDescription
                await loadRules()
            }
        }
    }
}

private struct GmailAiConsentSettings {
    let available: Bool
    let connected: Bool
    let enabled: Bool
    let version: String
}

private struct GmailCategoryRuleEditor: View {
    @State private var rule: GmailCategoryRule
    @State private var errorMessage: String?
    @State private var isSaving = false
    let categories: [Category]
    let onSave: (GmailCategoryRule) async throws -> Void
    @Environment(\.dismiss) private var dismiss

    init(
        rule: GmailCategoryRule,
        categories: [Category],
        onSave: @escaping (GmailCategoryRule) async throws -> Void
    ) {
        _rule = State(initialValue: rule)
        self.categories = categories
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nombre", text: $rule.name)
                TextField("El comercio o descripción contiene", text: $rule.matchText)
                Picker("Categoría", selection: $rule.categoryId) {
                    Text("Selecciona una categoría").tag("")
                    ForEach(categories) { category in Text(category.name).tag(category.id) }
                }
                Stepper("Prioridad: \(rule.priority)", value: $rule.priority, in: 1...999_999)
                Toggle("Regla activa", isOn: $rule.isActive)

                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle(rule.id.isEmpty ? "Nueva categoría" : "Editar categoría")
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
        if rule.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "Ingresa un nombre."
            return
        }
        if rule.matchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "Ingresa el texto a reconocer."
            return
        }
        if rule.categoryId.isEmpty {
            errorMessage = "Selecciona una categoría."
            return
        }

        isSaving = true
        Task {
            do {
                try await onSave(rule)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }
}
