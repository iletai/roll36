import Foundation
import os
import UserNotifications

/// "Your roll is ready": one local notification per roll in the tank. Nothing leaves the phone.
@MainActor
final class DevelopReminder {
    private static let prefix = "developed-"
    private let center: UNUserNotificationCenter?

    /// nil center: previews and tests.
    init(center: UNUserNotificationCenter?) {
        self.center = center
    }

    /// Asks for permission the first time a roll goes into the tank, when it is clear what the message is for.
    func schedule(rollID: UUID, film: String, readyAt: Date, now: Date = .now) {
        guard let center, readyAt > now else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Your roll is ready")
        content.body = String(localized: "\(film) has finished developing. Come and see your frames.")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, readyAt.timeIntervalSince(now)), repeats: false)
        let request = UNNotificationRequest(identifier: Self.prefix + rollID.uuidString, content: content, trigger: trigger)
        Task {
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else { return }
                try await center.add(request)
            } catch {
                Log.app.error("reminder not set: \(error)")
            }
        }
    }

    func cancel(rollID: UUID) {
        center?.removePendingNotificationRequests(withIdentifiers: [Self.prefix + rollID.uuidString])
    }

    func cancelAll() {
        center?.removeAllPendingNotificationRequests()
    }

    nonisolated static func isOurs(_ identifier: String) -> Bool { identifier.hasPrefix("developed-") }
}

/// A tap on the message opens the Darkroom. Callbacks come on any thread, so nothing here belongs to the main actor.
final nonisolated class ReminderTaps: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let onOpen: @Sendable () -> Void

    init(onOpen: @escaping @Sendable () -> Void) {
        self.onOpen = onOpen
    }

    func userNotificationCenter(
        _: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void
    ) {
        if DevelopReminder.isOurs(response.notification.request.identifier) { onOpen() }
        done()
    }

    func userNotificationCenter(
        _: UNUserNotificationCenter, willPresent _: UNNotification,
        withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        done([.banner, .sound])
    }
}
