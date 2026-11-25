import Foundation

struct GmailImportResult: Equatable, Sendable {
    let scanned: Int
    let imported: Int
    let skipped: Int
    let errors: [String]

    init(scanned: Int, imported: Int, skipped: Int, errors: [String]) {
        self.scanned = scanned
        self.imported = imported
        self.skipped = skipped
        self.errors = errors
    }

    init(callableData: Any) throws {
        guard let data = callableData as? [String: Any] else {
            throw GmailImportError.invalidResponse
        }

        func integer(_ key: String) -> Int? {
            if let value = data[key] as? Int { return value }
            return (data[key] as? NSNumber)?.intValue
        }

        guard
            let scanned = integer("scanned"),
            let imported = integer("imported"),
            let skipped = integer("skipped"),
            let errors = data["errors"] as? [String]
        else {
            throw GmailImportError.invalidResponse
        }

        self.init(scanned: scanned, imported: imported, skipped: skipped, errors: errors)
    }
}

enum GmailImportError: LocalizedError, Equatable, Sendable {
    case authenticationRequired
    case invalidResponse
    case temporarilyUnavailable
    case message(String)

    var errorDescription: String? {
        switch self {
        case .authenticationRequired:
            return "Vuelve a iniciar sesión con Google para acceder a Gmail."
        case .invalidResponse:
            return "La respuesta de sincronización no tiene el formato esperado."
        case .temporarilyUnavailable:
            return "Gmail no está disponible temporalmente. Inténtalo nuevamente."
        case .message(let message):
            return message
        }
    }

    var requiresGoogleReauthentication: Bool {
        self == .authenticationRequired
    }
}
