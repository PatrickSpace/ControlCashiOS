import SwiftUI
import Combine
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import GoogleSignIn
import UIKit
import AuthenticationServices
import CryptoKit
import Security
import FirebaseFunctions

@MainActor
final class AuthViewModel: NSObject, ObservableObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    @Published var user: User?
    @Published var isResolvingSession = true
    @Published var isSigningIn = false
    @Published var errorMessage: String?
    @Published private(set) var googleAccessToken: String?

    @Published private(set) var isDeletingAccount = false
    private var appleNonce: String?
    private var appleContinuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?
    private var appleController: ASAuthorizationController?

    private var authStateHandle: AuthStateDidChangeListenerHandle?
    private var isSigningOut = false

    var greeting: String {
        "Hola, \(displayName)"
    }

    private var accountEmail: String? {
        user?.email ?? user?.providerData.compactMap(\.email).first
    }

    private var displayName: String {
        user?.displayName?.nilIfEmpty ??
        accountEmail?.components(separatedBy: "@").first?.nilIfEmpty ??
        "usuario"
    }

    override init() {
        super.init()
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
                    if !authViewModel.isAuthenticationCancelled(error) {
                        authViewModel.errorMessage = authViewModel.authenticationMessage(error)
                    }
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

    var deletionRequiresPassword: Bool {
        user?.providerData.contains { $0.providerID == "password" } == true &&
        user?.providerData.contains { $0.providerID == "apple.com" } != true
    }

    func signInWithApple() async {
        guard !isSigningIn else { return }
        isSigningIn = true
        errorMessage = nil
        defer { isSigningIn = false; appleNonce = nil }
        do {
            let apple = try await requestAppleCredential()
            let result = try await Auth.auth().signIn(with: firebaseAppleCredential(apple))
            user = result.user
            upsertUserDocument(result.user)
        } catch {
            if !isAuthenticationCancelled(error) {
                errorMessage = authenticationMessage(error)
            }
        }
    }

    func deleteAccount(password: String) async {
        guard let user, !isDeletingAccount else { return }
        isDeletingAccount = true
        errorMessage = nil
        defer { isDeletingAccount = false; appleNonce = nil }
        do {
            // Always reauthenticate. Firebase verifies that the credential belongs
            // to this UID; it never links accounts based on their email address.
            if user.providerData.contains(where: { $0.providerID == "apple.com" }) {
                let apple = try await requestAppleCredential()
                _ = try await user.reauthenticate(with: firebaseAppleCredential(apple))
                guard let data = apple.authorizationCode,
                      let code = String(data: data, encoding: .utf8) else {
                    throw AccountActionError.message("Apple no devolvió el código de revocación. Inténtalo de nuevo.")
                }
                try await Auth.auth().revokeToken(withAuthorizationCode: code)
            } else if deletionRequiresPassword, let email = accountEmail {
                _ = try await user.reauthenticate(with: EmailAuthProvider.credential(withEmail: email, password: password))
            } else if user.providerData.contains(where: { $0.providerID == "google.com" }) {
                guard let clientID = FirebaseApp.app()?.options.clientID,
                      let presenter = UIApplication.shared.controlCashRootViewController else {
                    throw AccountActionError.message("No se pudo abrir Google. Inténtalo de nuevo.")
                }
                GIDSignIn.sharedInstance.configuration = googleConfiguration(clientID: clientID)
                let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter, hint: accountEmail, additionalScopes: [])
                guard let token = result.user.idToken?.tokenString else {
                    throw AccountActionError.message("Google no devolvió una credencial válida.")
                }
                _ = try await user.reauthenticate(with: GoogleAuthProvider.credential(withIDToken: token, accessToken: result.user.accessToken.tokenString))
            } else {
                throw AccountActionError.message("Vuelve a iniciar sesión antes de eliminar la cuenta.")
            }
            _ = try await user.getIDToken(forcingRefresh: true)
            let callable = Functions.functions(region: AppConfiguration.functionsRegion).httpsCallable("deleteAccount")
            callable.timeoutInterval = 540
            let response = try await callable.call()
            guard let data = response.data as? [String: Any], data["deleted"] as? Bool == true else {
                throw AccountActionError.message("La eliminación no se completó. Inténtalo de nuevo.")
            }
            await GmailPushNotifications.shared.prepareForSignOut(user.uid, accountDeleted: true)
            finishSignOut()
        } catch {
            if !isAuthenticationCancelled(error) {
                errorMessage = "No se completó la eliminación. Puedes reintentar. " + authenticationMessage(error)
            }
        }
    }

    private func requestAppleCredential() async throws -> ASAuthorizationAppleIDCredential {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw AccountActionError.message("No se pudo preparar el acceso seguro. Inténtalo de nuevo.")
        }
        let nonce = bytes.map { String(format: "%02x", $0) }.joined()
        appleNonce = nonce
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
        return try await withCheckedThrowingContinuation { continuation in
            appleContinuation = continuation
            let controller = ASAuthorizationController(authorizationRequests: [request])
            appleController = controller
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    private func firebaseAppleCredential(_ apple: ASAuthorizationAppleIDCredential) throws -> OAuthCredential {
        guard let nonce = appleNonce, let data = apple.identityToken,
              let token = String(data: data, encoding: .utf8) else {
            throw AccountActionError.message("Apple no devolvió una credencial válida. Inténtalo de nuevo.")
        }
        // fullName and email may be absent after the first authorization.
        return OAuthProvider.appleCredential(withIDToken: token, rawNonce: nonce, fullName: apple.fullName)
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        UIApplication.shared.controlCashRootViewController?.view.window ?? ASPresentationAnchor()
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        let continuation = appleContinuation
        appleContinuation = nil
        appleController = nil
        if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
            continuation?.resume(returning: credential)
        } else {
            continuation?.resume(throwing: AccountActionError.message("Apple no devolvió una credencial válida."))
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let continuation = appleContinuation
        appleContinuation = nil
        appleController = nil
        continuation?.resume(throwing: error)
    }

    private func isAuthenticationCancelled(_ error: Error) -> Bool {
        (error as? ASAuthorizationError)?.code == .canceled ||
        ((error as NSError).domain == kGIDSignInErrorDomain &&
         (error as NSError).code == GIDSignInError.canceled.rawValue)
    }

    private func authenticationMessage(_ error: Error) -> String {
        let nsError = error as NSError
        if nsError.localizedDescription.contains("REGISTRATION_EMAIL_NOT_ALLOWED") {
            return "Este correo no está autorizado para registrarse en ControlCash. Si ocultas tu correo con Apple, también debe autorizarse esa dirección privada. Contacta con soporte."
        }
        if nsError.domain == ASAuthorizationError.errorDomain {
            return "No se pudo completar el acceso con Apple. Comprueba tu cuenta de Apple en Configuración e inténtalo de nuevo."
        }
        if nsError.domain == AuthErrorDomain {
            switch AuthErrorCode(rawValue: nsError.code) {
            case .accountExistsWithDifferentCredential, .credentialAlreadyInUse:
                return "Ya existe una cuenta con otro método de acceso. Usa ese método; no se han vinculado las cuentas."
            case .invalidCredential, .wrongPassword, .invalidEmail:
                return "Revisa tu correo y contraseña e inténtalo de nuevo."
            case .userMismatch:
                return "Usa la misma cuenta con la que iniciaste sesión."
            case .networkError:
                return "Revisa tu conexión a internet e inténtalo de nuevo."
            default: break
            }
        }
        return error.localizedDescription
    }

    func signOut() {
        guard let uid = user?.uid, !isSigningOut else { return }
        isSigningOut = true
        Task {
            defer { isSigningOut = false }
            await GmailPushNotifications.shared.prepareForSignOut(uid)
            if Auth.auth().currentUser?.uid == uid { finishSignOut() }
        }
    }

    private func finishSignOut() {
        do {
            googleAccessToken = nil
            GIDSignIn.sharedInstance.signOut()
            try Auth.auth().signOut()
            user = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signInWithEmail(email: String, password: String) async {
        guard !isSigningIn else { return }
        isSigningIn = true
        errorMessage = nil
        defer { isSigningIn = false }

        do {
            let result = try await Auth.auth().signIn(
                withEmail: email.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password
            )
            user = result.user
            upsertUserDocument(result.user)
        } catch {
            switch AuthErrorCode(rawValue: (error as NSError).code) {
            case .invalidEmail, .invalidCredential, .wrongPassword, .userNotFound:
                errorMessage = "Revisa tu correo y contraseña e inténtalo de nuevo."
            case .networkError:
                errorMessage = "No se pudo conectar. Revisa tu conexión a internet."
            case .tooManyRequests:
                errorMessage = "Demasiados intentos. Espera unos minutos e inténtalo de nuevo."
            case .userDisabled:
                errorMessage = "Esta cuenta está deshabilitada. Contacta con soporte."
            default:
                errorMessage = "No se pudo iniciar sesión. Inténtalo de nuevo."
            }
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
        let firebaseEmail = user?.providerData.contains { $0.providerID == "apple.com" } == true ? nil : accountEmail?.lowercased()
        let accountHint = firebaseEmail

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
        var payload: [String: Any] = ["updatedAt": FieldValue.serverTimestamp()]
        if let name = user.displayName, !name.isEmpty { payload["displayName"] = name }
        if let email = user.email ?? user.providerData.compactMap(\.email).first, !email.isEmpty { payload["email"] = email }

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

private enum AccountActionError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let text): return text }
    }
}
