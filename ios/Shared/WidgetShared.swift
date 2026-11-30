import Foundation
import ActivityKit

// Общий код приложения и расширения виджетов (папка подключена к обоим таргетам).

enum AppGroup {
    static let id = "group.ru.mesh.expressive.ios"
    static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
}

/// Урок для виджета и Live Activity.
struct WidgetLesson: Codable, Hashable {
    let subject: String
    let room: String?
    let start: Date
    let end: Date
}

/// Снимок данных, который приложение кладёт в App Group для виджетов.
struct WidgetSnapshot: Codable {
    var lessons: [WidgetLesson]   // сегодня и ближайшие дни, по времени
    var average: Double?
    var periodName: String?
    var updatedAt: Date

    static let key = "widget.snapshot"

    static func load() -> WidgetSnapshot? {
        guard let d = AppGroup.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: d)
    }

    func save() {
        if let d = try? JSONEncoder().encode(self) { AppGroup.defaults.set(d, forKey: Self.key) }
    }

    /// Текущий урок или ближайший следующий на момент `date`.
    func lesson(at date: Date) -> (lesson: WidgetLesson, live: Bool, next: WidgetLesson?)? {
        let upcoming = lessons.filter { $0.end > date }
        guard let first = upcoming.first else { return nil }
        let live = first.start <= date
        return (first, live, upcoming.dropFirst().first)
    }
}

/// Live Activity «идёт урок».
struct LessonActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var subject: String
        var room: String?
        var start: Date
        var end: Date
        var nextSubject: String?
        var nextRoom: String?
        var nextStart: Date?
    }
    var dayTitle: String
}
