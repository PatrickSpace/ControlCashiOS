import Combine
import Foundation

@MainActor
final class GmailViewModel: ObservableObject {
    @Published private(set) var connection = GmailConnectionStatus(
        connected: false,
        email: nil,
        requiresReauthorization: false
    )
    @Published var days = 1
    @Published private(set) var result: GmailExpenseImportResult?
    @Published private(set) var isLoadingConnection = false
    @Published private(set) var isAuthorizing = false
    @Published private(set) var isPreparing = false
    @Published private(set) var isImporting = false
    @Published var errorMessage: String?
    @Published var successMessage: String?
    @Published var categorySelections: [String: String] = [:]

    private let service: GmailService

    init(service: GmailService) {
        self.service = service
    }

    convenience init() {
        self.init(service: GmailService())
    }

    var previews: [GmailExpensePreview] {
        result?.previews ?? []
    }

    var importablePreviews: [GmailExpensePreview] {
        previews.filter(\.canChooseCategory)
    }

    var canImport: Bool {
        !importablePreviews.isEmpty && importablePreviews.allSatisfy {
            categorySelections[$0.id]?.isEmpty == false
        }
    }

    func refreshConnection() async {
        isLoadingConnection = true
        defer { isLoadingConnection = false }

        do {
            connection = try await service.connectionStatus()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func connect(serverAuthCode: String) async {
        isAuthorizing = true
        defer { isAuthorizing = false }

        do {
            connection = try await service.connect(serverAuthCode: serverAuthCode)
            result = nil
            successMessage = "Gmail quedó conectado para sincronización automática."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func disconnect() async {
        isAuthorizing = true
        defer { isAuthorizing = false }

        do {
            try await service.disconnect()
            connection = GmailConnectionStatus(
                connected: false,
                email: nil,
                requiresReauthorization: false
            )
            result = nil
            categorySelections = [:]
            successMessage = "Gmail fue desconectado."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func preparePreview() async {
        guard connection.connected else {
            errorMessage = "Conecta Gmail antes de preparar la vista previa."
            return
        }

        days = min(max(days, 1), 60)
        isPreparing = true
        successMessage = nil
        defer { isPreparing = false }

        do {
            let newResult = try await service.preview(days: days)
            result = newResult
            categorySelections = Dictionary(uniqueKeysWithValues: newResult.previews.compactMap { preview in
                guard preview.canChooseCategory, let categoryId = preview.category?.id else { return nil }
                return (preview.id, categoryId)
            })
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            await refreshConnection()
        }
    }

    func importPreparedTransactions() async {
        guard canImport else {
            errorMessage = "Selecciona una categoría para cada transacción disponible."
            return
        }

        isImporting = true
        successMessage = nil
        defer { isImporting = false }

        let items = importablePreviews.compactMap { preview -> (String, String)? in
            guard let categoryId = categorySelections[preview.id], !categoryId.isEmpty else { return nil }
            return (preview.id, categoryId)
        }

        do {
            result = try await service.importTransactions(days: days, items: items)
            successMessage = "Se importaron \(result?.imported ?? 0) transacciones."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadEmailBody(messageId: String) async throws -> GmailEmailBody {
        try await service.emailBody(messageId: messageId)
    }

    func reset() {
        connection = GmailConnectionStatus(
            connected: false,
            email: nil,
            requiresReauthorization: false
        )
        result = nil
        categorySelections = [:]
        errorMessage = nil
        successMessage = nil
    }
}
