import Foundation

struct GoogleTaskList: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let title: String
    let updated: String?
}

struct GoogleTask: Identifiable, Codable, Hashable, Sendable {
    let id: String
    var taskListId: String
    var taskListTitle: String
    var title: String
    var notes: String?
    var status: String // "needsAction" or "completed"
    var due: String?   // RFC 3339 timestamp from Google Tasks API
    var updated: String?
    var completed: String?
    var position: String?

    var isCompleted: Bool {
        status == "completed"
    }

    /// Parses the RFC 3339 due date returned by Google Tasks API.
    /// Google Tasks stores due dates as YYYY-MM-DDT00:00:00.000Z representing a calendar day.
    var dueDate: Date? {
        guard let due, !due.isEmpty else { return nil }
        return DateHelper.parseGoogleDueDate(due)
    }

    var isOverdue: Bool {
        guard !isCompleted, let date = dueDate else { return false }
        let startOfToday = Calendar.current.startOfDay(for: Date())
        return date < startOfToday
    }

    var isDueToday: Bool {
        guard let date = dueDate else { return false }
        return Calendar.current.isDateInToday(date)
    }

    var isDueUpcoming: Bool {
        guard let date = dueDate else { return false }
        let startOfTomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        return date >= startOfTomorrow
    }

    var formattedDueDate: String? {
        guard let date = dueDate else { return nil }
        let cal = Calendar.current
        if cal.isDateInToday(date) {
            return "Hari ini"
        }
        if cal.isDateInTomorrow(date) {
            return "Besok"
        }
        if cal.isDateInYesterday(date) {
            return "Kemarin"
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "id_ID")
        formatter.dateFormat = cal.isDate(date, equalTo: Date(), toGranularity: .year) ? "d MMM" : "d MMM yyyy"
        return formatter.string(from: date)
    }
}

enum DueDateFilter: String, Codable, CaseIterable, Identifiable, Sendable {
    case all = "all"
    case today = "today"
    case overdue = "overdue"
    case upcoming = "upcoming"
    case noDueDate = "noDueDate"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: return "Semua"
        case .today: return "Hari Ini"
        case .overdue: return "Terlambat"
        case .upcoming: return "Mendatang"
        case .noDueDate: return "Tanpa Tanggal"
        }
    }

    func matches(_ task: GoogleTask) -> Bool {
        switch self {
        case .all:
            return true
        case .today:
            return task.isDueToday
        case .overdue:
            return task.isOverdue
        case .upcoming:
            return task.isDueUpcoming
        case .noDueDate:
            return task.dueDate == nil
        }
    }
}

struct OAuthCredentials: Codable, Equatable, Sendable {
    var clientID: String
    var clientSecret: String
}

struct OAuthTokens: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String?
    var expiresAt: Date
    var tokenType: String

    var isExpired: Bool {
        Date().addingTimeInterval(60) >= expiresAt
    }
}

struct AppSettings: Codable, Equatable, Sendable {
    var selectedListId: String? = nil // nil means all lists
    var dueFilter: DueDateFilter = .all
    var showCompleted: Bool = false
    var syncIntervalMinutes: Int = AppConfig.defaultSyncIntervalMinutes
    var notificationsEnabled: Bool = true
    var reminderHour: Int = AppConfig.defaultReminderHour
    var reminderMinute: Int = AppConfig.defaultReminderMinute
    var demoMode: Bool = false
}

struct CachedTasksSnapshot: Codable, Sendable {
    var taskLists: [GoogleTaskList]
    var tasks: [GoogleTask]
    var lastUpdated: Date
    var lastError: String?

    static let empty = CachedTasksSnapshot(
        taskLists: [],
        tasks: [],
        lastUpdated: .distantPast,
        lastError: nil
    )
}

enum DateHelper {
    /// Google Tasks API returns due dates like "2026-12-01T00:00:00.000Z".
    /// Because Google Tasks represents due dates as date-only values in UTC midnight,
    /// extract YYYY-MM-DD and construct a local Date at start of day to avoid timezone shift.
    static func parseGoogleDueDate(_ string: String) -> Date? {
        let prefix = String(string.prefix(10))
        let parts = prefix.split(separator: "-")
        if parts.count == 3,
           let year = Int(parts[0]),
           let month = Int(parts[1]),
           let day = Int(parts[2]) {
            var comps = DateComponents()
            comps.year = year
            comps.month = month
            comps.day = day
            comps.hour = 0
            comps.minute = 0
            comps.second = 0
            return Calendar.current.date(from: comps)
        }

        let isoWithFractional = ISO8601DateFormatter()
        isoWithFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = isoWithFractional.date(from: string) {
            return d
        }
        let iso = ISO8601DateFormatter()
        return iso.date(from: string)
    }

    static func formatGoogleDueDate(_ date: Date) -> String {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 2026
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        return String(format: "%04d-%02d-%02dT00:00:00.000Z", year, month, day)
    }
}

enum DemoDataProvider {
    static func sampleSnapshot() -> CachedTasksSnapshot {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today)!
        let nextWeek = cal.date(byAdding: .day, value: 4, to: today)!

        let lists = [
            GoogleTaskList(id: "demo-list-1", title: "My Tasks", updated: nil),
            GoogleTaskList(id: "demo-list-2", title: "Kerjaan", updated: nil),
            GoogleTaskList(id: "demo-list-3", title: "Pribadi", updated: nil),
        ]

        let tasks = [
            GoogleTask(
                id: "demo-1",
                taskListId: "demo-list-2",
                taskListTitle: "Kerjaan",
                title: "Review PR & deploy update API",
                notes: "Cek log staging sebelum merge ke main",
                status: "needsAction",
                due: DateHelper.formatGoogleDueDate(today),
                updated: nil,
                completed: nil,
                position: "001"
            ),
            GoogleTask(
                id: "demo-2",
                taskListId: "demo-list-1",
                taskListTitle: "My Tasks",
                title: "Bayar tagihan internet bulan ini",
                notes: "Jatuh tempo kemarin",
                status: "needsAction",
                due: DateHelper.formatGoogleDueDate(yesterday),
                updated: nil,
                completed: nil,
                position: "002"
            ),
            GoogleTask(
                id: "demo-3",
                taskListId: "demo-list-3",
                taskListTitle: "Pribadi",
                title: "Beli kopi & perlengkapan dapur",
                notes: nil,
                status: "needsAction",
                due: DateHelper.formatGoogleDueDate(today),
                updated: nil,
                completed: nil,
                position: "003"
            ),
            GoogleTask(
                id: "demo-4",
                taskListId: "demo-list-2",
                taskListTitle: "Kerjaan",
                title: "Siapkan slide meeting mingguan",
                notes: "Tambahkan metrik Q4",
                status: "needsAction",
                due: DateHelper.formatGoogleDueDate(tomorrow),
                updated: nil,
                completed: nil,
                position: "004"
            ),
            GoogleTask(
                id: "demo-5",
                taskListId: "demo-list-3",
                taskListTitle: "Pribadi",
                title: "Servis motor berkala",
                notes: nil,
                status: "needsAction",
                due: DateHelper.formatGoogleDueDate(nextWeek),
                updated: nil,
                completed: nil,
                position: "005"
            ),
            GoogleTask(
                id: "demo-6",
                taskListId: "demo-list-1",
                taskListTitle: "My Tasks",
                title: "Backup foto ke Google Drive",
                notes: nil,
                status: "completed",
                due: DateHelper.formatGoogleDueDate(today),
                updated: nil,
                completed: DateHelper.formatGoogleDueDate(today),
                position: "006"
            ),
        ]

        return CachedTasksSnapshot(
            taskLists: lists,
            tasks: tasks,
            lastUpdated: Date(),
            lastError: nil
        )
    }
}
