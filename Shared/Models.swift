import Foundation

enum TaskSource: String, Codable, Hashable, Sendable {
    case googleTasks
    case googleClassroom
}

enum SourceFilter: String, Codable, CaseIterable, Identifiable, Sendable {
    case all
    case googleTasks
    case googleClassroom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: return "Semua"
        case .googleTasks: return "Tasks"
        case .googleClassroom: return "Classroom"
        }
    }
}

struct TaskAttachment: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let title: String
    let url: String
    let kind: String // "drive", "link", "youtube", "form"
}

struct GoogleTaskList: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let title: String
    let updated: String?
    var source: TaskSource

    init(id: String, title: String, updated: String?, source: TaskSource = .googleTasks) {
        self.id = id
        self.title = title
        self.updated = updated
        self.source = source
    }

    enum CodingKeys: String, CodingKey {
        case id, title, updated, source
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        updated = try c.decodeIfPresent(String.self, forKey: .updated)
        source = try c.decodeIfPresent(TaskSource.self, forKey: .source) ?? .googleTasks
    }
}

struct GoogleTask: Identifiable, Codable, Hashable, Sendable {
    let id: String
    var taskListId: String
    var taskListTitle: String
    var title: String
    var notes: String?
    var status: String // "needsAction" or "completed"
    var due: String?   // RFC 3339 timestamp
    var updated: String?
    var completed: String?
    var position: String?
    var source: TaskSource
    var hasDueTime: Bool
    var externalURL: String?
    var attachments: [TaskAttachment]?
    var submissionState: String?
    var maxPoints: Double?

    init(
        id: String,
        taskListId: String,
        taskListTitle: String,
        title: String,
        notes: String?,
        status: String,
        due: String?,
        updated: String?,
        completed: String?,
        position: String?,
        source: TaskSource = .googleTasks,
        hasDueTime: Bool = false,
        externalURL: String? = nil,
        attachments: [TaskAttachment]? = nil,
        submissionState: String? = nil,
        maxPoints: Double? = nil
    ) {
        self.id = id
        self.taskListId = taskListId
        self.taskListTitle = taskListTitle
        self.title = title
        self.notes = notes
        self.status = status
        self.due = due
        self.updated = updated
        self.completed = completed
        self.position = position
        self.source = source
        self.hasDueTime = hasDueTime
        self.externalURL = externalURL
        self.attachments = attachments
        self.submissionState = submissionState
        self.maxPoints = maxPoints
    }

    enum CodingKeys: String, CodingKey {
        case id, taskListId, taskListTitle, title, notes, status, due, updated, completed, position
        case source, hasDueTime, externalURL, attachments, submissionState, maxPoints
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        taskListId = try c.decode(String.self, forKey: .taskListId)
        taskListTitle = try c.decode(String.self, forKey: .taskListTitle)
        title = try c.decode(String.self, forKey: .title)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        status = try c.decode(String.self, forKey: .status)
        due = try c.decodeIfPresent(String.self, forKey: .due)
        updated = try c.decodeIfPresent(String.self, forKey: .updated)
        completed = try c.decodeIfPresent(String.self, forKey: .completed)
        position = try c.decodeIfPresent(String.self, forKey: .position)
        source = try c.decodeIfPresent(TaskSource.self, forKey: .source) ?? .googleTasks
        hasDueTime = try c.decodeIfPresent(Bool.self, forKey: .hasDueTime) ?? false
        externalURL = try c.decodeIfPresent(String.self, forKey: .externalURL)
        attachments = try c.decodeIfPresent([TaskAttachment].self, forKey: .attachments)
        submissionState = try c.decodeIfPresent(String.self, forKey: .submissionState)
        maxPoints = try c.decodeIfPresent(Double.self, forKey: .maxPoints)
    }

    var isCompleted: Bool {
        status == "completed"
    }

    var isClassroom: Bool {
        source == .googleClassroom
    }

    var dueDate: Date? {
        guard let due, !due.isEmpty else { return nil }
        if hasDueTime {
            return DateHelper.parseISO8601DateTime(due)
        }
        return DateHelper.parseGoogleDueDate(due)
    }

    var isOverdue: Bool {
        guard !isCompleted, let date = dueDate else { return false }
        if hasDueTime {
            return date < Date()
        }
        let startOfToday = Calendar.current.startOfDay(for: Date())
        return date < startOfToday
    }

    var isDueToday: Bool {
        guard let date = dueDate else { return false }
        return Calendar.current.isDateInToday(date)
    }

    var isDueUpcoming: Bool {
        guard let date = dueDate else { return false }
        if hasDueTime {
            return date > Date() && !Calendar.current.isDateInToday(date)
        }
        let startOfTomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        return date >= startOfTomorrow
    }

    var formattedDueDate: String? {
        guard let date = dueDate else { return nil }
        return DateHelper.formatRelativeDueDate(date, includeTime: hasDueTime)
    }

    var formattedFullDueDate: String? {
        guard let date = dueDate else { return nil }
        return DateHelper.formatFullDueDate(date, includeTime: hasDueTime)
    }

    var detailDeepLinkURL: URL {
        var comps = URLComponents()
        comps.scheme = AppConfig.urlScheme
        comps.host = "task"
        comps.queryItems = [
            URLQueryItem(name: "listId", value: taskListId),
            URLQueryItem(name: "taskId", value: id),
        ]
        return comps.url ?? URL(string: "\(AppConfig.urlScheme)://task")!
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
    var sourceFilter: SourceFilter = .all
    var showCompleted: Bool = false
    var syncIntervalMinutes: Int = AppConfig.defaultSyncIntervalMinutes
    var notificationsEnabled: Bool = true
    var reminderHour: Int = AppConfig.defaultReminderHour
    var reminderMinute: Int = AppConfig.defaultReminderMinute
    var demoMode: Bool = false

    init() {}

    enum CodingKeys: String, CodingKey {
        case selectedListId, dueFilter, sourceFilter, showCompleted
        case syncIntervalMinutes, notificationsEnabled, reminderHour, reminderMinute, demoMode
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        selectedListId = try c.decodeIfPresent(String.self, forKey: .selectedListId)
        dueFilter = try c.decodeIfPresent(DueDateFilter.self, forKey: .dueFilter) ?? .all
        sourceFilter = try c.decodeIfPresent(SourceFilter.self, forKey: .sourceFilter) ?? .all
        showCompleted = try c.decodeIfPresent(Bool.self, forKey: .showCompleted) ?? false
        syncIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .syncIntervalMinutes) ?? AppConfig.defaultSyncIntervalMinutes
        notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? true
        reminderHour = try c.decodeIfPresent(Int.self, forKey: .reminderHour) ?? AppConfig.defaultReminderHour
        reminderMinute = try c.decodeIfPresent(Int.self, forKey: .reminderMinute) ?? AppConfig.defaultReminderMinute
        demoMode = try c.decodeIfPresent(Bool.self, forKey: .demoMode) ?? false
    }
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
    private static let lock = NSLock()

    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let shortDateSameYear: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "id_ID")
        f.dateFormat = "d MMM"
        return f
    }()

    private static let shortDateOtherYear: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "id_ID")
        f.dateFormat = "d MMM yyyy"
        return f
    }()

    private static let timeOnly: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "id_ID")
        f.dateFormat = "HH.mm"
        return f
    }()

    private static let fullDateWithTime: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "id_ID")
        f.dateFormat = "EEEE, d MMMM yyyy • HH.mm"
        return f
    }()

    private static let fullDateOnly: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "id_ID")
        f.dateFormat = "EEEE, d MMMM yyyy"
        return f
    }()

    /// Parses Google Tasks date-only UTC string ("YYYY-MM-DDT00:00:00.000Z") as local start of day.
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
        return parseISO8601DateTime(string)
    }

    static func parseISO8601DateTime(_ string: String) -> Date? {
        lock.lock()
        defer { lock.unlock() }
        if let d = isoFractional.date(from: string) {
            return d
        }
        return isoStandard.date(from: string)
    }

    static func formatGoogleDueDate(_ date: Date) -> String {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 2026
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        return String(format: "%04d-%02d-%02dT00:00:00.000Z", year, month, day)
    }

    static func formatISO8601DateTime(_ date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return isoStandard.string(from: date)
    }

    static func formatRelativeDueDate(_ date: Date, includeTime: Bool) -> String {
        let cal = Calendar.current
        let dayLabel: String
        if cal.isDateInToday(date) {
            dayLabel = "Hari ini"
        } else if cal.isDateInTomorrow(date) {
            dayLabel = "Besok"
        } else if cal.isDateInYesterday(date) {
            dayLabel = "Kemarin"
        } else {
            lock.lock()
            let f = cal.isDate(date, equalTo: Date(), toGranularity: .year) ? shortDateSameYear : shortDateOtherYear
            dayLabel = f.string(from: date)
            lock.unlock()
        }

        if includeTime {
            lock.lock()
            let t = timeOnly.string(from: date)
            lock.unlock()
            return "\(dayLabel), \(t)"
        }
        return dayLabel
    }

    static func formatFullDueDate(_ date: Date, includeTime: Bool) -> String {
        lock.lock()
        defer { lock.unlock() }
        return (includeTime ? fullDateWithTime : fullDateOnly).string(from: date)
    }
}

enum DemoDataProvider {
    static func sampleSnapshot() -> CachedTasksSnapshot {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today)!
        let tonight2359 = cal.date(bySettingHour: 23, minute: 59, second: 0, of: today)!
        let tomorrow2359 = cal.date(bySettingHour: 23, minute: 59, second: 0, of: tomorrow)!

        let lists = [
            GoogleTaskList(id: "demo-list-1", title: "My Tasks", updated: nil, source: .googleTasks),
            GoogleTaskList(id: "demo-list-2", title: "Kerjaan", updated: nil, source: .googleTasks),
            GoogleTaskList(id: "gc:demo-course-1", title: "ALJABAR LINIER A2-3A", updated: nil, source: .googleClassroom),
            GoogleTaskList(id: "gc:demo-course-2", title: "OOP A1-2026-pagi", updated: nil, source: .googleClassroom),
        ]

        let tasks = [
            GoogleTask(
                id: "demo-gc-1",
                taskListId: "gc:demo-course-1",
                taskListTitle: "ALJABAR LINIER A2-3A",
                title: "Basis dan Dimensi",
                notes: "Kerjakan soal latihan Bab 4 nomor 1–5 tentang ruang vektor, basis, dan dimensi. Kumpulkan dalam format PDF maksimal pukul 23.59 WIB.",
                status: "needsAction",
                due: DateHelper.formatISO8601DateTime(tonight2359),
                updated: nil,
                completed: nil,
                position: nil,
                source: .googleClassroom,
                hasDueTime: true,
                externalURL: "https://classroom.google.com/",
                attachments: [
                    TaskAttachment(id: "att-1", title: "Modul Bab 4 - Basis & Dimensi.pdf", url: "https://classroom.google.com/", kind: "drive")
                ],
                submissionState: "CREATED",
                maxPoints: 100
            ),
            GoogleTask(
                id: "demo-gc-2",
                taskListId: "gc:demo-course-2",
                taskListTitle: "OOP A1-2026-pagi",
                title: "Tugas Mandiri Polymorphism & Interface",
                notes: "Buat program Java/Swift yang mendemonstrasikan inheritance, abstract class, dan interface. Sertakan screenshot output dan link repository GitHub.",
                status: "needsAction",
                due: DateHelper.formatISO8601DateTime(tomorrow2359),
                updated: nil,
                completed: nil,
                position: nil,
                source: .googleClassroom,
                hasDueTime: true,
                externalURL: "https://classroom.google.com/",
                attachments: nil,
                submissionState: "NEW",
                maxPoints: 100
            ),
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
                position: "001",
                source: .googleTasks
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
                position: "002",
                source: .googleTasks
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
