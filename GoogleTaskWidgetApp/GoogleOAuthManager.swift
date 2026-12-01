import AppKit
import CryptoKit
import Foundation
import Network

enum GoogleOAuthError: LocalizedError {
    case missingClientID
    case listenerFailed(String)
    case cancelledOrTimedOut
    case oauthError(String)
    case invalidState
    case tokenExchangeFailed(String)
    case invalidCredentialsJSON

    var errorDescription: String? {
        switch self {
        case .missingClientID:
            return "Masukkan OAuth Client ID terlebih dahulu (atau impor credentials.json)."
        case let .listenerFailed(msg):
            return "Gagal membuka server lokal OAuth: \(msg)"
        case .cancelledOrTimedOut:
            return "Login Google dibatalkan atau melebihi batas waktu (3 menit)."
        case let .oauthError(msg):
            return "Google menolak login: \(msg)"
        case .invalidState:
            return "Verifikasi keamanan state OAuth tidak cocok."
        case let .tokenExchangeFailed(msg):
            return "Gagal menukar kode OAuth menjadi token: \(msg)"
        case .invalidCredentialsJSON:
            return "Format file credentials.json tidak dikenali. Pastikan kamu mengunduh OAuth Client tipe 'Desktop app' dari Google Cloud Console."
        }
    }
}

/// Handles Google OAuth 2.0 Authorization Code Flow with PKCE using an ephemeral localhost loopback server (RFC 8252).
/// Works directly with Google Cloud Console "Desktop app" OAuth 2.0 Client IDs.
final class GoogleOAuthManager: @unchecked Sendable {
    static let shared = GoogleOAuthManager()

    private init() {}

    /// Parses a Google Cloud Console downloaded `credentials.json` (Desktop app / installed format).
    static func parseCredentialsJSON(data: Data) throws -> OAuthCredentials {
        struct InstalledWrapper: Decodable {
            struct Inner: Decodable {
                let client_id: String
                let client_secret: String?
            }
            let installed: Inner?
            let web: Inner?
        }

        let decoded = try JSONDecoder().decode(InstalledWrapper.self, from: data)
        if let inner = decoded.installed ?? decoded.web, !inner.client_id.isEmpty {
            return OAuthCredentials(
                clientID: inner.client_id.trimmingCharacters(in: .whitespacesAndNewlines),
                clientSecret: (inner.client_secret ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        throw GoogleOAuthError.invalidCredentialsJSON
    }

    func signIn(credentials: OAuthCredentials, scope: String = AppConfig.googleTasksScope) async throws -> OAuthTokens {
        let clientID = credentials.clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clientID.isEmpty else {
            throw GoogleOAuthError.missingClientID
        }

        let codeVerifier = generateRandomBase64URL(byteCount: 32)
        let codeChallenge = sha256Base64URL(codeVerifier)
        let state = generateRandomBase64URL(byteCount: 16)

        // Start ephemeral loopback HTTP server on 127.0.0.1
        let server = LoopbackOAuthServer()
        let port = try await server.start()
        let redirectURI = "http://127.0.0.1:\(port)/callback"

        var authComponents = URLComponents(string: AppConfig.googleAuthEndpoint)!
        authComponents.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "select_account consent"),
        ]

        guard let authURL = authComponents.url else {
            server.stop()
            throw GoogleOAuthError.oauthError("URL OAuth tidak valid")
        }

        await MainActor.run {
            NSWorkspace.shared.open(authURL)
        }

        let callbackQuery = try await server.waitForCallback(timeoutSeconds: 180)
        server.stop()

        if let error = callbackQuery["error"] {
            throw GoogleOAuthError.oauthError(error)
        }
        guard callbackQuery["state"] == state else {
            throw GoogleOAuthError.invalidState
        }
        guard let code = callbackQuery["code"], !code.isEmpty else {
            throw GoogleOAuthError.oauthError("Kode otorisasi tidak ditemukan")
        }

        return try await exchangeCodeForTokens(
            code: code,
            redirectURI: redirectURI,
            codeVerifier: codeVerifier,
            credentials: credentials
        )
    }

    private func exchangeCodeForTokens(
        code: String,
        redirectURI: String,
        codeVerifier: String,
        credentials: OAuthCredentials
    ) async throws -> OAuthTokens {
        guard let url = URL(string: AppConfig.googleTokenEndpoint) else {
            throw GoogleOAuthError.tokenExchangeFailed("Endpoint tidak valid")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var items: [URLQueryItem] = [
            URLQueryItem(name: "client_id", value: credentials.clientID),
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "code_verifier", value: codeVerifier),
            URLQueryItem(name: "grant_type", value: "authorization_code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
        ]
        if !credentials.clientSecret.isEmpty {
            items.append(URLQueryItem(name: "client_secret", value: credentials.clientSecret))
        }

        var comps = URLComponents()
        comps.queryItems = items
        request.httpBody = comps.percentEncodedQuery?.data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GoogleOAuthError.tokenExchangeFailed("Respons tidak valid")
        }
        guard (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw GoogleOAuthError.tokenExchangeFailed(msg)
        }

        struct TokenResponse: Decodable {
            let access_token: String
            let refresh_token: String?
            let expires_in: Int
            let token_type: String?
        }

        let decoded = try JSONDecoder().decode(TokenResponse.self, from: data)
        return OAuthTokens(
            accessToken: decoded.access_token,
            refreshToken: decoded.refresh_token,
            expiresAt: Date().addingTimeInterval(TimeInterval(decoded.expires_in)),
            tokenType: decoded.token_type ?? "Bearer"
        )
    }

    // MARK: - PKCE Helpers

    private func generateRandomBase64URL(byteCount: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        _ = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        return base64URLEncode(Data(bytes))
    }

    private func sha256Base64URL(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return base64URLEncode(Data(digest))
    }

    private func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - Ephemeral Localhost HTTP Loopback Server

private final class LoopbackOAuthServer: @unchecked Sendable {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.ronald.googletaskwidget.oauth.loopback")
    private var callbackContinuation: CheckedContinuation<[String: String], Error>?
    private var hasCompleted = false

    func start() async throws -> UInt16 {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)

        let listener = try NWListener(using: params)
        self.listener = listener

        return try await withCheckedThrowingContinuation { continuation in
            var resumed = false
            listener.stateUpdateHandler = { state in
                guard !resumed else { return }
                switch state {
                case .ready:
                    if let port = listener.port?.rawValue {
                        resumed = true
                        continuation.resume(returning: port)
                    } else {
                        resumed = true
                        continuation.resume(throwing: GoogleOAuthError.listenerFailed("Port tidak tersedia"))
                    }
                case let .failed(error):
                    resumed = true
                    continuation.resume(throwing: GoogleOAuthError.listenerFailed(error.localizedDescription))
                default:
                    break
                }
            }

            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection: connection)
            }
            listener.start(queue: queue)
        }
    }

    func waitForCallback(timeoutSeconds: UInt64) async throws -> [String: String] {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                self.callbackContinuation = continuation
                self.queue.asyncAfter(deadline: .now() + .seconds(Int(timeoutSeconds))) { [weak self] in
                    guard let self, !self.hasCompleted else { return }
                    self.hasCompleted = true
                    self.callbackContinuation?.resume(throwing: GoogleOAuthError.cancelledOrTimedOut)
                    self.callbackContinuation = nil
                    self.stop()
                }
            }
        }
    }

    func stop() {
        queue.async {
            self.listener?.cancel()
            self.listener = nil
        }
    }

    private func handle(connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, _, _ in
            guard let self, let data, let requestStr = String(data: data, encoding: .utf8) else {
                connection.cancel()
                return
            }

            let firstLine = requestStr.split(separator: "\r\n", maxSplits: 1).first ?? ""
            let parts = firstLine.split(separator: " ")
            guard parts.count >= 2 else {
                connection.cancel()
                return
            }

            let pathAndQuery = String(parts[1])
            guard pathAndQuery.hasPrefix("/callback") else {
                let notFound = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(notFound.utf8), completion: .contentProcessed { _ in
                    connection.cancel()
                })
                return
            }

            var queryDict: [String: String] = [:]
            if let comps = URLComponents(string: "http://127.0.0.1" + pathAndQuery) {
                for item in comps.queryItems ?? [] {
                    queryDict[item.name] = item.value ?? ""
                }
            }

            let isSuccess = queryDict["error"] == nil && queryDict["code"] != nil
            let html = isSuccess
                ? """
                <!DOCTYPE html>
                <html lang="id"><head><meta charset="utf-8"><title>Login Berhasil</title>
                <style>body{font-family:-apple-system,sans-serif;display:flex;align-items:center;justify-content:center;height:100vh;margin:0;background:#f5f7fb;color:#1d1d1f;}
                .card{background:#fff;padding:32px 40px;border-radius:16px;box-shadow:0 8px 30px rgba(0,0,0,.08);text-align:center;max-width:420px;}
                h2{margin:0 0 8px;color:#1a73e8;}p{margin:0;color:#5f6368;line-height:1.5;}</style></head>
                <body><div class="card"><h2>✓ Login Google Berhasil</h2>
                <p>Akun Google Tasks kamu sudah terhubung dengan <b>GoogleTaskWidget</b>. Kamu bisa menutup tab ini sekarang.</p></div></body></html>
                """
                : """
                <!DOCTYPE html>
                <html lang="id"><head><meta charset="utf-8"><title>Login Gagal</title>
                <style>body{font-family:-apple-system,sans-serif;display:flex;align-items:center;justify-content:center;height:100vh;margin:0;background:#fdf4f4;color:#1d1d1f;}
                .card{background:#fff;padding:32px 40px;border-radius:16px;box-shadow:0 8px 30px rgba(0,0,0,.08);text-align:center;max-width:420px;}
                h2{margin:0 0 8px;color:#d93025;}p{margin:0;color:#5f6368;}</style></head>
                <body><div class="card"><h2>Login Dibatalkan</h2>
                <p>Silakan kembali ke aplikasi GoogleTaskWidget untuk mencoba lagi.</p></div></body></html>
                """

            let bodyData = Data(html.utf8)
            let response = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(bodyData.count)\r\nConnection: close\r\n\r\n"
            var fullData = Data(response.utf8)
            fullData.append(bodyData)

            connection.send(content: fullData, completion: .contentProcessed { _ in
                connection.cancel()
                self.queue.async {
                    guard !self.hasCompleted else { return }
                    self.hasCompleted = true
                    self.callbackContinuation?.resume(returning: queryDict)
                    self.callbackContinuation = nil
                }
            })
        }
    }
}
