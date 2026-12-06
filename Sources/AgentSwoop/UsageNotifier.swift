import Foundation
import UserNotifications
import AgentSwoopCore

/// The macOS notification centre behind `UsageNotificationDelivering`. It is created only for the real
/// application (never for disposable test storage) and asks for permission only when `requestPermission`
/// is called, which the Settings switch does after the owner turns notifications on.
final class UsageNotifier: NSObject, UsageNotificationDelivering, UNUserNotificationCenterDelegate, @unchecked Sendable {
    private var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    override init() {
        super.init()
        center.delegate = self
    }

    func currentPermission() async -> UsageNotificationPermission {
        Self.map(await center.notificationSettings().authorizationStatus)
    }

    func requestPermission() async -> UsageNotificationPermission {
        // Alert and notification-list only: no sound, no badge.
        _ = try? await center.requestAuthorization(options: [.alert])
        return await currentPermission()
    }

    func deliver(_ content: UsageNotificationContent) async {
        let message = UNMutableNotificationContent()
        message.title = content.title
        message.body = content.body
        message.sound = nil
        message.threadIdentifier = "agentswoop-usage"
        // The identifier is stable per window, so a newer notification replaces the older one.
        try? await center.add(UNNotificationRequest(identifier: content.identifier, content: message, trigger: nil))
    }

    private static func map(_ status: UNAuthorizationStatus) -> UsageNotificationPermission {
        switch status {
        case .authorized, .provisional, .ephemeral: .granted
        case .denied: .denied
        case .notDetermined: .notRequested
        @unknown default: .denied
        }
    }

    // Show banners even while AgentSwoop is the active application (its popover or Settings is open).
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
