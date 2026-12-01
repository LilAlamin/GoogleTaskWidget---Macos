import AppIntents
import Foundation
import WidgetKit

// MARK: - Interactive Widget Intents

struct ToggleTaskCompletionIntent: AppIntent {
    static var title: LocalizedStringResource = "Tandai Task Selesai"
    static var description = IntentDescription("Mengubah status selesai sebuah task Google Tasks langsung dari widget.")

    @Parameter(title: "Task ID")
    var taskId: String

    @Parameter(title: "Task List ID")
    var taskListId: String

    @Parameter(title: "Mark Completed")
    var markCompleted: Bool

    init() {
        self.taskId = ""
        self.taskListId = ""
        self.markCompleted = true
    }

    init(taskId: String, taskListId: String, markCompleted: Bool) {
        self.taskId = taskId
        self.taskListId = taskListId
        self.markCompleted = markCompleted
    }

    func perform() async throws -> some IntentResult {
        let store = SharedStore.shared
        var snapshot = store.loadSnapshot()
        let settings = store.loadSettings()

        // 1. Optimistically update local cache so widget refreshes immediately
        if let idx = snapshot.tasks.firstIndex(where: { $0.id == taskId && $0.taskListId == taskListId }) {
            snapshot.tasks[idx].status = markCompleted ? "completed" : "needsAction"
            snapshot.tasks[idx].completed = markCompleted ? ISO8601DateFormatter().string(from: Date()) : nil
            snapshot.lastUpdated = Date()
            store.saveSnapshotSync(snapshot)
        }

        // 2. Sync to Google Tasks API unless in Demo Mode
        if !settings.demoMode && store.loadTokens() != nil {
            do {
                try await GoogleTasksAPI.shared.setTaskCompleted(
                    taskId: taskId,
                    taskListId: taskListId,
                    completed: markCompleted
                )
            } catch {
                // Revert optimistic change on API failure
                if let idx = snapshot.tasks.firstIndex(where: { $0.id == taskId && $0.taskListId == taskListId }) {
                    snapshot.tasks[idx].status = markCompleted ? "needsAction" : "completed"
                    snapshot.lastError = error.localizedDescription
                    store.saveSnapshotSync(snapshot)
                }
            }
        }

        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct RefreshTasksIntent: AppIntent {
    static var title: LocalizedStringResource = "Sinkronkan Google Tasks"
    static var description = IntentDescription("Memuat ulang daftar task terbaru dari Google Tasks.")

    init() {}

    func perform() async throws -> some IntentResult {
        let store = SharedStore.shared
        let settings = store.loadSettings()

        if !settings.demoMode && (store.loadTokens() != nil || store.loadClassroomTokens() != nil) {
            _ = try? await GoogleTasksAPI.shared.syncAll()
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: - Widget Configuration Entities & Intent

struct TaskListEntity: AppEntity, Hashable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Daftar Task"
    static var defaultQuery = TaskListEntityQuery()

    let id: String
    let title: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)")
    }

    static let allLists = TaskListEntity(id: "__ALL__", title: "Semua Daftar")
}

struct TaskListEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [TaskListEntity] {
        let all = availableEntities()
        return identifiers.compactMap { id in
            all.first(where: { $0.id == id })
        }
    }

    func suggestedEntities() async throws -> [TaskListEntity] {
        availableEntities()
    }

    func defaultResult() async -> TaskListEntity? {
        .allLists
    }

    private func availableEntities() -> [TaskListEntity] {
        let snapshot = SharedStore.shared.loadSnapshot()
        var result: [TaskListEntity] = [.allLists]
        result.append(contentsOf: snapshot.taskLists.map {
            TaskListEntity(id: $0.id, title: $0.title)
        })
        return result
    }
}

enum WidgetDueFilterEnum: String, AppEnum {
    case all
    case today
    case overdue
    case upcoming
    case noDueDate

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Filter Tanggal"

    static var caseDisplayRepresentations: [WidgetDueFilterEnum: DisplayRepresentation] = [
        .all: "Semua",
        .today: "Hari Ini",
        .overdue: "Terlambat",
        .upcoming: "Mendatang",
        .noDueDate: "Tanpa Tanggal",
    ]

    var dueDateFilter: DueDateFilter {
        switch self {
        case .all: return .all
        case .today: return .today
        case .overdue: return .overdue
        case .upcoming: return .upcoming
        case .noDueDate: return .noDueDate
        }
    }
}

struct GoogleTasksWidgetConfigurationIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Pengaturan Widget Google Tasks"
    static var description = IntentDescription("Pilih daftar task dan filter tanggal yang ditampilkan di widget.")

    @Parameter(title: "Daftar Task")
    var taskList: TaskListEntity?

    @Parameter(title: "Filter Tanggal", default: .all)
    var dueFilter: WidgetDueFilterEnum

    @Parameter(title: "Tampilkan yang Selesai", default: false)
    var showCompleted: Bool

    init() {}

    var effectiveListId: String? {
        guard let id = taskList?.id, id != TaskListEntity.allLists.id else {
            return nil
        }
        return id
    }
}
