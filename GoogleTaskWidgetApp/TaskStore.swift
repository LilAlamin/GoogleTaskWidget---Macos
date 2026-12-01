import Combine
import Foundation
import SwiftUI
import WidgetKit

struct TaskSummaryCounts: Equatable {
    var incomplete: Int = 0
    var overdue: Int = 0
    var today: Int = 0
    var upcoming: Int = 0
    var completed: Int = 0
    var classroomActive: Int = 0
    var tasksActive: Int = 0
    var activeByListId: [String: Int] = [:]
}

@MainActor
final class TaskStore: ObservableObject {
    @Published var snapshot: CachedTasksSnapshot {
        didSet { recomputeDerivedData() }
    }
    @Published var settings: AppSettings {
        didSet { recomputeFilteredTasks() }
    }
    @Published var credentials: OAuthCredentials
    @Published var isAuthenticated: Bool
    @Published var isClassroomAuthenticated: Bool
    @Published var isSyncing: Bool = false
    @Published var isSigningIn: Bool = false
    @Published var isSigningInClassroom: Bool = false
    @Published var errorMessage: String?
    @Published var statusMessage: String?
    @Published var selectedTaskForDetail: GoogleTask?
    @Published private(set) var counts: TaskSummaryCounts = TaskSummaryCounts()
    @Published private(set) var filteredTasks: [GoogleTask] = []
    @Published private(set) var sortedAllTasks: [GoogleTask] = []

    private let store = SharedStore.shared
    private var syncTimer: Timer?
    private var lastSyncAttempt: Date = .distantPast
    private var cancellables = Set<AnyCancellable>()

    init() {
        let loadedSettings = SharedStore.shared.loadSettings()
        let loadedSnapshot = SharedStore.shared.loadSnapshot()
        let loadedCreds = SharedStore.shared.loadCredentials() ?? OAuthCredentials(clientID: "", clientSecret: "")
        let hasTokens = SharedStore.shared.loadTokens() != nil
        let hasClassroomTokens = SharedStore.shared.loadClassroomTokens() != nil

        self.settings = loadedSettings
        self.snapshot = loadedSnapshot
        self.credentials = loadedCreds
        self.isAuthenticated = hasTokens
        self.isClassroomAuthenticated = hasClassroomTokens
        recomputeDerivedData()

        NotificationCenter.default.publisher(for: .tasksDidChangeExternally)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.reloadFromDisk()
            }
            .store(in: &cancellables)

        scheduleAutoSyncTimer()

        if loadedSettings.demoMode && loadedSnapshot.tasks.isEmpty {
            enableDemoMode(true)
        } else if (hasTokens || hasClassroomTokens) && !loadedSettings.demoMode {
            Task { await syncNow() }
        }
    }

    var incompleteCount: Int { counts.incomplete }
    var overdueCount: Int { counts.overdue }
    var todayCount: Int { counts.today }

    private func recomputeDerivedData() {
        var c = TaskSummaryCounts()
        for task in snapshot.tasks {
            if task.isCompleted {
                c.completed += 1
            } else {
                c.incomplete += 1
                if task.isOverdue { c.overdue += 1 }
                if task.isDueToday { c.today += 1 }
                if task.isDueUpcoming { c.upcoming += 1 }
                if task.isClassroom {
                    c.classroomActive += 1
                } else {
                    c.tasksActive += 1
                }
                c.activeByListId[task.taskListId, default: 0] += 1
            }
        }
        counts = c
        sortedAllTasks = SharedStore.filterAndSort(
            tasks: snapshot.tasks,
            listId: nil,
            dueFilter: .all,
            showCompleted: true
        )
        recomputeFilteredTasks()
    }

    private func recomputeFilteredTasks() {
        filteredTasks = SharedStore.filterAndSort(
            tasks: snapshot.tasks,
            listId: settings.selectedListId,
            dueFilter: settings.dueFilter,
            showCompleted: settings.showCompleted,
            sourceFilter: settings.sourceFilter
        )
    }

    var hasClassroomDataOrAuth: Bool {
        isClassroomAuthenticated || snapshot.tasks.contains(where: \.isClassroom)
    }

    var isReadyToDisplayTasks: Bool {
        isAuthenticated || isClassroomAuthenticated || settings.demoMode
    }

    var googleTaskListsOnly: [GoogleTaskList] {
        snapshot.taskLists.filter { $0.source == .googleTasks }
    }

    // MARK: - Persistence & Reload

    func reloadFromDisk() {
        snapshot = store.loadSnapshot()
        settings = store.loadSettings()
        isAuthenticated = store.loadTokens() != nil
        isClassroomAuthenticated = store.loadClassroomTokens() != nil
    }

    func selectTaskForDetail(listId: String, taskId: String) {
        reloadFromDisk()
        if let match = snapshot.tasks.first(where: { $0.id == taskId && $0.taskListId == listId }) {
            selectedTaskForDetail = match
        } else if let fallback = snapshot.tasks.first(where: { $0.id == taskId }) {
            selectedTaskForDetail = fallback
        }
    }

    func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        var copy = settings
        mutate(&copy)
        settings = copy
        store.saveSettings(copy)
        scheduleAutoSyncTimer()
        WidgetCenter.shared.reloadAllTimelines()
        Task {
            await NotificationManager.shared.rescheduleReminders(for: snapshot.tasks, settings: copy)
        }
    }

    func saveCredentials() {
        let cleaned = OAuthCredentials(
            clientID: credentials.clientID.trimmingCharacters(in: .whitespacesAndNewlines),
            clientSecret: credentials.clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        credentials = cleaned
        store.saveCredentials(cleaned)
    }

    func importCredentialsJSON(from url: URL) {
        do {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let parsed = try GoogleOAuthManager.parseCredentialsJSON(data: data)
            credentials = parsed
            store.saveCredentials(parsed)
            errorMessage = nil
            statusMessage = "Berhasil impor credentials.json!"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Demo Mode

    func enableDemoMode(_ enabled: Bool) {
        updateSettings { $0.demoMode = enabled }
        if enabled {
            let demo = DemoDataProvider.sampleSnapshot()
            snapshot = demo
            store.saveSnapshotSync(demo)
            errorMessage = nil
            statusMessage = "Mode Demo aktif — kamu bisa langsung mencoba widget & checklist."
            WidgetCenter.shared.reloadAllTimelines()
            Task {
                await NotificationManager.shared.rescheduleReminders(for: demo.tasks, settings: settings)
            }
        } else {
            if isAuthenticated {
                Task { await syncNow() }
            } else {
                snapshot = .empty
                store.saveSnapshotSync(.empty)
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }

    // MARK: - Authentication

    func signInWithGoogle() async {
        saveCredentials()
        guard !credentials.clientID.isEmpty else {
            errorMessage = GoogleOAuthError.missingClientID.localizedDescription
            return
        }

        isSigningIn = true
        errorMessage = nil
        statusMessage = "Membuka browser untuk login Google Tasks..."

        do {
            let tokens = try await GoogleOAuthManager.shared.signIn(
                credentials: credentials,
                scope: AppConfig.googleTasksScope
            )
            store.saveTokens(tokens)
            isAuthenticated = true
            updateSettings { $0.demoMode = false }
            statusMessage = "Berhasil terhubung ke Google Tasks!"
            await syncNow()
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = nil
        }

        isSigningIn = false
    }

    func signOut() {
        store.saveTokens(nil)
        isAuthenticated = false
        if !settings.demoMode {
            if isClassroomAuthenticated {
                Task { await syncNow() }
            } else {
                snapshot = .empty
                store.saveSnapshotSync(.empty)
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        statusMessage = "Akun Google Tasks telah diputuskan."
        errorMessage = nil
    }

    func signInWithClassroom() async {
        saveCredentials()
        guard !credentials.clientID.isEmpty else {
            errorMessage = GoogleOAuthError.missingClientID.localizedDescription
            return
        }

        isSigningInClassroom = true
        errorMessage = nil
        statusMessage = "Membuka browser — pilih akun Gmail kampus untuk Google Classroom..."

        do {
            let tokens = try await GoogleOAuthManager.shared.signIn(
                credentials: credentials,
                scope: AppConfig.googleClassroomScopes
            )
            store.saveClassroomTokens(tokens)
            isClassroomAuthenticated = true
            updateSettings { $0.demoMode = false }
            statusMessage = "Berhasil terhubung ke Google Classroom (Akun Kampus)!"
            await syncNow()
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = nil
        }

        isSigningInClassroom = false
    }

    func signOutClassroom() {
        store.saveClassroomTokens(nil)
        isClassroomAuthenticated = false
        if !settings.demoMode {
            if isAuthenticated {
                Task { await syncNow() }
            } else {
                snapshot = .empty
                store.saveSnapshotSync(.empty)
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        statusMessage = "Akun Google Classroom telah diputuskan."
        errorMessage = nil
    }

    // MARK: - Sync & Task Actions

    func syncIfStale(minAgeSeconds: TimeInterval = 10) async {
        guard Date().timeIntervalSince(lastSyncAttempt) >= minAgeSeconds else { return }
        await syncNow(forceWidgetReload: false)
    }

    func syncNow(forceWidgetReload: Bool = true) async {
        if settings.demoMode {
            WidgetCenter.shared.reloadAllTimelines()
            return
        }
        guard isAuthenticated || isClassroomAuthenticated else { return }
        guard !isSyncing else { return }

        isSyncing = true
        lastSyncAttempt = Date()
        errorMessage = nil

        let previousTasks = snapshot.tasks
        let previousLists = snapshot.taskLists

        do {
            let synced = try await GoogleTasksAPI.shared.syncAll()
            snapshot = synced
            statusMessage = nil
            if let partialErr = synced.lastError {
                errorMessage = partialErr
            }

            let didChange = (synced.tasks != previousTasks) || (synced.taskLists != previousLists)
            if forceWidgetReload || didChange {
                WidgetCenter.shared.reloadAllTimelines()
            }
            if didChange {
                await NotificationManager.shared.rescheduleReminders(for: synced.tasks, settings: settings)
            }
        } catch {
            errorMessage = error.localizedDescription
        }

        isSyncing = false
    }

    func toggleTask(_ task: GoogleTask) async {
        // Google Classroom assignments are submitted on Classroom web, not toggled via Tasks API
        guard !task.isClassroom else { return }
        let newCompleted = !task.isCompleted
        // Optimistic update
        if let idx = snapshot.tasks.firstIndex(where: { $0.id == task.id && $0.taskListId == task.taskListId }) {
            snapshot.tasks[idx].status = newCompleted ? "completed" : "needsAction"
            snapshot.tasks[idx].completed = newCompleted ? ISO8601DateFormatter().string(from: Date()) : nil
            snapshot.lastUpdated = Date()
            store.saveSnapshotSync(snapshot)
            WidgetCenter.shared.reloadAllTimelines()
        }

        if settings.demoMode {
            await NotificationManager.shared.rescheduleReminders(for: snapshot.tasks, settings: settings)
            return
        }

        do {
            try await GoogleTasksAPI.shared.setTaskCompleted(
                taskId: task.id,
                taskListId: task.taskListId,
                completed: newCompleted
            )
            await NotificationManager.shared.rescheduleReminders(for: snapshot.tasks, settings: settings)
        } catch {
            // Revert on failure
            if let idx = snapshot.tasks.firstIndex(where: { $0.id == task.id && $0.taskListId == task.taskListId }) {
                snapshot.tasks[idx].status = task.status
                snapshot.tasks[idx].completed = task.completed
                store.saveSnapshotSync(snapshot)
                WidgetCenter.shared.reloadAllTimelines()
            }
            errorMessage = error.localizedDescription
        }
    }

    func addTask(title: String, notes: String?, listId: String?, dueDate: Date?) async {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let targetList = googleTaskListsOnly.first(where: { $0.id == listId })
            ?? googleTaskListsOnly.first
            ?? GoogleTaskList(id: "@default", title: "My Tasks", updated: nil)

        if settings.demoMode {
            let newTask = GoogleTask(
                id: "demo-\(UUID().uuidString.prefix(8))",
                taskListId: targetList.id,
                taskListTitle: targetList.title,
                title: trimmed,
                notes: notes?.isEmpty == true ? nil : notes,
                status: "needsAction",
                due: dueDate.map { DateHelper.formatGoogleDueDate($0) },
                updated: ISO8601DateFormatter().string(from: Date()),
                completed: nil,
                position: nil
            )
            snapshot.tasks.insert(newTask, at: 0)
            snapshot.lastUpdated = Date()
            store.saveSnapshotSync(snapshot)
            WidgetCenter.shared.reloadAllTimelines()
            await NotificationManager.shared.rescheduleReminders(for: snapshot.tasks, settings: settings)
            return
        }

        do {
            let created = try await GoogleTasksAPI.shared.createTask(
                listId: targetList.id,
                listTitle: targetList.title,
                title: trimmed,
                notes: notes,
                dueDate: dueDate
            )
            snapshot.tasks.insert(created, at: 0)
            snapshot.lastUpdated = Date()
            store.saveSnapshotSync(snapshot)
            WidgetCenter.shared.reloadAllTimelines()
            await NotificationManager.shared.rescheduleReminders(for: snapshot.tasks, settings: settings)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteTask(_ task: GoogleTask) async {
        guard !task.isClassroom else { return }
        let previousTasks = snapshot.tasks
        snapshot.tasks.removeAll { $0.id == task.id && $0.taskListId == task.taskListId }
        snapshot.lastUpdated = Date()
        store.saveSnapshotSync(snapshot)
        WidgetCenter.shared.reloadAllTimelines()

        if settings.demoMode {
            await NotificationManager.shared.rescheduleReminders(for: snapshot.tasks, settings: settings)
            return
        }

        do {
            try await GoogleTasksAPI.shared.deleteTask(taskId: task.id, taskListId: task.taskListId)
            await NotificationManager.shared.rescheduleReminders(for: snapshot.tasks, settings: settings)
        } catch {
            snapshot.tasks = previousTasks
            store.saveSnapshotSync(snapshot)
            WidgetCenter.shared.reloadAllTimelines()
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Auto Sync Timer

    private func scheduleAutoSyncTimer() {
        syncTimer?.invalidate()
        let interval = TimeInterval(max(1, settings.syncIntervalMinutes) * 60)
        syncTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.syncNow(forceWidgetReload: false)
            }
        }
    }
}
