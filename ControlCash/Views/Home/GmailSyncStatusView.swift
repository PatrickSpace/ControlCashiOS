import SwiftUI

struct GmailSyncStatusView: View {
    @ObservedObject var viewModel: GmailSyncViewModel

    var body: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    RoundedIcon(systemName: "envelope.badge", color: .controlAccent, size: 42)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Sincronización de Gmail")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text(statusText)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    Spacer()
                    if viewModel.isSyncing { ProgressView().tint(.white) }
                }

                if let date = viewModel.lastSuccessfulSyncAt {
                    Text("Última sincronización: \(date.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                }

                if let result = viewModel.lastResult {
                    Text("Última ejecución: \(result.imported) importadas, \(result.skipped) omitidas de \(result.scanned).")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                }

                if viewModel.requiresGoogleReauthentication {
                    Label("Cierra sesión y vuelve a ingresar con Google para autorizar Gmail.", systemImage: "person.crop.circle.badge.exclamationmark")
                        .font(.caption)
                        .foregroundStyle(Color.controlWarning)
                } else if let error = viewModel.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(Color.controlWarning)
                }

                Button("Sincronizar Gmail") {
                    viewModel.synchronizeManually()
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isSyncing || !viewModel.isGmailAvailable)
            }
        }
    }

    private var statusText: String {
        if viewModel.requiresGoogleReauthentication { return "Requiere iniciar sesión nuevamente" }
        if viewModel.isSyncing { return "Buscando transacciones…" }
        return viewModel.isGmailAvailable ? "Disponible mientras la app esté abierta" : "Gmail no autorizado"
    }
}
