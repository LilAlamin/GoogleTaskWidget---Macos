import Foundation

/// Persists cached tasks, app settings, and OAuth credentials/tokens in the App Group shared container
/// so both the main Menu Bar App and the WidgetKit Extension can read and update state seamlessly.
final class SharedStore: @unchecked Sendable {
    static let shared = SharedStore()

    private let fileManager = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let queue = DispatchQueue(label: "com.ronald.googletaskwidget.sharedstore", attributes: .concurrent)

    private init() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec
    }

    var containerDirectory: URL {
        if let groupURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: AppConfig.appGroupID) {
            let dir = groupURL.appendingPathComponent("GoogleTaskWidgetData", isDirectory: true)
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        }
        // Fallback for non-sandboxed runs or tests
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("GoogleTaskWidget", isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var snapshotURL: URL { containerDirectory.appendingPathComponent("tasks_snapshot.json") }
    private var settingsURL: URL { containerDirectory.appendingPathComponent("settings.json") }
    private var credentialsURL: URL { containerDirectory.appendingPathComponent("oauth_credentials.json") }
    private var tokensURL: URL { containerDirectory.appendingPathComponent("oauth_tokens.json") }
    private var classroomTokensURL: URL { containerDirectory.appendingPathComponent("classroom_tokens.json") }

    // MARK: - Snapshot

    func loadSnapshot() -> CachedTasksSnapshot {
        queue.sync {
            readJSON(CachedTasksSnapshot.self, from: snapshotURL) ?? .empty
        }
    }

    func saveSnapshot(_ snapshot: CachedTasksSnapshot) {
        queue.async(flags: .barrier) {
            self.writeJSON(snapshot, to: self.snapshotURL, restrictPermissions: false)
        }
    }

    /// Synchronously saves snapshot (useful inside AppIntents before widget reload).
    func saveSnapshotSync(_ snapshot: CachedTasksSnapshot) {
        queue.sync(flags: .barrier) {
            self.writeJSON(snapshot, to: self.snapshotURL, restrictPermissions: false)
        }
    }

    // MARK: - Settings

    func loadSettings() -> AppSettings {
        queue.sync {
            readJSON(AppSettings.self, from: settingsURL) ?? AppSettings()
        }
    }

    func saveSettings(_ settings: AppSettings) {
        queue.sync(flags: .barrier) {
            self.writeJSON(settings, to: self.settingsURL, restrictPermissions: false)
        }
    }

    // MARK: - OAuth Credentials

    func loadCredentials() -> OAuthCredentials? {
        queue.sync {
            readJSON(OAuthCredentials.self, from: credentialsURL)
        }
    }

    func saveCredentials(_ credentials: OAuthCredentials?) {
        queue.sync(flags: .barrier) {
            if let credentials {
                self.writeJSON(credentials, to: self.credentialsURL, restrictPermissions: true)
            } else {
                try? self.fileManager.removeItem(at: self.credentialsURL)
            }
        }
    }

    // MARK: - OAuth Tokens (Google Tasks & Google Classroom)

    func loadTokens() -> OAuthTokens? {
        queue.sync {
            readJSON(OAuthTokens.self, from: tokensURL)
        }
    }

    func saveTokens(_ tokens: OAuthTokens?) {
        queue.sync(flags: .barrier) {
            if let tokens {
                self.writeJSON(tokens, to: self.tokensURL, restrictPermissions: true)
            } else {
                try? self.fileManager.removeItem(at: self.tokensURL)
            }
        }
    }

    func loadClassroomTokens() -> OAuthTokens? {
        queue.sync {
            readJSON(OAuthTokens.self, from: classroomTokensURL)
        }
    }

    func saveClassroomTokens(_ tokens: OAuthTokens?) {
        queue.sync(flags: .barrier) {
            if let tokens {
                self.writeJSON(tokens, to: self.classroomTokensURL, restrictPermissions: true)
            } else {
                try? self.fileManager.removeItem(at: self.classroomTokensURL)
            }
        }
    }

    // MARK: - Filtering & Sorting Helpers

    static func filterAndSort(
        tasks: [GoogleTask],
        listId: String?,
        dueFilter: DueDateFilter,
        showCompleted: Bool,
        sourceFilter: SourceFilter = .all
    ) -> [GoogleTask] {
        tasks
            .filter { task in
                switch sourceFilter {
                case .all:
                    break
                case .googleTasks:
                    if task.source != .googleTasks { return false }
                case .googleClassroom:
                    if task.source != .googleClassroom { return false }
                }
                if let listId, !listId.isEmpty, task.taskListId != listId {
                    return false
                }
                if !showCompleted && task.isCompleted {
                    return false
                }
                return dueFilter.matches(task)
            }
            .sorted { lhs, rhs in
                // Incomplete before completed
                if lhs.isCompleted != rhs.isCompleted {
                    return !lhs.isCompleted
                }
                // Tasks with due dates before those without
                switch (lhs.dueDate, rhs.dueDate) {
                case let (lDate?, rDate?):
                    if lDate != rDate { return lDate < rDate }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    break
                }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
    }

    // MARK: - Private JSON I/O

    private func readJSON<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    private func writeJSON<T: Encodable>(_ value: T, to url: URL, restrictPermissions: Bool) {
        guard let data = try? encoder.encode(value) else { return }
        do {
            try data.write(to: url, options: .atomic)
            if restrictPermissions {
                try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            }
        } catch {
            // Silently ignore write errors in background widget context
        }
    }
}
