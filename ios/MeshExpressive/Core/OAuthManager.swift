import Foundation
import AuthenticationServices
import CryptoKit
import UIKit

/// Вход через login.mos.ru (OAuth 2.0 + PKCE) с обменом токена mos.ru на JWT МЭШ.
/// Порт data/remote/OAuthManager.kt (только Москва, школа).
@MainActor
final class OAuthManager: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = OAuthManager()

    private let authEndpoint = "https://login.mos.ru/sps/oauth/ae"
    private let tokenEndpoint = "https://login.mos.ru/sps/oauth/te"
    private let registerEndpoint = "https://login.mos.ru/sps/oauth/register"
    private let meshAuthEndpoint = "https://school.mos.ru/v3/auth/sudir/auth"
    private let meshRefreshEndpoint = "https://school.mos.ru/v3/token/refresh"
    private let redirectURI = "dnevnik-mes://oauth2redirect"
    // Android-версия также запрашивает blitz_change_password и blitz_user_rights.
    // Дневнику они не нужны, поэтому здесь убраны.
    private let scopes = "birthday+contacts+openid+profile+snils+blitz_qr_auth"
    /// Тип устройства, под которым регистрируется клиент. Значение из рабочей Android-версии.
    private let deviceType = "android_phone"

    private let session = Session.shared
    private var webSession: ASWebAuthenticationSession?
    /// Клиент, зарегистрированный в этом запуске: код авторизации выписан именно на него.
    private var registeredClient: (String, String)?

    enum AuthError: LocalizedError {
        case message(String)
        var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
    }

    // MARK: Public

    func login() async throws {
        let (clientId, _) = try await getOrRegisterClient(force: false)
        let verifier = Self.codeVerifier()
        session.oauthCodeVerifier = verifier
        let state = UUID().uuidString
        // Как java.net.URLEncoder в Android-версии: буквы, цифры и "-._*" не кодируются.
        var allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        allowed.insert(charactersIn: "-._*")
        let enc: (String) -> String = { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0 }
        let query = "scope=\(scopes)&access_type=offline&response_type=code&state=\(enc(state))" +
            "&client_id=\(enc(clientId))&redirect_uri=\(enc(redirectURI))&prompt=login" +
            "&code_challenge=\(enc(Self.codeChallenge(verifier)))&code_challenge_method=S256"
        guard let url = URL(string: "\(authEndpoint)?\(query)") else { throw AuthError.message("Некорректный URL входа") }

        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let ws = ASWebAuthenticationSession(url: url, callback: .customScheme("dnevnik-mes")) { url, error in
                if let url { cont.resume(returning: url) }
                else { cont.resume(throwing: error ?? AuthError.message("Вход отменён")) }
            }
            ws.presentationContextProvider = self
            ws.prefersEphemeralWebBrowserSession = true
            webSession = ws
            ws.start()
        }
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard items.first(where: { $0.name == "state" })?.value == state else { throw AuthError.message("Несовпадение state") }
        guard let code = items.first(where: { $0.name == "code" })?.value else {
            throw AuthError.message("mos.ru не вернул код авторизации")
        }
        try await exchange(code: code, verifier: verifier)
    }

    /// Обновление токена: сначала refresh МЭШ, затем refresh mos.ru + повторный обмен.
    private var refreshTask: Task<Void, Error>?

    /// Одно обновление на всех: при старте несколько запросов одновременно получают 401, и раньше
    /// каждый обновлял токен сам тем же refresh-токеном. Первый проходил и токен менялся, остальные
    /// получали access_denied от mos.ru.
    func refresh() async throws {
        if let t = refreshTask { return try await t.value }
        let t = Task { try await performRefresh() }
        refreshTask = t
        defer { refreshTask = nil }
        try await t.value
    }

    private func performRefresh() async throws {
        if let meshRefresh = session.meshRefreshToken {
            var req = URLRequest(url: URL(string: meshRefreshEndpoint)!)
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.httpBody = Self.form(["refresh_token": meshRefresh])
            if let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
               let parsed = Self.parseMeshAuth(data), let token = parsed.token {
                session.authToken = token
                if let r = parsed.refresh { session.meshRefreshToken = r }
                return
            }
        }
        guard let mosRefresh = session.mosRefreshToken else { throw AuthError.message("Сессия истекла, войдите снова") }
        let (id, secret) = try await getOrRegisterClient(force: false)
        let data = try await post(tokenEndpoint, form: ["grant_type": "refresh_token", "refresh_token": mosRefresh],
                                  basic: (id, secret))
        try await finishWithMosToken(data)
    }

    // MARK: Private

    private func exchange(code: String, verifier: String) async throws {
        var lastError: Error?
        for attempt in 0...1 {
            let (id, secret) = try await getOrRegisterClient(force: attempt > 0)
            do {
                let data = try await post(tokenEndpoint, form: [
                    "grant_type": "authorization_code", "code": code,
                    "redirect_uri": redirectURI, "code_verifier": verifier,
                ], basic: (id, secret))
                try await finishWithMosToken(data)
                return
            } catch let HTTPFailure.status(code, body) where (code == 400 || code == 401) &&
                        (body.contains("invalid_client") || body.contains("unauthorized_client")) {
                session.oauthClientId = nil; session.oauthClientSecret = nil; registeredClient = nil
                lastError = AuthError.message("Клиент отклонён: \(body)")
            }
        }
        throw lastError ?? AuthError.message("Ошибка обмена кода mos.ru")
    }

    private func finishWithMosToken(_ data: Data) async throws {
        struct MosToken: Decodable { let access_token: String; let refresh_token: String? }
        let mos = try JSONDecoder().decode(MosToken.self, from: data)
        session.mosAccessToken = mos.access_token
        if let r = mos.refresh_token { session.mosRefreshToken = r }

        var req = URLRequest(url: URL(string: meshAuthEndpoint)!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "user_authentication_for_mobile_request": ["mos_access_token": mos.access_token],
        ])
        let (body, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw AuthError.message(status >= 500
                ? "Сервер МЭШ временно недоступен (HTTP \(status)). Попробуйте позже."
                : "МЭШ отклонил вход (HTTP \(status)): \(String(decoding: body.prefix(200), as: UTF8.self))")
        }
        guard let parsed = Self.parseMeshAuth(body), let token = parsed.token else {
            throw AuthError.message("Сервер не вернул токен МЭШ")
        }
        session.authToken = token
        if let r = parsed.refresh { session.meshRefreshToken = r }
        if let p = parsed.profileId { session.profileId = p }
    }

    private func getOrRegisterClient(force: Bool) async throws -> (String, String) {
        if !force, let c = registeredClient { return c }
        if !force, let id = session.oauthClientId, let secret = session.oauthClientSecret { return (id, secret) }
        var req = URLRequest(url: URL(string: registerEndpoint)!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(AuthConstants.initialAccessToken)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "software_id": "dnevnik-mes", "device_type": deviceType,
            "software_statement": AuthConstants.softwareStatement,
        ])
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw AuthError.message("Ошибка регистрации клиента OAuth: HTTP \(status)")
        }
        struct Reg: Decodable { let client_id: String; let client_secret: String }
        let reg = try JSONDecoder().decode(Reg.self, from: data)
        session.oauthClientId = reg.client_id
        session.oauthClientSecret = reg.client_secret
        session.oauthClientRegisteredAt = Date().timeIntervalSince1970
        registeredClient = (reg.client_id, reg.client_secret)
        return (reg.client_id, reg.client_secret)
    }

    enum HTTPFailure: LocalizedError {
        case status(Int, String)
        var errorDescription: String? {
            if case .status(let code, let body) = self { return "Ошибка обмена кода mos.ru: HTTP \(code) \(body.prefix(300))" }
            return nil
        }
    }

    private func post(_ url: String, form: [String: String], basic: (String, String)) async throws -> Data {
        var req = URLRequest(url: URL(string: url)!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("Basic " + Data("\(basic.0):\(basic.1)".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        req.httpBody = Self.form(form)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw HTTPFailure.status(status, String(decoding: data, as: UTF8.self)) }
        return data
    }

    private static func form(_ params: [String: String]) -> Data {
        var allowed = CharacterSet.alphanumerics; allowed.insert(charactersIn: "-._~")
        return Data(params.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0.value)" }
            .joined(separator: "&").utf8)
    }

    static func parseMeshAuth(_ data: Data) -> (token: String?, refresh: String?, profileId: String?)? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let t = (root["user_authentication_for_mobile_response"] as? [String: Any]) ?? root
        func str(_ k: String) -> String? {
            if let s = t[k] as? String { return s }
            if let n = t[k] as? NSNumber { return n.stringValue }
            return nil
        }
        let profile = str("profile_id") ?? (root["profile_id"] as? NSNumber)?.stringValue
        return (str("mesh_access_token") ?? str("token") ?? str("access_token"),
                str("mesh_refresh_token") ?? str("refreshToken") ?? str("refresh_token"),
                profile)
    }

    private static func codeVerifier() -> String {
        // Как в Android: 48 случайных байт в base64url без паддинга.
        var bytes = [UInt8](repeating: 0, count: 48)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func codeChallenge(_ verifier: String) -> String {
        Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.compactMap(\.keyWindow).first ?? UIWindow(windowScene: scenes.first!)
    }
}
