import Foundation

// DTO и запросы для дополнительных разделов. Порт MeshApiService.kt:
// MeshEntrancesApi, MeshMealsApi, MeshRatingApi, MeshGamificationApi, MeshPortfolioApi.

struct VisitsResponse: Codable {
    struct Day: Codable, Hashable { let date: String?; let visits: [Visit]? }
    struct Visit: Codable, Hashable {
        let `in`: String?; let out: String?; let duration: String?; let isIncomplete: Bool?
    }
    let payload: [Day]?
}

struct OrdersResponse: Codable {
    struct Order: Codable, Hashable, Identifiable {
        struct Item: Codable, Hashable {
            struct Named: Codable, Hashable { let name: String?; let price: Int? }
            let complex: Named?; let dish: Named?
        }
        var id: String { "\(orderId ?? 0)\(createdAt ?? "")" }
        let orderId: Int64?; let createdAt: String?; let price: Int?; let totalPrice: Int?; let items: [Item]?
    }
    let orders: [Order]?
}

struct RatingShort: Codable {
    let rankPlace: Int?; let studentsCount: Int?; let parallelRank: Int?; let totalInParallel: Int?
    let rankFigure: Int?; let rankDelta: Int?
}

struct ClassRankItem: Codable, Hashable, Identifiable {
    struct Rank: Codable, Hashable { let rankPlace: Int?; let averageMarkFive: Double?; let rankStatus: String? }
    var id: String { personId ?? UUID().uuidString }
    let personId: String?; let rank: Rank?
}

struct GamificationProfile: Codable {
    let id: Int64?; let balance: Int?; let spentPoints: Int?; let level: Int?; let points: Int?; let nextLevelXp: Int?
}

struct WorksResponse: Codable {
    struct Work: Codable, Hashable, Identifiable {
        let id: String; let name: String?; let title: String?; let description: String?
        let points: Int?; let imageUrl: String?; let state: String?; let executionStatus: String?
        var displayTitle: String { name ?? title ?? "Задание" }
    }
    let content: [Work]?
}

struct ProfileRewardsResponse: Codable {
    struct Reward: Codable, Hashable, Identifiable {
        struct Person: Codable, Hashable { let firstName: String?; let lastName: String? }
        let id: Int64?; let name: String?; let comment: String?; let imageUrl: String?; let purchasedAt: String?; let from: Person?
    }
    let data: [Reward]?; let content: [Reward]?; let items: [Reward]?
    var all: [Reward] { data ?? content ?? items ?? [] }
}

struct PortfolioList<T: Codable>: Codable { let data: [T]? }
struct PortfolioNamed: Codable, Hashable { let value: String?; let name: String? ; var text: String? { value ?? name } }
struct PortfolioReward: Codable, Hashable, Identifiable {
    let id: Int64; let name: String?; let date: String?; let levelReward: PortfolioNamed?; let rewardType: PortfolioNamed?
}
struct PortfolioEvent: Codable, Hashable, Identifiable {
    let id: Int64; let name: String?; let startDate: String?; let levelEvent: PortfolioNamed?; let levelOlympiad: PortfolioNamed?
    let category: PortfolioNamed?
}
struct GovExam: Codable, Hashable, Identifiable {
    let id: Int64; let name: String?; let date: String?; let formaGia: String?
    let normalizedMarkValue: String?; let primaryMarkValue: Int?; let primaryMarkBasis: Int?; let percentMarkValue: Double?
}

struct StarRatingResponse: Codable { let content: [StarRatingItem]? }
struct StarRatingItem: Codable, Hashable, Identifiable {
    var id: String { "\(rating ?? 0)-\(firstName ?? "")-\(lastName ?? "")" }
    let rating: Int?; let spentPoints: Int?; let firstName: String?; let lastName: String?
    var asClassmate: Classmate { Classmate(id: nil, firstName: firstName, lastName: lastName, isBirthdayToday: nil) }
}

/// Участник класса из api/gamification/v1/persons/search (как список для подарков в официальном приложении).
struct Classmate: Codable, Hashable, Identifiable {
    let id: Int64?; let firstName: String?; let lastName: String?; let isBirthdayToday: Bool?
    /// Сервер отдаёт фамилию одной буквой: показываем «Имя Ф.».
    var name: String {
        let l = lastName ?? ""
        return "\(firstName ?? "") \(l.count == 1 ? l + "." : l)".trimmingCharacters(in: .whitespaces)
    }
    func isSame(firstName f: String, lastName l: String) -> Bool {
        firstName == f && !(lastName ?? "").isEmpty && l.hasPrefix(lastName ?? "")
    }
    var initials: String { "\(firstName?.prefix(1) ?? "")\(lastName?.prefix(1) ?? "")".uppercased() }
}

extension MeshAPI {
    private static let school = "https://school.mos.ru/"

    /// Рейтинг по звёздам (api/gamification/v1/persons/rating) — в официальном приложении он показывается с именами.
    func starRating(classUid: String) async throws -> [StarRatingItem] {
        let body = try JSONSerialization.data(withJSONObject: [
            "filters": ["classUid": classUid], "pagination": ["pageNumber": 1, "pageSize": 999],
            "sorting": ["orderBy": "rating", "direction": "ASC"],
        ])
        let data = try await raw(Self.school + "api/gamification/v1/persons/rating", method: "POST",
                                 body: body, contentType: "application/json")
        return try jsonDecoder.decode(StarRatingResponse.self, from: data).content ?? []
    }

    func classmates(classUid: String) async throws -> [Classmate] {
        let body = try JSONSerialization.data(withJSONObject: [
            "filters": ["classUid": classUid], "sorting": ["orderBy": "lastName", "direction": "ASC"],
        ])
        let data = try await raw(Self.school + "api/gamification/v1/persons/search", method: "POST",
                                 body: body, contentType: "application/json")
        return try jsonDecoder.decode([Classmate].self, from: data)
    }

    /// Проходы через турникеты. Сервер принимает период не больше 7 дней — запрашиваем кусками (как Android).
    func visits(personGuid: String, from: Date, to: Date) async throws -> [VisitsResponse.Day] {
        var chunks: [(Date, Date)] = []
        var start = from
        while start <= to {
            let end = min(start.addingTimeInterval(6 * 86400), to)
            chunks.append((start, end)); start = end.addingTimeInterval(86400)
        }
        var days: [VisitsResponse.Day] = []
        try await withThrowingTaskGroup(of: [VisitsResponse.Day].self) { group in
            for (a, b) in chunks {
                group.addTask {
                    try await self.getJSON(Self.school + "api/pass/entrances/v1/visit_durations", query: [
                        "personId": personGuid, "from": MeshDate.day.string(from: a), "to": MeshDate.day.string(from: b),
                    ], as: VisitsResponse.self).payload ?? []
                }
            }
            for try await part in group { days += part }
        }
        return days.filter { !($0.visits ?? []).isEmpty }.sorted { ($0.date ?? "") > ($1.date ?? "") }
    }

    func mealOrders(personGuid: String, from: Date, to: Date) async throws -> [OrdersResponse.Order] {
        try await getJSON(Self.meals + "orders", query: [
            "clientId": "{\"personId\":\"\(personGuid)\"}", "from": MeshDate.day.string(from: from), "to": MeshDate.day.string(from: to),
        ], profileHeader: false, as: OrdersResponse.self).orders ?? []
    }

    func ratingShort(personGuid: String, from: Date, to: Date) async throws -> RatingShort {
        try await getJSON(Self.school + "api/ej/rating/v1/rank/rankShort", query: [
            "personId": personGuid, "beginDate": MeshDate.day.string(from: from), "endDate": MeshDate.day.string(from: to),
        ], as: RatingShort.self)
    }

    func classRank(personGuid: String, classUnitId: Int64) async throws -> [ClassRankItem] {
        try await getJSON(Self.school + "api/ej/rating/v1/rank/class", query: [
            "personId": personGuid, "classUnitId": "\(classUnitId)", "date": MeshDate.day.string(from: Date()),
        ], as: [ClassRankItem].self).sorted { ($0.rank?.rankPlace ?? 999) < ($1.rank?.rankPlace ?? 999) }
    }

    func gamificationProfile(personGuid: String) async throws -> GamificationProfile {
        try await getJSON(Self.school + "api/gamification/v1/profiles", query: ["personId": personGuid], as: GamificationProfile.self)
    }

    func gamificationWorks(profileId: Int64) async throws -> [WorksResponse.Work] {
        let body = try JSONSerialization.data(withJSONObject: [
            "pagination": ["pageNumber": 1, "pageSize": 50], "filters": ["states": ["ACCESSIBLE"], "workTypeIds": [0]],
        ])
        let data = try await raw(Self.school + "api/gamification/v1/profiles/\(profileId)/works/search", method: "POST",
                                 body: body, contentType: "application/json")
        return try jsonDecoder.decode(WorksResponse.self, from: data).content ?? []
    }

    func receivedRewards(profileId: Int64) async throws -> [ProfileRewardsResponse.Reward] {
        let body = try JSONSerialization.data(withJSONObject: ["pagination": ["pageNumber": 1, "pageSize": 50]])
        let data = try await raw(Self.school + "api/gamification/v1/profiles/\(profileId)/rewards", method: "POST",
                                 body: body, contentType: "application/json")
        return try jsonDecoder.decode(ProfileRewardsResponse.self, from: data).all
    }

    func portfolioRewards(personGuid: String) async throws -> [PortfolioReward] {
        try await getJSON(Self.school + "api/portfolio/app/persons/\(personGuid)/rewards/list", query: ["size": "50"],
                          extraHeaders: ["Cookie": "aupd_current_role=4:2"], as: PortfolioList<PortfolioReward>.self).data ?? []
    }

    func portfolioEvents(personGuid: String) async throws -> [PortfolioEvent] {
        try await getJSON(Self.school + "api/portfolio/app/persons/\(personGuid)/events/list", query: ["size": "50"],
                          extraHeaders: ["Cookie": "aupd_current_role=4:2"], as: PortfolioList<PortfolioEvent>.self).data ?? []
    }

    func govExams(personGuid: String) async throws -> [GovExam] {
        try await getJSON(Self.school + "api/portfolio/app/persons/\(personGuid)/govexams/list",
                          extraHeaders: ["Cookie": "aupd_current_role=4:2"], as: PortfolioList<GovExam>.self).data ?? []
    }
}
