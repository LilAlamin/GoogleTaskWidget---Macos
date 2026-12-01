import Foundation

actor GoogleClassroomAPI {
    static let shared = GoogleClassroomAPI()

    private let session: URLSession
    private let store: SharedStore

    init(store: SharedStore = .shared) {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        self.session = URLSession(configuration: config)
        self.store = store
    }

    // MARK: - Token Management (Separate Campus Account)

    func validAccessToken() async throws -> String {
        guard let tokens = store.loadClassroomTokens() else {
            throw GoogleTasksError.notAuthenticated
        }
        if !tokens.isExpired {
            return tokens.accessToken
        }
        guard let refreshToken = tokens.refreshToken, !refreshToken.isEmpty else {
            throw GoogleTasksError.tokenRefreshFailed("Tidak ada refresh token Classroom")
        }
        let refreshed = try await refreshAccessToken(refreshToken: refreshToken)
        store.saveClassroomTokens(refreshed)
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

    // MARK: - Classroom API v1

    private struct CourseDTO: Decodable {
        let id: String
        let name: String
        let section: String?
        let updateTime: String?
    }

    private struct CoursesResponse: Decodable {
        let courses: [CourseDTO]?
    }

    private struct DueDateDTO: Decodable {
        let year: Int?
        let month: Int?
        let day: Int?
    }

    private struct DueTimeDTO: Decodable {
        let hours: Int?
        let minutes: Int?
        let seconds: Int?
    }

    private struct MaterialDTO: Decodable {
        struct DriveFileWrapper: Decodable {
            struct Inner: Decodable {
                let id: String?
                let title: String?
                let alternateLink: String?
            }
            let driveFile: Inner?
        }
        struct YouTubeDTO: Decodable {
            let id: String?
            let title: String?
            let alternateLink: String?
        }
        struct LinkDTO: Decodable {
            let url: String?
            let title: String?
        }
        struct FormDTO: Decodable {
            let formUrl: String?
            let title: String?
        }

        let driveFile: DriveFileWrapper?
        let youtubeVideo: YouTubeDTO?
        let link: LinkDTO?
        let form: FormDTO?
    }

    private struct CourseWorkDTO: Decodable {
        let id: String
        let title: String?
        let description: String?
        let alternateLink: String?
        let maxPoints: Double?
        let updateTime: String?
        let dueDate: DueDateDTO?
        let dueTime: DueTimeDTO?
        let materials: [MaterialDTO]?
    }

    private struct CourseWorkResponse: Decodable {
        let courseWork: [CourseWorkDTO]?
    }

    private struct SubmissionDTO: Decodable {
        let courseWorkId: String?
        let state: String?
    }

    private struct SubmissionsResponse: Decodable {
        let studentSubmissions: [SubmissionDTO]?
    }

    func fetchClassroomData() async throws -> (lists: [GoogleTaskList], tasks: [GoogleTask]) {
        let data = try await authorizedRequest(path: "/courses?courseStates=ACTIVE&pageSize=100")
        let coursesResp = try JSONDecoder().decode(CoursesResponse.self, from: data)
        let courses = coursesResp.courses ?? []

        let taskLists = courses.map { course in
            GoogleTaskList(
                id: "gc:\(course.id)",
                title: course.name,
                updated: course.updateTime,
                source: .googleClassroom
            )
        }

        var allTasks: [GoogleTask] = []

        try await withThrowingTaskGroup(of: [GoogleTask].self) { group in
            for course in courses {
                group.addTask {
                    try await self.fetchAssignments(for: course)
                }
            }
            for try await courseTasks in group {
                allTasks.append(contentsOf: courseTasks)
            }
        }

        return (taskLists, allTasks)
    }

    private func fetchAssignments(for course: CourseDTO) async throws -> [GoogleTask] {
        let encodedId = course.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? course.id

        // Fetch courseWork and studentSubmissions concurrently
        async let workData = authorizedRequest(path: "/courses/\(encodedId)/courseWork?courseWorkStates=PUBLISHED&pageSize=100")
        async let subData = try? authorizedRequest(path: "/courses/\(encodedId)/courseWork/-/studentSubmissions?userId=me&pageSize=100")

        let works = (try? JSONDecoder().decode(CourseWorkResponse.self, from: try await workData).courseWork) ?? []
        var submissionMap: [String: String] = [:]
        if let rawSubs = await subData,
           let subs = try? JSONDecoder().decode(SubmissionsResponse.self, from: rawSubs).studentSubmissions {
            for sub in subs {
                if let cwId = sub.courseWorkId, let state = sub.state {
                    submissionMap[cwId] = state
                }
            }
        }

        return works.compactMap { work in
            let title = (work.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }

            let subState = submissionMap[work.id] ?? "NEW"
            let isDone = (subState == "TURNED_IN" || subState == "RETURNED")

            let (dueString, hasTime) = parseClassroomDue(date: work.dueDate, time: work.dueTime)
            let attachments = parseAttachments(work.materials)

            return GoogleTask(
                id: "gc:\(course.id):\(work.id)",
                taskListId: "gc:\(course.id)",
                taskListTitle: course.name,
                title: title,
                notes: work.description,
                status: isDone ? "completed" : "needsAction",
                due: dueString,
                updated: work.updateTime,
                completed: isDone ? work.updateTime : nil,
                position: nil,
                source: .googleClassroom,
                hasDueTime: hasTime,
                externalURL: work.alternateLink,
                attachments: attachments.isEmpty ? nil : attachments,
                submissionState: subState,
                maxPoints: work.maxPoints
            )
        }
    }

    /// Converts Google Classroom UTC dueDate + dueTime into an ISO 8601 string.
    private func parseClassroomDue(date: DueDateDTO?, time: DueTimeDTO?) -> (String?, Bool) {
        guard let date, let year = date.year, let month = date.month, let day = date.day else {
            return (nil, false)
        }

        if let time, time.hours != nil || time.minutes != nil {
            var comps = DateComponents()
            comps.timeZone = TimeZone(secondsFromGMT: 0)
            comps.year = year
            comps.month = month
            comps.day = day
            comps.hour = time.hours ?? 0
            comps.minute = time.minutes ?? 0
            comps.second = time.seconds ?? 0
            var utcCal = Calendar(identifier: .gregorian)
            utcCal.timeZone = TimeZone(secondsFromGMT: 0)!
            if let utcDate = utcCal.date(from: comps) {
                return (DateHelper.formatISO8601DateTime(utcDate), true)
            }
        }

        return (String(format: "%04d-%02d-%02dT00:00:00.000Z", year, month, day), false)
    }

    private func parseAttachments(_ materials: [MaterialDTO]?) -> [TaskAttachment] {
        guard let materials else { return [] }
        var result: [TaskAttachment] = []
        for (idx, m) in materials.enumerated() {
            if let df = m.driveFile?.driveFile, let link = df.alternateLink {
                result.append(TaskAttachment(
                    id: df.id ?? "drive-\(idx)",
                    title: df.title ?? "File Google Drive",
                    url: link,
                    kind: "drive"
                ))
            } else if let yt = m.youtubeVideo, let link = yt.alternateLink {
                result.append(TaskAttachment(
                    id: yt.id ?? "yt-\(idx)",
                    title: yt.title ?? "Video YouTube",
                    url: link,
                    kind: "youtube"
                ))
            } else if let link = m.link, let url = link.url {
                result.append(TaskAttachment(
                    id: "link-\(idx)",
                    title: link.title ?? url,
                    url: url,
                    kind: "link"
                ))
            } else if let form = m.form, let url = form.formUrl {
                result.append(TaskAttachment(
                    id: "form-\(idx)",
                    title: form.title ?? "Google Form",
                    url: url,
                    kind: "form"
                ))
            }
        }
        return result
    }

    // MARK: - HTTP Helper

    private func authorizedRequest(path: String) async throws -> Data {
        let token = try await validAccessToken()
        guard let url = URL(string: AppConfig.googleClassroomBaseURL + path) else {
            throw GoogleTasksError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GoogleTasksError.httpError(statusCode: -1, message: "Tidak ada respons HTTP")
        }

        if http.statusCode == 401 {
            if let existing = store.loadClassroomTokens(), let refresh = existing.refreshToken {
                let refreshed = try await refreshAccessToken(refreshToken: refresh)
                store.saveClassroomTokens(refreshed)
                request.setValue("Bearer \(refreshed.accessToken)", forHTTPHeaderField: "Authorization")
                let (retryData, retryResponse) = try await session.data(for: request)
                if let retryHttp = retryResponse as? HTTPURLResponse, (200..<300).contains(retryHttp.statusCode) {
                    return retryData
                }
            }
            throw GoogleTasksError.tokenRefreshFailed("Unauthorized Classroom (401)")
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
