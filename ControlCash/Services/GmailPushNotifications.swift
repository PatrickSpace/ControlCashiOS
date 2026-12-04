import Combine
import FirebaseAuth
import FirebaseFunctions
import FirebaseMessaging
import OSLog
import UIKit
import UserNotifications

@MainActor
final class GmailPushNotifications: NSObject, ObservableObject, MessagingDelegate {
    enum Status: Equatable {
        case disabled, registering, registered, permissionDenied, failed, removalFailed
    }

    static let shared = GmailPushNotifications()
    nonisolated static let notificationType = "gmail-scheduled-sync"

    @Published private(set) var isEnabled = false
    @Published private(set) var status: Status = .disabled
    @Published var shouldOpenGmail = false

    private let defaults = UserDefaults.standard
    private let logger = Logger(subsystem: "boxell.Control-Cash", category: "GmailPush")
    private let registeredUserKey = "gmailPush.registeredUser"
    private let deviceIdKey = "gmailPush.deviceId"
    private var registeredToken: String?
    private var registrationTask: Task<Void, Never>?
    private var removalTask: Task<Bool, Never>?

    private var deviceId: String {
        if let saved = defaults.string(forKey: deviceIdKey) { return saved }
        let id = UUID().uuidString
        defaults.set(id, forKey: deviceIdKey)
        return id
    }

    func install() {
        Messaging.messaging().delegate = self
    }

    func refresh() async {
        guard removalTask == nil else { return }
        guard let uid = Auth.auth().currentUser?.uid else {
            isEnabled = false
            status = .disabled
            return
        }
        isEnabled = defaults.bool(forKey: preferenceKey(uid))
        guard isEnabled else {
            if defaults.string(forKey: registeredUserKey) == uid {
                await disable()
            } else {
                status = .disabled
            }
            return
        }

        let permission = await LocalPaymentNotifications.shared.authorizationStatus()
        guard canRegister(for: uid) else { return }
        guard [.authorized, .provisional, .ephemeral].contains(permission) else {
            status = .permissionDenied
            return
        }

        if status != .registered { status = .registering }
        UIApplication.shared.registerForRemoteNotifications()
    }

    func enable() async {
        guard let uid = Auth.auth().currentUser?.uid, removalTask == nil else { return }
        status = .registering
        do {
            _ = try await LocalPaymentNotifications.shared.requestAuthorization()
            guard Auth.auth().currentUser?.uid == uid, removalTask == nil else { return }
            defaults.set(true, forKey: preferenceKey(uid))
            await refresh()
        } catch {
            logger.error("Notification permission request failed: \(error.localizedDescription, privacy: .private)")
            status = .failed
        }
    }

    func disable() async {
        guard let uid = Auth.auth().currentUser?.uid, removalTask == nil else { return }
        defaults.removeObject(forKey: preferenceKey(uid))
        isEnabled = false
        status = await removeRegistration(for: uid) ? .disabled : .removalFailed
    }

    func prepareForSignOut(_ uid: String, accountDeleted: Bool = false) async {
        if accountDeleted { defaults.removeObject(forKey: preferenceKey(uid)) }
        isEnabled = false
        _ = await removeRegistration(for: uid, accountDeleted: accountDeleted)
        shouldOpenGmail = false
        status = .disabled
    }

    func didRegisterForRemoteNotifications(deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
        registerDevice()
    }

    func registrationFailed(_ error: Error) {
        guard let uid = Auth.auth().currentUser?.uid, canRegister(for: uid) else { return }
        logger.error("APNs registration failed: \(error.localizedDescription, privacy: .private)")
        status = .failed
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard fcmToken != nil else { return }
        Task { @MainActor [weak self] in self?.registerDevice() }
    }

    private func preferenceKey(_ uid: String) -> String { "gmailPush.enabled.\(uid)" }

    private func canRegister(for uid: String) -> Bool {
        removalTask == nil && isEnabled && Auth.auth().currentUser?.uid == uid && defaults.bool(forKey: preferenceKey(uid))
    }

    private func registerDevice() {
        guard registrationTask == nil, Messaging.messaging().apnsToken != nil,
              let uid = Auth.auth().currentUser?.uid, canRegister(for: uid) else { return }

        registrationTask = Task {
            defer { registrationTask = nil }
            let permission = await LocalPaymentNotifications.shared.authorizationStatus()
            guard canRegister(for: uid), [.authorized, .provisional, .ephemeral].contains(permission) else { return }
            do {
                let token = try await Messaging.messaging().token()
                guard canRegister(for: uid) else { return }
                if registeredToken != token || defaults.string(forKey: registeredUserKey) != uid {
                    defaults.set(uid, forKey: registeredUserKey)
                    _ = try await callable("registerPushDevice").call([
                        "deviceId": deviceId,
                        "token": token,
                        "platform": "ios",
                        "scheduledGmailSync": true
                    ])
                    registeredToken = token
                }
                if canRegister(for: uid) { status = .registered }
            } catch {
                logger.error("FCM registration failed: \(error.localizedDescription, privacy: .private)")
                if canRegister(for: uid) { status = .failed }
            }
        }
    }

    private func callable(_ name: String) -> HTTPSCallable {
        let function = Functions.functions(region: AppConfiguration.functionsRegion).httpsCallable(name)
        function.timeoutInterval = 10
        return function
    }

    private func removeRegistration(for uid: String, accountDeleted: Bool = false) async -> Bool {
        if let removalTask { return await removalTask.value }
        let task = Task { await unregisterDevice(for: uid, accountDeleted: accountDeleted) }
        removalTask = task
        defer { removalTask = nil }
        return await task.value
    }

    private func unregisterDevice(for uid: String, accountDeleted: Bool) async -> Bool {
        await registrationTask?.value
        UIApplication.shared.unregisterForRemoteNotifications()
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications()
        let gmailIds = delivered.filter {
            $0.request.content.userInfo["type"] as? String == Self.notificationType
        }.map(\.request.identifier)
        center.removeDeliveredNotifications(withIdentifiers: gmailIds)

        registeredToken = nil
        guard defaults.string(forKey: registeredUserKey) == uid else { return true }
        if !accountDeleted {
            do {
                _ = try await callable("unregisterPushDevice").call(["deviceId": deviceId])
            } catch {
                logger.error("Push device removal failed: \(error.localizedDescription, privacy: .private)")
                do {
                    try await Messaging.messaging().deleteToken()
                } catch {
                    logger.error("FCM token removal failed: \(error.localizedDescription, privacy: .private)")
                    return false
                }
            }
        }
        defaults.removeObject(forKey: registeredUserKey)
        return true
    }
}
