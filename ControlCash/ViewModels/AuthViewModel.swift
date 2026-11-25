import SwiftUI
import Combine
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import GoogleSignIn
import UIKit

@MainActor
final class AuthViewModel: ObservableObject {
    @Published var user: User?
    @Published var isResolvingSession = true
    @Published var isSigningIn = false
    @Published var errorMessage: String?
    @Published private(set) var googleAccessToken: String?

    private var authStateHandle: AuthStateDidChangeListenerHandle?

    var greeting: String {
        "Hola, \(displayName)"
    }

    private var displayName: String {
        user?.displayName?.nilIfEmpty ??
        user?.email?.components(separatedBy: "@").first?.nilIfEmpty ??
        "usuario"
    }

    init() {
        authStateHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                self?.user = user
                self?.isResolvingSession = false
            }
        }

        restoreGoogleSession()
    }

    deinit {
        if let authStateHandle {
            Auth.auth().removeStateDidChangeListener(authStateHandle)
        }
    }

    func signInWithGoogle() {
        guard !isSigningIn else { return }

        guard let clientID = FirebaseApp.app()?.options.clientID else {
            errorMessage = "No se encontró CLIENT_ID en GoogleService-Info.plist."
            return
        }

        guard let presentingViewController = UIApplication.shared.controlCashRootViewController else {
            errorMessage = "No se pudo abrir la ventana de inicio de sesión."
            return
        }

        isSigningIn = true
        errorMessage = nil

        GIDSignIn.sharedInstance.configuration = googleConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.signIn(
            withPresenting: presentingViewController,
            hint: nil,
            additionalScopes: []
        ) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let authViewModel = self else { return }

                if let error {
                    authViewModel.isSigningIn = false
                    authViewModel.errorMessage = error.localizedDescription
                    return
                }

                guard
                    let googleUser = result?.user,
                    let idToken = googleUser.idToken?.tokenString
                else {
                    authViewModel.isSigningIn = false
                    authViewModel.errorMessage = "Google no devolvió un token válido."
                    return
                }

                let credential = GoogleAuthProvider.credential(
                    withIDToken: idToken,
                    accessToken: googleUser.accessToken.tokenString
                )
                authViewModel.captureAccessToken(from: googleUser)

                Auth.auth().signIn(with: credential) { authResult, error in
                    Task { @MainActor in
                        authViewModel.isSigningIn = false

                        if let error {
                            authViewModel.errorMessage = error.localizedDescription
                            return
                        }

                        if let user = authResult?.user {
                            authViewModel.user = user
                            authViewModel.upsertUserDocument(user)
                        }
                    }
                }
            }
        }
    }

    func signOut() {
        do {
            googleAccessToken = nil
            GIDSignIn.sharedInstance.signOut()
            try Auth.auth().signOut()
            user = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func requestGmailServerAuthorizationCode() async throws -> String {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw GmailAuthorizationError.configurationMissing
        }
        guard AppConfiguration.googleServerClientId.isEmpty == false else {
            throw GmailAuthorizationError.serverClientMissing
        }
        guard let presentingViewController = UIApplication.shared.controlCashRootViewController else {
            throw GmailAuthorizationError.presentationUnavailable
        }

        GIDSignIn.sharedInstance.configuration = googleConfiguration(clientID: clientID)
        let firebaseEmail = user?.email?.lowercased()
        let accountHint = user?.email

        return try await withCheckedThrowingContinuation { continuation in
            GIDSignIn.sharedInstance.signIn(
                withPresenting: presentingViewController,
                hint: accountHint,
                additionalScopes: [AppConfiguration.gmailScope]
            ) { result, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                guard let result else {
                    continuation.resume(throwing: GmailAuthorizationError.missingResult)
                    return
                }

                let googleEmail = result.user.profile?.email.lowercased()
                guard googleEmail == nil || firebaseEmail == nil || googleEmail == firebaseEmail else {
                    continuation.resume(throwing: GmailAuthorizationError.accountMismatch)
                    return
                }

                guard let code = result.serverAuthCode, !code.isEmpty else {
                    continuation.resume(throwing: GmailAuthorizationError.missingServerCode)
                    return
                }

                continuation.resume(returning: code)
            }
        }
    }

    private func restoreGoogleSession() {
        GIDSignIn.sharedInstance.restorePreviousSignIn { [weak self] googleUser, _ in
            Task { @MainActor [weak self] in
                guard let self, let googleUser else {
                    self?.googleAccessToken = nil
                    return
                }
                self.captureAccessToken(from: googleUser)
            }
        }
    }

    private func captureAccessToken(from googleUser: GIDGoogleUser) {
        let grantedScopes = Set(googleUser.grantedScopes ?? [])
        guard grantedScopes.contains(AppConfiguration.gmailScope),
              let expirationDate = googleUser.accessToken.expirationDate,
              expirationDate.timeIntervalSinceNow > 60 else {
            googleAccessToken = nil
            return
        }
        googleAccessToken = googleUser.accessToken.tokenString
    }

    private func googleConfiguration(clientID: String) -> GIDConfiguration {
        GIDConfiguration(
            clientID: clientID,
            serverClientID: AppConfiguration.googleServerClientId
        )
    }

    private func upsertUserDocument(_ user: User) {
        var payload: [String: Any] = [
            "displayName": user.displayName ?? "",
            "email": user.email ?? "",
            "updatedAt": FieldValue.serverTimestamp()
        ]

        if let photoURL = user.photoURL?.absoluteString {
            payload["photoURL"] = photoURL
        }

        Firestore.firestore()
            .collection("users")
            .document(user.uid)
            .setData(payload, merge: true)
    }
}

enum GmailAuthorizationError: LocalizedError {
    case accountMismatch
    case configurationMissing
    case missingResult
    case missingServerCode
    case presentationUnavailable
    case serverClientMissing

    var errorDescription: String? {
        switch self {
        case .accountMismatch:
            return "Autoriza la misma cuenta usada para iniciar sesión en ControlCash."
        case .configurationMissing:
            return "No se encontró la configuración de Google para iOS."
        case .missingResult:
            return "Google no devolvió el resultado de autorización."
        case .missingServerCode:
            return "Google no devolvió el código necesario para conectar Gmail."
        case .presentationUnavailable:
            return "No se pudo abrir la autorización de Google."
        case .serverClientMissing:
            return "Falta configurar GIDServerClientID para conectar Gmail."
        }
    }
}
