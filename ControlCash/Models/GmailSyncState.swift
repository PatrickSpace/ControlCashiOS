import Foundation

struct GmailSyncState: Equatable, Sendable {
    var isSyncing = false
    var lastSuccessfulSyncAt: Date?
    var lastResult: GmailImportResult?
    var lastError: String?
    var requiresGoogleReauthentication = false
    var isGmailAvailable = false
}
