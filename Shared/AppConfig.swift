import Foundation

enum AppConfig {
    static let bundleIdentifier = "com.ronald.googletaskwidget"
    static let widgetBundleIdentifier = "com.ronald.googletaskwidget.widget"
    static let urlScheme = "googletaskwidget"

    static let appGroupID: String = {
        if let value = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String,
           !value.isEmpty, !value.contains("$(") {
            return value
        }
        return "B4M72W2LFN.com.ronald.googletaskwidget"
    }()

    static let googleAuthEndpoint = "https://accounts.google.com/o/oauth2/v2/auth"
    static let googleTokenEndpoint = "https://oauth2.googleapis.com/token"
    static let googleTasksBaseURL = "https://tasks.googleapis.com/tasks/v1"
    static let googleClassroomBaseURL = "https://classroom.googleapis.com/v1"

    static let googleTasksScope = "https://www.googleapis.com/auth/tasks"
    static let googleClassroomScopes = [
        "https://www.googleapis.com/auth/classroom.courses.readonly",
        "https://www.googleapis.com/auth/classroom.coursework.me.readonly",
    ].joined(separator: " ")

    static let widgetKind = "GoogleTaskWidget"
    static let defaultSyncIntervalMinutes = 1
    static let defaultReminderHour = 9
    static let defaultReminderMinute = 0
}
