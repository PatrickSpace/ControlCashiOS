import Foundation
import Combine

@MainActor
final class GmailSyncViewModel: ObservableObject {
    @Published private(set) var state = GmailSyncState()

    var isSyncing: Bool { state.isSyncing }
    var lastSuccessfulSyncAt: Date? { state.lastSuccessfulSyncAt }
    var lastResult: GmailImportResult? { state.lastResult }
    var lastError: String? { state.lastError }
    var requiresGoogleReauthentication: Bool { state.requiresGoogleReauthentication }
    var isGmailAvailable: Bool { state.isGmailAvailable }

    private let importer: any GmailImporting
    private let polling: GmailPollingService
    private var accessToken: String?
    private var canSynchronize = false
    private var isActive = false

    init(
        importer: (any GmailImporting)? = nil,
        polling: GmailPollingService? = nil
    ) {
        self.importer = importer ?? GmailImportService()
        self.polling = polling ?? GmailPollingService(intervalSeconds: AppConfiguration.pollInterval)
    }

    func configure(accessToken: String?, catalogsLoaded: Bool, authenticated: Bool) {
        self.accessToken = accessToken
        canSynchronize = authenticated && catalogsLoaded && accessToken != nil
        state.isGmailAvailable = authenticated && accessToken != nil
        if !authenticated {
            resetForLogout()
        } else if isActive {
            restartPollingIfPossible()
        }
    }

    func handleAppActive(_ active: Bool) {
        isActive = active
        if active {
            restartPollingIfPossible()
        } else {
            Task { await polling.stop() }
        }
    }

    func synchronizeManually() {
        Task { [weak self] in
            guard let self else { return }
            await polling.runManually { [weak self] in
                await self?.synchronize()
            }
        }
    }

    func resetForLogout() {
        accessToken = nil
        canSynchronize = false
        state = GmailSyncState()
        Task { await polling.stop() }
    }

    private func restartPollingIfPossible() {
        guard canSynchronize else {
            Task { await polling.stop() }
            return
        }
        Task { [weak self] in
            guard let self else { return }
            await polling.start { [weak self] in
                await self?.synchronize()
            }
        }
    }

    private func synchronize() async {
        guard canSynchronize, let accessToken else { return }
        state.isSyncing = true
        state.lastError = nil

        do {
            let result = try await importer.importTransactions(
                accessToken: accessToken,
                maxResults: AppConfiguration.importMaxResults,
                query: AppConfiguration.gmailQuery
            )
            state.lastResult = result
            state.lastSuccessfulSyncAt = Date()
            state.requiresGoogleReauthentication = false
            state.isGmailAvailable = true
            state.lastError = result.errors.isEmpty ? nil : result.errors.prefix(2).joined(separator: " ")
        } catch let error as GmailImportError {
            state.lastError = error.localizedDescription
            state.requiresGoogleReauthentication = error.requiresGoogleReauthentication
            if error.requiresGoogleReauthentication {
                state.isGmailAvailable = false
                canSynchronize = false
                await polling.stop()
            } else {
                await polling.backoffAfterError()
            }
        } catch {
            state.lastError = "No se pudo sincronizar Gmail."
            await polling.backoffAfterError()
        }
        state.isSyncing = false
    }
}
