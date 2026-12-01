import Foundation
import Observation

/// Состояние приложения. Порт MeshMainViewModel/MeshRepository (основные данные).
@Observable
final class AppStore {
    struct Student: Codable {
        var studentId: Int64 = 0
        var personGuid = ""
        var firstName = ""
        var lastName = ""
        var className = ""
        var schoolName = ""
        var avatarURL: URL?
        var classUnitId: Int64 = 0
        var classUid = ""
        var initials: String { "\(firstName.prefix(1))\(lastName.prefix(1))".uppercased() }
    }

    var isDemo: Bool
    var student = Student()
    var events: [EventItem] = []
    var homeworks: [HomeworkItem] = []
    var subjects: [SubjectMarks] = []
    var marksByDate: [MarkByDate] = []
    /// Триместры учебного года (оценки и средний считаются по ним).
    var periods: [StudyPeriod] = []
    var finalMarks: [FinalMarksResponse.Subject] = []
    var mealsBalanceRub: Double?
    var isLoading = false
    var error: String?
    var selectedDay = Calendar.current.startOfDay(for: Date())

    private let api = MeshAPI.shared
    private let session = Session.shared

    init() {
        isDemo = !Session.shared.isLoggedIn
        if isDemo { loadDemo() } else { restoreCache() }
    }

    // MARK: Auth

    func login() async {
        error = nil
        do {
            try await OAuthManager.shared.login()
            isDemo = false
            await MarksNotifier.requestPermission()
            // Сбросить демо-данные, иначе запросы уйдут с demo studentId.
            student = Student(); events = []; homeworks = []; subjects = []; marksByDate = []; periods = []; finalMarks = []; mealsBalanceRub = nil
            await refreshAll()
        } catch {
            if (error as NSError).code != 1 { self.error = error.localizedDescription } // 1 = пользователь закрыл окно
        }
    }

    func logout() {
        session.logout()
        isDemo = true
        loadDemo()
    }

    // MARK: Loading

    func refreshAll() async {
        guard !isDemo else { return }
        isLoading = true; defer { isLoading = false }
        do {
            try await loadProfile()
            async let ev: () = loadWeek(around: selectedDay)
            async let hw: () = loadHomeworks()
            async let mk: () = loadMarks()
            async let ml: () = loadMeals()
            async let pr: () = loadPeriods()
            _ = try await (ev, hw, mk, ml, pr)
        } catch MeshAPI.APIError.unauthorized {
            // Сессия mos.ru истекла или отозвана: выходим и просим войти заново.
            session.logout()
            isDemo = true
            loadDemo()
            self.error = "Сессия mos.ru истекла. Войдите снова через меню или баннер на главной."
            return
        } catch {
            self.error = error.localizedDescription
        }
        WidgetSync.update(events: events, average: overallAverage, periodName: currentPeriod?.name)
        if UserDefaults.standard.object(forKey: "notifyMarks") as? Bool ?? true {
            await MarksNotifier.requestPermission() // спросит только один раз
            await MarksNotifier.check()
        }
    }

    func loadProfile() async throws {
        let p = try await api.profile()
        guard let c = p.children?.first, let id = c.id else { throw MeshAPI.APIError.noProfile }
        student = Student(studentId: id, personGuid: c.contingentGuid ?? "", firstName: c.firstName ?? "",
                          lastName: c.lastName ?? "", className: c.className ?? "",
                          schoolName: c.school?.shortName ?? c.school?.name ?? "")
        student.classUnitId = c.classUnitId ?? 0
        student.classUid = c.classUid ?? ""
        student.avatarURL = try? await api.avatarURL(personGuid: student.personGuid)
        session.cache(student, key: "student")
    }

    func loadWeek(around day: Date) async throws {
        guard !isDemo else { return }
        let cal = Calendar(identifier: .iso8601)
        let start = cal.dateInterval(of: .weekOfYear, for: day)?.start ?? day
        let end = cal.date(byAdding: .day, value: 6, to: start)!
        let new = try await api.events(personGuid: student.personGuid, from: start, to: end)
        let keep = events.filter { e in
            guard let d = MeshDate.parse(e.startAt) else { return false }
            return d < start || d > end.addingTimeInterval(86400)
        }
        events = (keep + new).sorted { ($0.startAt ?? "") < ($1.startAt ?? "") }
        session.cache(events, key: "events")
    }

    func loadHomeworks() async throws {
        let now = Date()
        homeworks = try await api.homeworks(studentId: student.studentId,
                                            from: now.addingTimeInterval(-14 * 86400), to: now.addingTimeInterval(21 * 86400))
        session.cache(homeworks, key: "homeworks")
    }

    func loadMarks() async throws {
        subjects = try await api.subjectMarks(studentId: student.studentId)
        let now = Date()
        // Учебный год: 1 сентября — 31 августа (как DateUtils.getAcademicYearStart в Android).
        let cal = Calendar(identifier: .gregorian)
        let y = cal.component(.year, from: now) - (cal.component(.month, from: now) < 9 ? 1 : 0)
        let from = cal.date(from: DateComponents(year: y, month: 9, day: 1))!
        let to = cal.date(from: DateComponents(year: y + 1, month: 8, day: 31))!
        marksByDate = try await api.marks(studentId: student.studentId, from: from, to: to)
        session.cache(subjects, key: "subjects")
        session.cache(marksByDate, key: "marksByDate")
    }

    /// Триместры: границы и итоговые отметки из final_marks/v2; ещё не начавшиеся — по стандартному
    /// московскому календарю (1.09–30.11, 1.12–конец февраля, 1.03–31.05).
    func loadPeriods() async throws {
        var known: [FinalMarksResponse.Period] = []
        if let year = try? await api.academicYearId(studentId: student.studentId),
           let f = try? await api.finalMarks(studentId: student.studentId, personGuid: student.personGuid, yearId: year) {
            finalMarks = f
            session.cache(f, key: "finalMarks")
            known = f.flatMap { $0.periods ?? [] }
        }
        periods = Self.trimesters(known: known, now: Date())
        session.cache(periods, key: "periods")
    }

    static func trimesters(known: [FinalMarksResponse.Period], now: Date) -> [StudyPeriod] {
        let cal = Calendar(identifier: .gregorian)
        let y = cal.component(.year, from: now) - (cal.component(.month, from: now) < 9 ? 1 : 0)
        let febEnd = cal.range(of: .day, in: .month, for: cal.date(from: DateComponents(year: y + 1, month: 2))!)!.count
        let defaults: [(String, String, String)] = [
            ("Триместр 1", "\(y)-09-01", "\(y)-11-30"),
            ("Триместр 2", "\(y)-12-01", "\(y + 1)-02-\(febEnd)"),
            ("Триместр 3", "\(y + 1)-03-01", "\(y + 1)-05-31"),
        ]
        return defaults.map { name, b, e in
            let k = known.first { $0.name == name }
            return StudyPeriod(name: name, beginDate: k?.startDate ?? b, endDate: k?.endDate ?? e, isVacation: false)
        }
    }

    /// Итоговая отметка предмета за триместр (или за год, если trimester == nil).
    func finalMark(subjectId: Int64?, name: String?, trimester: String?) -> String? {
        guard let s = finalMarks.first(where: { ($0.id != nil && $0.id == subjectId) || $0.name == name }) else { return nil }
        guard let trimester else { return s.yearMark?.value }
        return s.periods?.first { $0.name == trimester }?.finalMark?.value
    }

    func loadMeals() async throws {
        if let b = try? await api.mealsBalance(personGuid: student.personGuid), let raw = b.balance {
            mealsBalanceRub = Double(raw) / 100
        }
    }

    func toggleHomework(_ hw: HomeworkItem) async {
        guard let idx = homeworks.firstIndex(of: hw) else { return }
        let newValue = !(hw.isDone ?? false)
        homeworks[idx].isDone = newValue
        guard !isDemo, let id = hw.homeworkEntryStudentId else { return }
        do { try await api.setHomeworkDone(id, done: newValue) }
        catch { homeworks[idx].isDone = !newValue; self.error = error.localizedDescription }
    }

    // MARK: Derived

    func lessons(on day: Date) -> [EventItem] {
        events.filter { e in
            guard let d = MeshDate.parse(e.startAt) else { return false }
            return Calendar.current.isDate(d, inSameDayAs: day)
        }
    }

    /// Текущий учебный период по дате (или последний начавшийся).
    var currentPeriod: StudyPeriod? {
        let now = Date()
        return periods.first { $0.contains(now) } ?? periods.last { ($0.begin ?? .distantFuture) <= now }
    }

    func marks(in period: StudyPeriod?) -> [MarkByDate] {
        guard let period else { return marksByDate }
        return marksByDate.filter { m in MeshDate.parse(m.date).map(period.contains) ?? false }
    }

    /// Средневзвешенный балл по всем оценкам периода — один расчёт для главной и «Оценок».
    func average(in period: StudyPeriod?) -> Double? {
        weightedAverage(marks(in: period).map { (value: $0.value, weight: $0.weight) })
    }

    var overallAverage: Double? { average(in: currentPeriod) }

    // MARK: Cache / demo

    private func restoreCache() {
        student = session.cached(Student.self, key: "student") ?? Student()
        events = session.cached([EventItem].self, key: "events") ?? []
        homeworks = session.cached([HomeworkItem].self, key: "homeworks") ?? []
        subjects = session.cached([SubjectMarks].self, key: "subjects") ?? []
        marksByDate = session.cached([MarkByDate].self, key: "marksByDate") ?? []
        periods = session.cached([StudyPeriod].self, key: "periods") ?? []
        finalMarks = session.cached([FinalMarksResponse.Subject].self, key: "finalMarks") ?? []
    }

    private func loadDemo() {
        let d = DemoData.make()
        student = d.student; events = d.events; homeworks = d.homeworks
        subjects = d.subjects; marksByDate = d.marks; mealsBalanceRub = 150
    }
}
