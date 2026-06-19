import SwiftUI

struct VoiceTransactionPanel: View {
    @StateObject private var viewModel = VoiceTransactionViewModel()

    var body: some View {
        ControlPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    RoundedIcon(
                        systemName: viewModel.isRecording ? "waveform" : "mic",
                        color: viewModel.isRecording ? .controlDanger : .controlAccent,
                        size: 42
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Crear con audio")
                            .font(.headline)
                            .foregroundStyle(.white)

                        Text(viewModel.statusText)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.68))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer()
                }

                HStack(spacing: 10) {
                    Button {
                        viewModel.toggleRecording()
                    } label: {
                        Label(
                            viewModel.primaryButtonTitle,
                            systemImage: viewModel.isRecording ? "stop.fill" : "mic.fill"
                        )
                        .font(.headline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                    }
                    .disabled(viewModel.isProcessing)
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.controlInk)
                    .background(
                        (viewModel.isRecording ? Color.controlDanger : Color.controlAccent),
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                    )

                    if viewModel.isProcessing {
                        ProgressView()
                            .tint(.controlAccent)
                    }
                }

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(Color.controlDanger)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let successMessage = viewModel.successMessage {
                    Text(successMessage)
                        .font(.footnote)
                        .foregroundStyle(Color.controlSuccess)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let transcript = viewModel.transcript {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Transcripción", systemImage: "quote.bubble")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.controlAccent)

                        Text(transcript)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.78))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.controlField, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }
}
