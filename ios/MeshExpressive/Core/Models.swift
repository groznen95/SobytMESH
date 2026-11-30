import Foundation

// DTO ответов API МЭШ. Порт data/model/MeshModels.kt (только поля, которые использует iOS-версия).
// Все поля опциональны: API часто их опускает.

struct ProfileResponse: Codable {
    struct Child: Codable {
        struct School: Codable { let id: Int64?; let name: String?; let shortName: String? }
        let id: Int64?
        let firstName: String?
        let lastName: String?
        let middleName: String?
        let className: String?
        let classUnitId: Int64?
        let classUid: String?
        let contingentGuid: String?
        let school: School?
    }
    let children: [Child]?
}

struct EventCalendarResponse: Codable { let response: [EventItem]? }

struct EventItem: Codable, Identifiable, Hashable {
    struct Teacher: Codable, Hashable { let firstName: String?; let lastName: String?; let middleName: String? }
    struct Homework: Codable, Hashable { let descriptions: [String]?; let totalCount: Int? }
    struct Mark: Codable, Hashable {
        let id: Int64?; let value: String?; let weight: Double?; let comment: String?
        let isExam: Bool?; let isPoint: Bool?; let pointDate: String?
    }
    let id: Int64?
    let source: String?
    let startAt: String?
    let finishAt: String?
    let cancelled: Bool?
    let replaced: Bool?
    let isMissedLesson: Bool?
    let roomNumber: String?
    let roomName: String?
    let subjectId: Int64?
    let subjectName: String?
    let title: String?
    let teacher: Teacher?
    let homework: Homework?
    let marks: [Mark]?
    let lessonTheme: String?
}

struct HomeworksResponse: Codable { let payload: [HomeworkItem]? }

struct HomeworkItem: Codable, Identifiable, Hashable {
    struct Attachment: Codable, Hashable { let id: Int64?; let name: String?; let fileName: String?; let link: String?; let url: String? }
    var id: Int64 { homeworkEntryStudentId ?? Int64(abs((description ?? "").hashValue)) }
    let homeworkEntryStudentId: Int64?
    let lessonId: Int64?
    let subjectId: Int64?
    let subjectName: String?
    let description: String?
    let date: String?
    let dateAssignedOn: String?
    var isDone: Bool?
    let type: String?
    let attachments: [Attachment]?
}

struct SubjectMarksResponse: Codable { let payload: [SubjectMarks]? }

struct SubjectMarks: Codable, Identifiable, Hashable {
    struct Mark: Codable, Hashable, Identifiable {
        let id: Int64?; let value: String?; let weight: Double?; let date: String?
        let controlFormName: String?; let comment: String?; let isExam: Bool?; let isPoint: Bool?; let pointDate: String?
    }
    struct Period: Codable, Hashable {
        let title: String?; let value: String?; let fixedValue: String?; let count: Int?
        let start: String?; let end: String?; let startIso: String?; let endIso: String?
        let dynamic: String?; let marks: [Mark]?
    }
    var id: Int64 { subjectId ?? 0 }
    let subjectId: Int64?
    let subjectName: String?
    let average: String?
    let dynamic: String?
    let fixedValue: String?
    let periods: [Period]?
}

struct MarksByDateResponse: Codable { let payload: [MarkByDate]? }

struct MarkByDate: Codable, Identifiable, Hashable {
    let id: Int64?
    let value: String?
    let weight: Double?
    let date: String?
    let subjectName: String?
    let subjectId: Int64?
    let controlFormName: String?
    let comment: String?
    let createdAt: String?
    let isExam: Bool?
    let isPoint: Bool?
    let pointDate: String?
}

struct MarkDetails: Codable {
    struct HistoryItem: Codable, Hashable {
        struct Simple: Codable, Hashable { let value: String?; let weight: Double? }
        let date: String?; let before: Simple?; let after: Simple?
    }
    struct ClassResults: Codable {
        struct Dist: Codable, Hashable {
            struct Value: Codable, Hashable { let five: Int?; let origin: String? }
            let percentageOfStudents: Int?; let numberOfStudents: Int?; let markValue: Value?
        }
        let totalStudents: Int?; let marksDistributions: [Dist]?
    }
    let id: Int64?
    let value: String?
    let weight: Double?
    let controlFormName: String?
    let comment: String?
    let createdAt: String?
    let updatedAt: String?
    let history: [HistoryItem]?
    let classResults: ClassResults?
}

struct ClientBalance: Codable {
    struct Constraints: Codable { let expenseDayLimit: Double? }
    let balance: Int?
    let contractId: Int64?
    let expenseConstraints: Constraints?
}

struct LessonDetail: Codable {
    struct Material: Codable, Hashable {
        struct URLItem: Codable, Hashable { let url: String?; let type: String? }
        let uuid: String?; let title: String?; let type: String?; let typeName: String?
        let actionName: String?; let selectedMode: String?; let urls: [URLItem]?
    }
    struct Inner: Codable { let lessonTopic: String?; let additionalMaterials: [Material]? }
    struct LessonHomework: Codable, Hashable {
        let homework: String?; let homeworkEntryStudentId: Int64?; let isDone: Bool?; let additionalMaterials: [Material]?
    }
    let id: Int64?
    let subjectName: String?
    let roomNumber: String?
    let teacher: EventItem.Teacher?
    let lessonHomeworks: [LessonHomework]?
    let details: Inner?
}

// MARK: - Helpers

extension EventItem.Teacher {
    var fullName: String { [lastName, firstName, middleName].compactMap { $0 }.joined(separator: " ") }
}

enum MeshDate {
    static let day: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f }()
    static let iso: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f }()
    // Форматтеры дорогие: создаём один раз и переиспользуем (раньше создавались на каждую строку списка
    // при каждой перерисовке — заметная часть тормозов). Доступ только с главного потока.
    private static var ruCache: [String: DateFormatter] = [:]
    static func ru(_ fmt: String) -> DateFormatter {
        if let f = ruCache[fmt] { return f }
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.dateFormat = fmt
        ruCache[fmt] = f
        return f
    }

    private static let fallbackFormatters: [DateFormatter] = [
        "yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd", "dd.MM.yyyy",
    ].map { fmt in
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Europe/Moscow")
        f.dateFormat = fmt
        return f
    }
    private static let hm: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; f.timeZone = TimeZone(identifier: "Europe/Moscow"); return f
    }()
    /// Кэш разобранных дат: одни и те же строки разбираются в списках сотни раз.
    private static var parseCache: [String: Date] = [:]

    /// Парсит "2026-11-04T08:30:00+03:00", "2026-11-04T08:30:00" или "2026-11-04".
    static func parse(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        if let d = parseCache[s] { return d }
        var result = iso.date(from: s)
        if result == nil {
            for f in fallbackFormatters { if let d = f.date(from: s) { result = d; break } }
        }
        if let result {
            if parseCache.count > 5000 { parseCache.removeAll() } // ponytail: простой сброс вместо LRU
            parseCache[s] = result
        }
        return result
    }

    static func time(_ s: String?) -> String {
        guard let d = parse(s) else { return "" }
        return hm.string(from: d)
    }
}

/// Числовое значение отметки ("5", "4*", "3-") или nil для зачётов («З», «Н/А»…).
func markNumeric(_ raw: String?) -> Double? {
    guard let raw else { return nil }
    let digits = raw.filter { $0.isNumber || $0 == "." || $0 == "," }.replacingOccurrences(of: ",", with: ".")
    guard let v = Double(digits), v > 0 else { return nil }
    return v
}

/// Средневзвешенный балл без скрытых округлений (как в Android-версии).
func weightedAverage<S: Sequence>(_ marks: S) -> Double? where S.Element == (value: String?, weight: Double?) {
    var sum = 0.0, w = 0.0
    for m in marks { if let v = markNumeric(m.value) { let wt = m.weight ?? 1; sum += v * wt; w += wt } }
    return w > 0 ? sum / w : nil
}

/// Границы четвертей/триместров: api/ej/core/family/v1/periods_schedules.
struct CorePeriodsWrapper: Codable { let academicYearId: Int64?; let periods: [StudyPeriod]? }

struct StudyPeriod: Codable, Hashable, Identifiable {
    var id: String { "\(name ?? "")|\(beginDate ?? "")" }
    let name: String?
    let beginDate: String?
    let endDate: String?
    let isVacation: Bool?
    var begin: Date? { MeshDate.parse(beginDate) }
    var end: Date? { MeshDate.parse(endDate).map { $0.addingTimeInterval(86399) } }
    func contains(_ d: Date) -> Bool { (begin.map { d >= $0 } ?? true) && (end.map { d <= $0 } ?? true) }
}

/// Ответ api/family/materials/v1/additional_materials: названия и ссылки материалов по uuid.
struct AdditionalMaterialsResponse: Codable {
    struct Wrapper: Codable { let purpose: String?; let materialGroups: [Group]? }
    struct Group: Codable { let materials: [LessonDetail.Material]? }
    let additionalMaterials: [Wrapper]?
}

/// «1 оценка», «3 оценки», «5 оценок».
func ruPlural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    let m10 = n % 10, m100 = n % 100
    let w = (m10 == 1 && m100 != 11) ? one : ((2...4).contains(m10) && !(12...14).contains(m100)) ? few : many
    return "\(n) \(w)"
}


/// Отметка, которая в API бывает строкой, числом или объектом {value: ...}.
struct FlexibleMark: Codable, Hashable {
    let value: String?
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { value = nil }
        else if let s = try? c.decode(String.self) { value = s }
        else if let i = try? c.decode(Int.self) { value = String(i) }
        else if let d = try? c.decode(Double.self) { value = d.formatted() }
        else if let o = try? c.decode([String: FlexibleMark].self) { value = (o["value"] ?? o["mark"])?.value }
        else { value = nil }
    }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(value) }
}

/// Итоговые отметки: api/family/mobile/v1/final_marks/v2 (по триместрам и за год).
struct FinalMarksResponse: Codable {
    struct Period: Codable, Hashable {
        let id: Int64?; let name: String?; let ordinal: String?; let finalMark: FlexibleMark?
        let startDate: String?; let endDate: String?
    }
    struct Subject: Codable, Hashable, Identifiable {
        let id: Int64?; let name: String?; let periods: [Period]?
        let yearMark: FlexibleMark?; let intermediateAttestationMark: FlexibleMark?
    }
    let subjects: [Subject]?
}
