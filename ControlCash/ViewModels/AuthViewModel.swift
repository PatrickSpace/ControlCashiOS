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

        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.signIn(withPresenting: presentingViewController) { [weak self] result, error in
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
            GIDSignIn.sharedInstance.signOut()
            try Auth.auth().signOut()
            user = nil
        } catch {
            errorMessage = error.localizedDescription
        }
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
