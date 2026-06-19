import SwiftUI
import Combine
import AVFoundation
import FirebaseFunctions

@MainActor
final class VoiceTransactionViewModel: NSObject, ObservableObject {
    @Published var isRecording = false
    @Published var isProcessing = false
    @Published var errorMessage: String?
    @Published var successMessage: String?
    @Published var transcript: String?

    private var recorder: AVAudioRecorder?
    private var recordingURL: URL?

    var primaryButtonTitle: String {
        if isProcessing {
            return "Interpretando"
        }

        return isRecording ? "Detener y crear" : "Grabar audio"
    }

    var statusText: String {
        if isProcessing {
            return "La IA está interpretando el audio y creará la transacción."
        }

        if isRecording {
            return "Di algo como: gasté 35 soles en taxi con BCP hoy."
        }

        return "Dicta una transacción y se guardará automáticamente en Firestore."
    }

    func toggleRecording() {
        if isRecording {
            stopRecordingAndSend()
        } else {
            requestPermissionAndRecord()
        }
    }

    private func requestPermissionAndRecord() {
        errorMessage = nil
        successMessage = nil
        transcript = nil

        AVAudioApplication.requestRecordPermission { [weak self] granted in
            Task { @MainActor [weak self] in
                guard let self else { return }

                if granted {
                    self.startRecording()
                } else {
                    self.errorMessage = "Permite acceso al micrófono para grabar transacciones."
                }
            }
        }
    }

    private func startRecording() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker])
            try session.setActive(true)

            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("voice-transaction-\(UUID().uuidString).m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]

            recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder?.record()
            recordingURL = url
            isRecording = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func stopRecordingAndSend() {
        recorder?.stop()
        recorder = nil
        isRecording = false

        guard let recordingURL else {
            errorMessage = "No se encontró el audio grabado."
            return
        }

        sendAudio(recordingURL)
    }

    private func sendAudio(_ url: URL) {
        isProcessing = true
        errorMessage = nil
        successMessage = nil
        transcript = nil

        do {
            let audioData = try Data(contentsOf: url)
            let payload: [String: Any] = [
                "audioBase64": audioData.base64EncodedString(),
                "mimeType": "audio/mp4"
            ]

            Functions.functions(region: "us-central1")
                .httpsCallable("createTransactionFromAudio")
                .call(payload) { [weak self] result, error in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.isProcessing = false

                        try? FileManager.default.removeItem(at: url)

                        if let error {
                            self.errorMessage = error.localizedDescription
                            return
                        }

                        let response = result?.data as? [String: Any]
                        let description = response?["description"] as? String ?? "Transacción creada"
                        let transcript = response?["transcript"] as? String

                        self.successMessage = "\(description) fue guardada."
                        self.transcript = transcript?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                    }
                }
        } catch {
            isProcessing = false
            errorMessage = error.localizedDescription
        }
    }
}
