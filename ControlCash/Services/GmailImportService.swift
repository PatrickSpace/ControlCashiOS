import Foundation
import FirebaseFunctions

protocol GmailImporting: Sendable {
    func importTransactions(accessToken: String, maxResults: Int, query: String?) async throws -> GmailImportResult
}

struct GmailImportService: GmailImporting, @unchecked Sendable {
    private let functions: Functions

    init(region: String = AppConfiguration.functionsRegion) {
        functions = Functions.functions(region: region)
    }

    func importTransactions(
        accessToken: String,
        maxResults: Int,
        query: String?
    ) async throws -> GmailImportResult {
        var payload: [String: Any] = [
            "accessToken": accessToken,
            "maxResults": min(max(maxResults, 1), 25)
        ]
        if let query, !query.isEmpty {
            payload["query"] = query
        }

        do {
            let response = try await functions
                .httpsCallable("importGmailCreditCardTransactions")
                .call(payload)
            return try GmailImportResult(callableData: response.data)
        } catch let error as NSError {
            throw Self.translate(error)
        }
    }

    static func translate(_ error: NSError) -> GmailImportError {
        guard error.domain == FunctionsErrorDomain,
              let code = FunctionsErrorCode(rawValue: error.code) else {
            return .message(error.localizedDescription)
        }

        switch code {
        case .unauthenticated, .permissionDenied:
            return .authenticationRequired
        case .unavailable, .deadlineExceeded, .resourceExhausted:
            return .temporarilyUnavailable
        default:
            let safeMessage = (error.userInfo[NSLocalizedDescriptionKey] as? String)
                .flatMap { $0.isEmpty ? nil : $0 }
            return .message(safeMessage ?? "No se pudo sincronizar Gmail.")
        }
    }
}

enum AppConfiguration {
    static let functionsRegion = string("CONTROL_CASH_FUNCTIONS_REGION", fallback: "us-central1")
    static let googleServerClientId = string("GIDServerClientID", fallback: "")
    static let gmailQuery = string(
        "GMAIL_DEFAULT_QUERY",
        fallback: "newer_than:30d (tarjeta OR compra OR consumo OR cargo OR VISA OR Mastercard OR soles)"
    )
    static let gmailScope = string(
        "GMAIL_READONLY_SCOPE",
        fallback: "https://www.googleapis.com/auth/gmail.readonly"
    )
    static let importMaxResults = integer("GMAIL_IMPORT_MAX_RESULTS", fallback: 25)
    static let pollInterval = TimeInterval(integer("GMAIL_POLL_INTERVAL_SECONDS", fallback: 900))

    private static func string(_ key: String, fallback: String) -> String {
        let value = Bundle.main.object(forInfoDictionaryKey: key) as? String
        return value?.isEmpty == false ? value! : fallback
    }

    private static func integer(_ key: String, fallback: Int) -> Int {
        if let value = Bundle.main.object(forInfoDictionaryKey: key) as? NSNumber {
            return value.intValue
        }
        if let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
           let parsed = Int(value) {
            return parsed
        }
        return fallback
    }
}
