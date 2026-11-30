import SwiftUI
import AuthenticationServices

struct SplashScreen: View {
    var body: some View {
        ZStack {
            ControlCashBackground()

            VStack(spacing: 18) {
                RoundedIcon(systemName: "banknote", color: .controlAccent, size: 58)

                ProgressView()
                    .tint(.controlAccent)

                Text("Preparando ControlCash")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.78))
            }
        }
    }
}

struct LoginScreen: View {
    @ObservedObject var authViewModel: AuthViewModel
    @State private var showsEmailSignIn = false

    var body: some View {
        ZStack {
            ControlCashBackground()

            VStack(spacing: 18) {
                Spacer()

                ControlPanel {
                    VStack(alignment: .leading, spacing: 20) {
                        RoundedIcon(systemName: "banknote", color: .controlAccent, size: 58)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("ControlCash")
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .foregroundStyle(.white)

                            Text("Inicia sesión para sincronizar tus cuentas y movimientos.")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.72))
                        }

                        Button {
                            authViewModel.signInWithGoogle()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "person.crop.circle.badge.checkmark")
                                    .font(.headline)

                                Text(authViewModel.isSigningIn ? "Conectando..." : "Continuar con Google")
                                    .font(.headline.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                        }
                        .disabled(authViewModel.isSigningIn)
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.controlInk)
                        .background(Color.controlAccent, in: RoundedRectangle(cornerRadius: 13, style: .continuous))

                        AppleSignInButton {
                            Task { await authViewModel.signInWithApple() }
                        }
                        .frame(height: 50)
                        .disabled(authViewModel.isSigningIn)

                        Button("Continuar con correo") {
                            authViewModel.errorMessage = nil
                            showsEmailSignIn = true
                        }
                        .font(.headline)
                        .foregroundStyle(Color.controlAccent)
                        .frame(maxWidth: .infinity)
                        .disabled(authViewModel.isSigningIn)

                        if let errorMessage = authViewModel.errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(Color.controlDanger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                Spacer()
            }
            .padding(20)
            .frame(maxWidth: 520)
        }
        .sheet(isPresented: $showsEmailSignIn) {
            EmailSignInScreen(authViewModel: authViewModel)
        }
    }
}

private struct EmailSignInScreen: View {
    @ObservedObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""
    @FocusState private var focusedField: Field?

    private enum Field { case email, password }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Correo electrónico", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .password }
                    SecureField("Contraseña", text: $password)
                        .textContentType(.password)
                        .focused($focusedField, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(signIn)
                } footer: {
                    Text("Usa una cuenta de ControlCash registrada con correo y contraseña.")
                }

                if let errorMessage = authViewModel.errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(Color.controlDanger)
                    }
                }

                Section {
                    Button(action: signIn) {
                        HStack {
                            Spacer()
                            if authViewModel.isSigningIn { ProgressView() }
                            Text(authViewModel.isSigningIn ? "Conectando..." : "Iniciar sesión")
                            Spacer()
                        }
                    }
                    .disabled(email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty || authViewModel.isSigningIn)
                }
            }
            .navigationTitle("Iniciar sesión")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        authViewModel.errorMessage = nil
                        dismiss()
                    }
                    .disabled(authViewModel.isSigningIn)
                }
            }
            .interactiveDismissDisabled(authViewModel.isSigningIn)
        }
        .tint(.controlAccent)
    }

    private func signIn() {
        guard !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !password.isEmpty,
              !authViewModel.isSigningIn else { return }
        focusedField = nil
        Task {
            await authViewModel.signInWithEmail(email: email, password: password)
            if authViewModel.user != nil {
                password = ""
                dismiss()
            }
        }
    }
}


private struct AppleSignInButton: UIViewRepresentable {
    let action: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(action: action) }
    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .continue, style: .white)
        button.cornerRadius = 13
        button.addTarget(context.coordinator, action: #selector(Coordinator.tap), for: .touchUpInside)
        return button
    }
    func updateUIView(_ uiView: ASAuthorizationAppleIDButton, context: Context) {
        context.coordinator.action = action
    }
    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func tap() { action() }
    }
}
