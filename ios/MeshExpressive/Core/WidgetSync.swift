import Foundation
import ActivityKit
import WidgetKit

/// Передаёт расписание и средний балл виджетам и ведёт Live Activity текущего урока.
@MainActor
enum WidgetSync {
    /// Обновляет снимок для виджетов и Live Activity из уже загруженных данных.
    static func update(events: [EventItem], average: Double?, periodName: String?) {
        let now = Date()
        let lessons: [WidgetLesson] = events.compactMap { e in
            guard e.cancelled != true, let s = MeshDate.parse(e.startAt), let f = MeshDate.parse(e.finishAt),
                  f > now.addingTimeInterval(-3600) else { return nil }
            return WidgetLesson(subject: e.subjectName ?? e.title ?? "Урок", room: e.roomNumber ?? e.roomName, start: s, end: f)
        }
        .sorted { $0.start < $1.start }
        WidgetSnapshot(lessons: Array(lessons.prefix(40)), average: average, periodName: periodName, updatedAt: now).save()
        WidgetCenter.shared.reloadAllTimelines()
        Task { await updateLiveActivity() }
    }

    /// Фоновое обновление: расписание на неделю из сети (для виджетов и Live Activity).
    static func refreshFromNetwork() async {
        let session = Session.shared
        guard session.isLoggedIn, let student = session.cached(AppStore.Student.self, key: "student"),
              !student.personGuid.isEmpty else { return }
        let now = Date()
        guard let events = try? await MeshAPI.shared.events(personGuid: student.personGuid, from: now,
                                                           to: now.addingTimeInterval(6 * 86400)) else { return }
        let old = WidgetSnapshot.load()
        update(events: events, average: old?.average, periodName: old?.periodName)
    }

    // MARK: Live Activity

    /// Держит одну Live Activity: идёт урок (или до начала следующего меньше 15 минут).
    /// Между запусками приложения таймер на экране блокировки идёт сам; смену урока подхватывает
    /// следующее открытие приложения или фоновое обновление.
    static func updateLiveActivity() async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled,
              UserDefaults.standard.object(forKey: "liveActivity") as? Bool ?? true else {
            await endAll(); return
        }
        let now = Date()
        #if DEBUG
        // Проверка вида Live Activity вне уроков: запуск с -demoLiveActivity.
        if ProcessInfo.processInfo.arguments.contains("-demoLiveActivity") {
            let st = LessonActivityAttributes.ContentState(subject: "Алгебра", room: "304", start: now.addingTimeInterval(-900),
                end: now.addingTimeInterval(1800), nextSubject: "Физика", nextRoom: "208", nextStart: now.addingTimeInterval(2400))
            await endAll()
            _ = try? Activity.request(attributes: LessonActivityAttributes(dayTitle: "Демо"), content: ActivityContent(state: st, staleDate: st.end))
            return
        }
        #endif
        guard let snap = WidgetSnapshot.load(), let cur = snap.lesson(at: now),
              Calendar.current.isDate(cur.lesson.start, inSameDayAs: now),
              cur.live || cur.lesson.start.timeIntervalSince(now) < 15 * 60 else {
            await endAll(); return
        }
        let next = cur.next.flatMap { Calendar.current.isDate($0.start, inSameDayAs: now) ? $0 : nil }
        let state = LessonActivityAttributes.ContentState(
            subject: cur.lesson.subject, room: cur.lesson.room, start: cur.lesson.start, end: cur.lesson.end,
            nextSubject: next?.subject, nextRoom: next?.room, nextStart: next?.start)
        let content = ActivityContent(state: state, staleDate: cur.lesson.end)
        if let a = Activity<LessonActivityAttributes>.activities.first {
            await a.update(content)
        } else {
            _ = try? Activity.request(attributes: LessonActivityAttributes(dayTitle: MeshDate.ru("EEEE, d MMMM").string(from: now)),
                                      content: content)
        }
    }

    static func endAll() async {
        for a in Activity<LessonActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
    }
}
