import Foundation

enum GoogleTasksError: LocalizedError {
    case notAuthenticated
    case missingCredentials
    case invalidURL
    case httpError(statusCode: Int, message: String)
    case decodingError(String)
    case tokenRefreshFailed(String)

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return "Belum login ke akun Google. Buka Pengaturan untuk menghubungkan akun."
        case .missingCredentials:
            return "Client ID & Client Secret Google belum diisi di Pengaturan."
        case .invalidURL:
            return "URL API tidak valid."
        case let .httpError(code, msg):
            return "Google API error (\(code)): \(msg)"
        case let .decodingError(msg):
            return "Gagal membaca data dari Google: \(msg)"
        case let .tokenRefreshFailed(msg):
            return "Sesi Google berakhir (\(msg)). Silakan login ulang di Pengaturan."
        }
    }
}

actor GoogleTasksAPI {
    static let shared = GoogleTasksAPI()

    private let session: URLSession
    private let store: SharedStore

    init(store: SharedStore = .shared) {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        self.session = URLSession(configuration: config)
        self.store = store
    }

    // MARK: - Token Management

    func validAccessToken() async throws -> String {
        guard let tokens = store.loadTokens() else {
            throw GoogleTasksError.notAuthenticated
        }
        if !tokens.isExpired {
            return tokens.accessToken
        }
        guard let refreshToken = tokens.refreshToken, !refreshToken.isEmpty else {
            throw GoogleTasksError.tokenRefreshFailed("Tidak ada refresh token")
        }
        let refreshed = try await refreshAccessToken(refreshToken: refreshToken)
        store.saveTokens(refreshed)
        return refreshed.accessToken
    }

    private func refreshAccessToken(refreshToken: String) async throws -> OAuthTokens {
        guard let creds = store.loadCredentials(), !creds.clientID.isEmpty else {
            throw GoogleTasksError.missingCredentials
        }
        guard let url = URL(string: AppConfig.googleTokenEndpoint) else {
            throw GoogleTasksError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var bodyItems: [URLQueryItem] = [
            URLQueryItem(name: "client_id", value: creds.clientID),
            URLQueryItem(name: "refresh_token", value: refreshToken),
            URLQueryItem(name: "grant_type", value: "refresh_token"),
        ]
        if !creds.clientSecret.isEmpty {
            bodyItems.append(URLQueryItem(name: "client_secret", value: creds.clientSecret))
        }
        var comps = URLComponents()
        comps.queryItems = bodyItems
        request.httpBody = comps.percentEncodedQuery?.data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GoogleTasksError.tokenRefreshFailed("Respons server tidak valid")
        }
        guard (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw GoogleTasksError.tokenRefreshFailed(msg)
        }

        struct TokenResponse: Decodable {
            let access_token: String
            let expires_in: Int
            let token_type: String?
            let refresh_token: String?
        }

        let decoded = try JSONDecoder().decode(TokenResponse.self, from: data)
        return OAuthTokens(
            accessToken: decoded.access_token,
            refreshToken: decoded.refresh_token ?? refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(decoded.expires_in)),
            tokenType: decoded.token_type ?? "Bearer"
        )
    }

    // MARK: - Google Tasks API v1

    func fetchTaskLists() async throws -> [GoogleTaskList] {
        let data = try await authorizedRequest(path: "/users/@me/lists?maxResults=100", method: "GET")
        struct ListsResponse: Decodable {
            let items: [GoogleTaskList]?
        }
        let decoded = try JSONDecoder().decode(ListsResponse.self, from: data)
        return decoded.items ?? []
    }

    func fetchTasks(in list: GoogleTaskList, showCompleted: Bool = true) async throws -> [GoogleTask] {
        let encodedListId = list.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? list.id
        let query = "maxResults=100&showCompleted=\(showCompleted ? "true" : "false")&showHidden=false"
        let data = try await authorizedRequest(path: "/lists/\(encodedListId)/tasks?\(query)", method: "GET")

        struct APITask: Decodable {
            let id: String
            let title: String?
            let notes: String?
            let status: String?
            let due: String?
            let updated: String?
            let completed: String?
            let position: String?
        }
        struct TasksResponse: Decodable {
            let items: [APITask]?
        }

        let decoded = try JSONDecoder().decode(TasksResponse.self, from: data)
        return (decoded.items ?? []).compactMap { item in
            let title = (item.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            return GoogleTask(
                id: item.id,
                taskListId: list.id,
                taskListTitle: list.title,
                title: title,
                notes: item.notes,
                status: item.status ?? "needsAction",
                due: item.due,
                updated: item.updated,
                completed: item.completed,
                position: item.position
            )
        }
    }

    /// Fetches Google Tasks (if signed in) and Google Classroom (if signed in), merging both into SharedStore.
    func syncAll() async throws -> CachedTasksSnapshot {
        let hasTasksAuth = store.loadTokens() != nil
        let hasClassroomAuth = store.loadClassroomTokens() != nil

        var combinedLists: [GoogleTaskList] = []
        var combinedTasks: [GoogleTask] = []
        var syncErrors: [String] = []

        if hasTasksAuth {
            do {
                let lists = try await fetchTaskLists()
                combinedLists.append(contentsOf: lists)

                try await withThrowingTaskGroup(of: [GoogleTask].self) { group in
                    for list in lists {
                        group.addTask {
                            try await self.fetchTasks(in: list, showCompleted: true)
                        }
                    }
                    for try await listTasks in group {
                        combinedTasks.append(contentsOf: listTasks)
                    }
                }
            } catch {
                syncErrors.append("Tasks: \(error.localizedDescription)")
                // Preserve existing Google Tasks cache if only Tasks failed
                let prev = store.loadSnapshot()
                combinedLists.append(contentsOf: prev.taskLists.filter { $0.source == .googleTasks })
                combinedTasks.append(contentsOf: prev.tasks.filter { $0.source == .googleTasks })
            }
        }

        if hasClassroomAuth {
            do {
                let gc = try await GoogleClassroomAPI.shared.fetchClassroomData()
                combinedLists.append(contentsOf: gc.lists)
                combinedTasks.append(contentsOf: gc.tasks)
            } catch {
                syncErrors.append("Classroom: \(error.localizedDescription)")
                let prev = store.loadSnapshot()
                combinedLists.append(contentsOf: prev.taskLists.filter { $0.source == .googleClassroom })
                combinedTasks.append(contentsOf: prev.tasks.filter { $0.source == .googleClassroom })
            }
        }

        if !syncErrors.isEmpty && combinedTasks.isEmpty {
            throw GoogleTasksError.httpError(statusCode: 0, message: syncErrors.joined(separator: " | "))
        }

        let snapshot = CachedTasksSnapshot(
            taskLists: combinedLists,
            tasks: combinedTasks,
            lastUpdated: Date(),
            lastError: syncErrors.isEmpty ? nil : syncErrors.joined(separator: " | ")
        )
        store.saveSnapshotSync(snapshot)
        return snapshot
    }

    func createTask(
        listId: String,
        listTitle: String,
        title: String,
        notes: String?,
        dueDate: Date?
    ) async throws -> GoogleTask {
        let encodedListId = listId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? listId

        var payload: [String: Any] = [
            "title": title,
            "status": "needsAction",
        ]
        if let notes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["notes"] = notes
        }
        if let dueDate {
            payload["due"] = DateHelper.formatGoogleDueDate(dueDate)
        }

        let bodyData = try JSONSerialization.data(withJSONObject: payload)
        let data = try await authorizedRequest(
            path: "/lists/\(encodedListId)/tasks",
            method: "POST",
            body: bodyData
        )

        struct CreatedTask: Decodable {
            let id: String
            let title: String?
            let notes: String?
            let status: String?
            let due: String?
            let updated: String?
            let completed: String?
            let position: String?
        }

        let item = try JSONDecoder().decode(CreatedTask.self, from: data)
        return GoogleTask(
            id: item.id,
            taskListId: listId,
            taskListTitle: listTitle,
            title: item.title ?? title,
            notes: item.notes,
            status: item.status ?? "needsAction",
            due: item.due,
            updated: item.updated,
            completed: item.completed,
            position: item.position
        )
    }

    func setTaskCompleted(taskId: String, taskListId: String, completed: Bool) async throws {
        let encodedListId = taskListId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? taskListId
        let encodedTaskId = taskId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? taskId

        var payload: [String: Any] = [
            "id": taskId,
            "status": completed ? "completed" : "needsAction",
        ]
        if !completed {
            payload["completed"] = NSNull()
        }

        let bodyData = try JSONSerialization.data(withJSONObject: payload)
        _ = try await authorizedRequest(
            path: "/lists/\(encodedListId)/tasks/\(encodedTaskId)",
            method: "PATCH",
            body: bodyData
        )
    }

    func deleteTask(taskId: String, taskListId: String) async throws {
        let encodedListId = taskListId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? taskListId
        let encodedTaskId = taskId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? taskId
        _ = try await authorizedRequest(
            path: "/lists/\(encodedListId)/tasks/\(encodedTaskId)",
            method: "DELETE"
        )
    }

    // MARK: - HTTP Helper

    private func authorizedRequest(path: String, method: String, body: Data? = nil) async throws -> Data {
        let token = try await validAccessToken()
        guard let url = URL(string: AppConfig.googleTasksBaseURL + path) else {
            throw GoogleTasksError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GoogleTasksError.httpError(statusCode: -1, message: "Tidak ada respons HTTP")
        }

        if http.statusCode == 401 {
            // Try one forced refresh if token was revoked/expired early
            if let existing = store.loadTokens(), let refresh = existing.refreshToken {
                let refreshed = try await refreshAccessToken(refreshToken: refresh)
                store.saveTokens(refreshed)
                request.setValue("Bearer \(refreshed.accessToken)", forHTTPHeaderField: "Authorization")
                let (retryData, retryResponse) = try await session.data(for: request)
                if let retryHttp = retryResponse as? HTTPURLResponse, (200..<300).contains(retryHttp.statusCode) {
                    return retryData
                }
            }
            throw GoogleTasksError.tokenRefreshFailed("Unauthorized (401)")
        }

        guard (200..<300).contains(http.statusCode) else {
            let msg = parseGoogleErrorMessage(from: data) ?? "HTTP \(http.statusCode)"
            throw GoogleTasksError.httpError(statusCode: http.statusCode, message: msg)
        }
        return data
    }

    private func parseGoogleErrorMessage(from data: Data) -> String? {
        struct ErrorWrapper: Decodable {
            struct Inner: Decodable { let message: String? }
            let error: Inner?
        }
        if let wrapped = try? JSONDecoder().decode(ErrorWrapper.self, from: data),
           let msg = wrapped.error?.message {
            return msg
        }
        return String(data: data, encoding: .utf8)
    }
}
