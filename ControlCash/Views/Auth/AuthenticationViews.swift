import SwiftUI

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

                            Text("Inicia sesión para guardar tus transacciones en Firestore.")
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
        }
    }
}

