import Foundation

/// HTTP-клиент МЭШ. Порт MeshNetworkClient + интерцепторов из MeshApiService.kt.
/// Токен подставляется только для хостов *.mos.ru по HTTPS.
final class MeshAPI {
    static let shared = MeshAPI()
    private let session = Session.shared
    private let decoder: JSONDecoder = {
        let d = JSONDecoder(); d.keyDecodingStrategy = .convertFromSnakeCase; return d
    }()

    enum APIError: LocalizedError {
        case unauthorized, http(Int, String), noProfile
        var errorDescription: String? {
            switch self {
            case .unauthorized: return "Сессия истекла, войдите снова"
            case .http(let c, let b): return "Ошибка сервера (HTTP \(c)): \(b.prefix(160))"
            case .noProfile: return "Профиль ученика не найден"
            }
        }
    }

    static let familyMobile = "https://school.mos.ru/api/family/mobile/v1/"
    static let eventCalendar = "https://school.mos.ru/api/eventcalendar/v1/"
    static let meals = "https://school.mos.ru/api/food/meals/v3/"

    // MARK: Endpoints

    func profile() async throws -> ProfileResponse {
        try await get(Self.familyMobile + "profile", decode: ProfileResponse.self)
    }

    func events(personGuid: String, from: Date, to: Date) async throws -> [EventItem] {
        try await get(Self.eventCalendar + "api/events", query: [
            "person_ids": personGuid, "begin_date": MeshDate.day.string(from: from),
            "end_date": MeshDate.day.string(from: to), "expand": "homework,materials,marks",
        ], extraHeaders: ["x-mes-role": "student"], decode: EventCalendarResponse.self).response ?? []
    }

    func homeworks(studentId: Int64, from: Date, to: Date) async throws -> [HomeworkItem] {
        try await get(Self.familyMobile + "homeworks/short", query: [
            "student_id": "\(studentId)", "from": MeshDate.day.string(from: from), "to": MeshDate.day.string(from: to),
            "sort_column": "date", "sort_direction": "asc",
        ], decode: HomeworksResponse.self).payload ?? []
    }

    func setHomeworkDone(_ id: Int64, done: Bool) async throws {
        _ = try await raw(Self.familyMobile + "homeworks/\(id)/done", method: done ? "POST" : "DELETE")
    }

    func subjectMarks(studentId: Int64) async throws -> [SubjectMarks] {
        try await get(Self.familyMobile + "subject_marks/short", query: ["student_id": "\(studentId)"],
                      decode: SubjectMarksResponse.self).payload ?? []
    }

    func marks(studentId: Int64, from: Date, to: Date) async throws -> [MarkByDate] {
        try await get(Self.familyMobile + "marks", query: [
            "student_id": "\(studentId)", "from": MeshDate.day.string(from: from), "to": MeshDate.day.string(from: to),
        ], decode: MarksByDateResponse.self).payload ?? []
    }

    func markDetails(markId: Int64, personGuid: String) async throws -> MarkDetails {
        try await get(Self.familyMobile + "marks/\(markId)", query: ["person_id": personGuid], decode: MarkDetails.self)
    }

    func lessonDetails(lessonId: Int64, studentId: Int64, personGuid: String) async throws -> LessonDetail {
        try await get(Self.familyMobile + "lesson_schedule_items/\(lessonId)", query: [
            "student_id": "\(studentId)", "person_id": personGuid, "type": "PLAN",
        ], decode: LessonDetail.self)
    }

    /// Детали материалов урока/ДЗ по uuid (порт materialsApi.getAdditionalMaterials).
    func additionalMaterials(_ items: [[String: Any]]) async throws -> [String: LessonDetail.Material] {
        let body = try JSONSerialization.data(withJSONObject: ["materials": items])
        let data = try await raw("https://school.mos.ru/api/family/materials/v1/additional_materials", method: "POST",
                                 extraHeaders: ["x-mes-globalroleid": "2"], body: body, contentType: "application/json")
        let resp = try decoder.decode(AdditionalMaterialsResponse.self, from: data)
        var out: [String: LessonDetail.Material] = [:]
        for w in resp.additionalMaterials ?? [] { for g in w.materialGroups ?? [] { for m in g.materials ?? [] { if let u = m.uuid { out[u] = m } } } }
        return out
    }

    /// Ссылка запуска материала (порт resolveMaterialLaunchUrl для Москвы).
    static func launchURL(rawLink: String?, uuid: String?) -> URL? {
        let launcher = "https://school.mos.ru/api/launcher/v1/launch?activity_url="
        var allowed = CharacterSet.alphanumerics; allowed.insert(charactersIn: "-._*")
        func wrap(_ s: String) -> URL? { URL(string: launcher + (s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s)) }
        if var link = rawLink?.trimmingCharacters(in: .whitespaces), !link.isEmpty {
            if link.hasPrefix("//") { link = "https:" + link }
            else if link.hasPrefix("/cms/") || link.hasPrefix("/exam/") || link.hasPrefix("/catalogue") { link = "https://uchebnik.mos.ru" + link }
            return link.contains("/launcher/v1/launch") ? URL(string: link) : wrap(link)
        }
        if let uuid, !uuid.isEmpty { return wrap("https://uchebnik.mos.ru/cms/materials/\(uuid)/launch") }
        return nil
    }

    /// Аватар ученика (MeshAvatarApi.getAvatars): берём default или первый.
    func avatarURL(personGuid: String) async throws -> URL? {
        struct Avatar: Decodable { let url: String?; let `default`: Bool? }
        let list = try await get("https://school.mos.ru/api/avatarmanagement/v1/\(personGuid)", decode: [Avatar].self)
        guard let s = (list.first { $0.default == true } ?? list.first)?.url, !s.isEmpty else { return nil }
        return URL(string: s.hasPrefix("http") ? s : "https://school.mos.ru\(s.hasPrefix("/") ? "" : "/")\(s)")
    }

    func academicYearId(studentId: Int64) async throws -> Int64? {
        try await get("https://school.mos.ru/api/ej/core/family/v1/periods_schedules",
                      query: ["student_profile_id": "\(studentId)"], decode: [CorePeriodsWrapper].self).first?.academicYearId
    }

    func finalMarks(studentId: Int64, personGuid: String, yearId: Int64) async throws -> [FinalMarksResponse.Subject] {
        try await get(Self.familyMobile + "final_marks/v2", query: [
            "student_id": "\(studentId)", "person_id": personGuid, "academic_year_id": "\(yearId)",
        ], decode: FinalMarksResponse.self).subjects ?? []
    }

    func studyPeriods(studentId: Int64) async throws -> [StudyPeriod] {
        let list = try await get("https://school.mos.ru/api/ej/core/family/v1/periods_schedules",
                                 query: ["student_profile_id": "\(studentId)"], decode: [CorePeriodsWrapper].self)
        return (list.first?.periods ?? []).filter { $0.isVacation != true && !($0.name ?? "").isEmpty }
    }

    func mealsBalance(personGuid: String) async throws -> ClientBalance? {
        try await get(Self.meals + "clients/balance", query: ["clientIds": "[{\"personId\":\"\(personGuid)\"}]"],
                      profileHeader: false, decode: [ClientBalance].self).first
    }

    func uploadHomeworkAttachment(_ id: Int64, fileName: String, mime: String, data: Data) async throws {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"multipartFile\"; filename=\"\(fileName)\"\r\nContent-Type: \(mime)\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        // Как в Android: поле multipartFile и ?type=lesson.
        _ = try await raw(Self.familyMobile + "homeworks/\(id)/attachment", method: "POST", query: ["type": "lesson"], body: body,
                          contentType: "multipart/form-data; boundary=\(boundary)")
    }

    // MARK: Core

    var jsonDecoder: JSONDecoder { decoder }

    func getJSON<T: Decodable>(_ url: String, query: [String: String] = [:], extraHeaders: [String: String] = [:],
                               profileHeader: Bool = true, as type: T.Type) async throws -> T {
        try await get(url, query: query, extraHeaders: extraHeaders, profileHeader: profileHeader, decode: type)
    }

    private func get<T: Decodable>(_ url: String, query: [String: String] = [:], extraHeaders: [String: String] = [:],
                                   profileHeader: Bool = true, decode: T.Type) async throws -> T {
        let data = try await raw(url, query: query, extraHeaders: extraHeaders, profileHeader: profileHeader)
        do { return try decoder.decode(T.self, from: data) }
        catch { throw APIError.http(200, "Не удалось разобрать ответ: \(error)") }
    }

    func raw(_ url: String, method: String = "GET", query: [String: String] = [:], extraHeaders: [String: String] = [:],
             body: Data? = nil, contentType: String? = nil, profileHeader: Bool = true, retried: Bool = false) async throws -> Data {
        var comps = URLComponents(string: url)!
        if !query.isEmpty { comps.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.httpBody = body
        req.timeoutInterval = 30
        let host = comps.host ?? ""
        let usedToken = session.authToken
        if comps.scheme == "https", host == "mos.ru" || host.hasSuffix(".mos.ru"), let token = session.authToken {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            if url.contains("/acl/") || url.contains("/api/family/web/") || url.contains("/api/ej/") || url.contains("/api/avatarmanagement/") {
                req.setValue(token, forHTTPHeaderField: "Auth-Token")
            }
        }
        if profileHeader, !session.profileId.isEmpty { req.setValue(session.profileId, forHTTPHeaderField: "Profile-Id") }
        req.setValue("familymp", forHTTPHeaderField: "X-Mes-Subsystem")
        req.setValue("diary-mobile", forHTTPHeaderField: "client-type")
        req.setValue("ru", forHTTPHeaderField: "Accept-Language")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if url.contains("/api/family/mobile/") { req.setValue("1", forHTTPHeaderField: "X-Mes-RoleId") }
        if let contentType { req.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        for (k, v) in extraHeaders { req.setValue(v, forHTTPHeaderField: k) }

        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 {
            guard !retried else { throw APIError.unauthorized }
            // Токен уже обновил другой запрос — просто повторяем.
            if session.authToken == usedToken {
                do { try await OAuthManager.shared.refresh() } catch { throw APIError.unauthorized }
            }
            return try await raw(url, method: method, query: query, extraHeaders: extraHeaders, body: body,
                                 contentType: contentType, profileHeader: profileHeader, retried: true)
        }
        guard (200..<300).contains(status) else { throw APIError.http(status, String(decoding: data, as: UTF8.self)) }
        return data
    }
}
