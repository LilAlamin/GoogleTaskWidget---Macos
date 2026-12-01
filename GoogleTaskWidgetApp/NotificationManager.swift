import Foundation
import UserNotifications
import WidgetKit

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = NotificationManager()

    static let categoryID = "GOOGLE_TASK_REMINDER"
    static let completeActionID = "COMPLETE_TASK_ACTION"

    private let center = UNUserNotificationCenter.current()

    private override init() {
        super.init()
    }

    func configure() {
        center.delegate = self

        let completeAction = UNNotificationAction(
            identifier: Self.completeActionID,
            title: "Tandai Selesai",
            options: []
        )
        let category = UNNotificationCategory(
            identifier: Self.categoryID,
            actions: [completeAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func rescheduleReminders(for tasks: [GoogleTask], settings: AppSettings) async {
        // Remove previously scheduled task notifications
        let pending = await center.pendingNotificationRequests()
        let taskIDs = pending.map(\.identifier).filter { $0.hasPrefix("gtask-") }
        center.removePendingNotificationRequests(withIdentifiers: taskIDs)

        guard settings.notificationsEnabled else { return }

        let authSettings = await center.notificationSettings()
        if authSettings.authorizationStatus == .notDetermined {
            _ = await requestAuthorization()
        } else if authSettings.authorizationStatus == .denied {
            return
        }

        let calendar = Calendar.current
        let now = Date()

        // Schedule up to 50 upcoming due tasks (macOS limit is 64 pending local notifications)
        let upcomingTasks = tasks
            .filter { !$0.isCompleted && $0.dueDate != nil }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
            .prefix(50)

        for task in upcomingTasks {
            guard let dueDate = task.dueDate else { continue }
            let fireDate: Date
            if task.hasDueTime {
                // For Classroom assignments with an exact deadline time (e.g. 23:59), remind 2 hours before
                fireDate = dueDate.addingTimeInterval(-2 * 3600)
            } else {
                var comps = calendar.dateComponents([.year, .month, .day], from: dueDate)
                comps.hour = settings.reminderHour
                comps.minute = settings.reminderMinute
                comps.second = 0
                guard let computed = calendar.date(from: comps) else { continue }
                fireDate = computed
            }

            guard fireDate > now else { continue }
            let triggerComps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)

            let content = UNMutableNotificationContent()
            content.title = task.isClassroom ? "Deadline Google Classroom" : "Pengingat Google Tasks"
            content.subtitle = task.taskListTitle
            if task.hasDueTime, let dueLabel = task.formattedDueDate {
                content.body = "\(task.title) (Deadline: \(dueLabel))"
            } else {
                content.body = task.title
            }
            content.sound = .default
            content.categoryIdentifier = task.isClassroom ? "" : Self.categoryID
            content.userInfo = [
                "taskId": task.id,
                "taskListId": task.taskListId,
            ]

            let trigger = UNCalendarNotificationTrigger(dateMatching: triggerComps, repeats: false)
            let request = UNNotificationRequest(
                identifier: "gtask-\(task.taskListId)-\(task.id)",
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    func sendTestNotification() async {
        _ = await requestAuthorization()
        let content = UNMutableNotificationContent()
        content.title = "GoogleTaskWidget Aktif"
        content.body = "Notifikasi pengingat Google Tasks sudah siap digunakan di Mac kamu."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let req = UNNotificationRequest(identifier: "gtask-test-\(UUID().uuidString)", content: content, trigger: trigger)
        try? await center.add(req)
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == Self.completeActionID else { return }
        let userInfo = response.notification.request.content.userInfo
        guard let taskId = userInfo["taskId"] as? String,
              let taskListId = userInfo["taskListId"] as? String else {
            return
        }

        let intent = ToggleTaskCompletionIntent(taskId: taskId, taskListId: taskListId, markCompleted: true)
        _ = try? await intent.perform()
        NotificationCenter.default.post(name: .tasksDidChangeExternally, object: nil)
    }
}

extension Notification.Name {
    static let tasksDidChangeExternally = Notification.Name("GoogleTaskWidget.tasksDidChangeExternally")
}
