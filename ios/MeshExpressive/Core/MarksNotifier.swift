import Foundation
import BackgroundTasks
import UserNotifications

/// Уведомления о новых оценках. Порт service/MarksSyncJobService.kt + util/MarksNotificationManager.kt.
/// iOS сам решает, когда запустить фоновую проверку (обычно раз в 15 минут – несколько часов,
/// чаще — если приложением пользуются). При каждом открытии приложения проверка тоже идёт.
enum MarksNotifier {
    static let taskId = "ru.mesh.expressive.ios.refresh"
    private static let seenKey = "notifier.seenMarkIds"

    /// Показывает уведомления и при открытом приложении.
    final class ForegroundPresenter: NSObject, UNUserNotificationCenterDelegate {
        nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
            -> UNNotificationPresentationOptions { [.banner, .list, .sound] }
    }
    private static let presenter = ForegroundPresenter()

    /// Вызывается один раз при старте приложения, до окончания запуска.
    static func register() {
        UNUserNotificationCenter.current().delegate = presenter
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskId, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            schedule()
            let work = Task {
                await check()
                await WidgetSync.refreshFromNetwork()
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    static func schedule() {
        let req = BGAppRefreshTaskRequest(identifier: taskId)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }

    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    /// Загружает оценки за 14 дней и сообщает о новых. При первом запуске только запоминает текущие.
    @MainActor
    static func check() async {
        let session = Session.shared
        guard UserDefaults.standard.object(forKey: "notifyMarks") as? Bool ?? true, session.isLoggedIn,
              let student = session.cached(AppStore.Student.self, key: "student"), student.studentId > 0 else { return }
        let now = Date()
        guard let marks = try? await MeshAPI.shared.marks(studentId: student.studentId,
                                                          from: now.addingTimeInterval(-14 * 86400), to: now) else { return }
        let ids = Set(marks.compactMap { $0.id })
        let defaults = UserDefaults.standard
        guard let seenList = defaults.array(forKey: seenKey) as? [Int64] else {
            defaults.set(Array(ids), forKey: seenKey) // первый запуск: без уведомлений
            return
        }
        var seen = Set(seenList)
        #if DEBUG
        // Проверка уведомлений: запуск с -forgetLastMarks «забывает» две последние оценки.
        if ProcessInfo.processInfo.arguments.contains("-forgetLastMarks") {
            for m in marks.sorted(by: { ($0.date ?? "") > ($1.date ?? "") }).prefix(2) { if let id = m.id { seen.remove(id) } }
        }
        #endif
        let fresh = marks.filter { m in m.id.map { !seen.contains($0) } ?? false }
        defaults.set(Array(seen.union(ids).suffix(2000)), forKey: seenKey)
        guard !fresh.isEmpty else { return }

        let center = UNUserNotificationCenter.current()
        if fresh.count > 3 {
            let c = UNMutableNotificationContent()
            c.title = "Новые оценки: \(fresh.count)"
            c.body = fresh.prefix(6).map { "\($0.subjectName ?? ""): \($0.value ?? "")" }.joined(separator: ", ")
            c.sound = .default
            try? await center.add(UNNotificationRequest(identifier: "marks-\(UUID())", content: c, trigger: nil))
            return
        }
        for m in fresh {
            let c = UNMutableNotificationContent()
            c.title = "\(m.subjectName ?? "Новая оценка"): \(m.value ?? "")"
            var body = m.controlFormName ?? ""
            if let w = m.weight, w != 1 { body += body.isEmpty ? "Вес \(Int(w))" : " · вес \(Int(w))" }
            c.body = body
            c.sound = .default
            c.threadIdentifier = "marks"
            try? await center.add(UNNotificationRequest(identifier: "mark-\(m.id ?? 0)", content: c, trigger: nil))
        }
    }
}
