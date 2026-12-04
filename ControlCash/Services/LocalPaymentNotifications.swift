import UserNotifications
import FirebaseAuth

@MainActor
final class LocalPaymentNotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = LocalPaymentNotifications()
    private let center = UNUserNotificationCenter.current()

    func install() {
        center.delegate = self
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound])
    }

    /// Return a nonfatal explanation if a payment succeeded but its alert cannot be delivered.
    func notify(_ draft: QuickPaymentDraft) async -> String? {
        let settings = await center.notificationSettings()
        guard Auth.auth().currentUser?.uid == draft.userId else { return nil }
        guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else {
            return "Pago registrado. Activa las notificaciones en Ajustes para recibir las próximas confirmaciones."
        }
        let content = UNMutableNotificationContent()
        content.title = "Pago con tarjeta registrado"
        content.body = "\(draft.formattedAmount) · \(draft.description)"
        content.sound = .default
        content.threadIdentifier = "controlcash.widget-payments"
        // Stable identifiers replace a replayed confirmation after recovery.
        let request = UNNotificationRequest(
            identifier: "widget-payment.\(draft.id)", content: content, trigger: nil
        )
        do {
            try await center.add(request)
            return nil
        } catch {
            return "El pago se registró, pero no se pudo mostrar la notificación local."
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           response.notification.request.content.userInfo["type"] as? String == GmailPushNotifications.notificationType {
            Task { @MainActor in GmailPushNotifications.shared.shouldOpenGmail = true }
        }
        completionHandler()
    }
}
