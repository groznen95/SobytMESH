import WidgetKit
import SwiftUI
import ActivityKit

// Виджеты «Следующий урок» и «Средний балл» + Live Activity текущего урока.
// Данные кладёт приложение в App Group (Shared/WidgetShared.swift); сеть отсюда не трогаем.

@main
struct MeshWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NextLessonWidget()
        AverageWidget()
        LessonLiveActivity()
    }
}

// MARK: - Timeline

struct LessonEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct LessonProvider: TimelineProvider {
    func placeholder(in context: Context) -> LessonEntry { LessonEntry(date: .now, snapshot: Self.sample) }
    func getSnapshot(in context: Context, completion: @escaping (LessonEntry) -> Void) {
        completion(LessonEntry(date: .now, snapshot: WidgetSnapshot.load() ?? Self.sample))
    }
    /// Новая запись на каждой границе урока: виджет сам переключается на следующий урок без приложения.
    func getTimeline(in context: Context, completion: @escaping (Timeline<LessonEntry>) -> Void) {
        let snap = WidgetSnapshot.load()
        let now = Date()
        var dates: [Date] = [now]
        for l in snap?.lessons ?? [] where l.end > now {
            if l.start > now { dates.append(l.start) }
            dates.append(l.end)
        }
        let entries = Array(Set(dates)).sorted().prefix(60).map { LessonEntry(date: $0, snapshot: snap) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(6 * 3600))))
    }

    static let sample = WidgetSnapshot(
        lessons: [WidgetLesson(subject: "Алгебра", room: "304", start: .now.addingTimeInterval(-600), end: .now.addingTimeInterval(2100)),
                  WidgetLesson(subject: "Физика", room: "208", start: .now.addingTimeInterval(2700), end: .now.addingTimeInterval(5400))],
        average: 4.52, periodName: "Триместр 1", updatedAt: .now)
}

private func hm(_ d: Date) -> String { d.formatted(.dateTime.hour().minute()) }

// MARK: - Следующий урок

struct NextLessonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextLesson", provider: LessonProvider()) { NextLessonView(entry: $0) }
            .configurationDisplayName("Урок")
            .description("Текущий или следующий урок")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct NextLessonView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LessonEntry

    var body: some View {
        let cur = entry.snapshot?.lesson(at: entry.date)
        Group {
            switch family {
            case .accessoryInline:
                if let c = cur { Text("\(c.lesson.subject) · \(c.live ? "до \(hm(c.lesson.end))" : hm(c.lesson.start))") }
                else { Text("Уроков нет") }
            case .accessoryRectangular:
                if let c = cur {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(c.live ? "Сейчас" : "Дальше").font(.caption2).widgetAccentable()
                        Text(c.lesson.subject).font(.headline).lineLimit(1)
                        if c.live { Text(timerInterval: entry.date...c.lesson.end, countsDown: true).font(.caption).monospacedDigit() }
                        else { Text("\(hm(c.lesson.start))\(c.lesson.room.map { " · каб. \($0)" } ?? "")").font(.caption) }
                    }
                } else { Text("Уроков нет") }
            default:
                card(cur)
            }
        }
        .containerBackground(for: .widget) { LinearGradient(colors: [Color.indigo.opacity(0.55), Color.black.opacity(0.85)], startPoint: .top, endPoint: .bottom) }
    }

    @ViewBuilder private func card(_ cur: (lesson: WidgetLesson, live: Bool, next: WidgetLesson?)?) -> some View {
        if let c = cur {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(c.live ? "Сейчас идёт" : "Дальше").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                    Text(c.lesson.subject).font(.headline).foregroundStyle(.white).lineLimit(2)
                    if let r = c.lesson.room { Text("Каб. \(r)").font(.caption).foregroundStyle(.white.opacity(0.8)) }
                    Spacer(minLength: 0)
                    if c.live {
                        Text(timerInterval: entry.date...c.lesson.end, countsDown: true)
                            .font(.title3.weight(.bold).monospacedDigit()).foregroundStyle(.white)
                        ProgressView(timerInterval: c.lesson.start...c.lesson.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                            .tint(.white)
                    } else {
                        Text("\(hm(c.lesson.start)) – \(hm(c.lesson.end))").font(.title3.weight(.bold).monospacedDigit()).foregroundStyle(.white)
                    }
                }
                if family == .systemMedium, let n = c.next {
                    Spacer()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Потом").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                        Text(n.subject).font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(2)
                        Text("\(hm(n.start))\(n.room.map { " · каб. \($0)" } ?? "")").font(.caption).foregroundStyle(.white.opacity(0.8))
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "sun.max.fill").font(.title2).foregroundStyle(.yellow)
                Text("Уроков нет").font(.headline).foregroundStyle(.white)
                Text("Откройте приложение, чтобы обновить").font(.caption).foregroundStyle(.white.opacity(0.7))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - Средний балл

struct AverageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Average", provider: LessonProvider()) { entry in
            AverageView(snapshot: entry.snapshot)
                .containerBackground(for: .widget) { LinearGradient(colors: [Color.green.opacity(0.45), Color.black.opacity(0.85)], startPoint: .top, endPoint: .bottom) }
        }
        .configurationDisplayName("Средний балл")
        .description("Средневзвешенный балл за триместр")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct AverageView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: WidgetSnapshot?
    var body: some View {
        let avg = snapshot?.average.map { String(format: "%.2f", $0) } ?? "—"
        if family == .accessoryCircular {
            Gauge(value: snapshot?.average ?? 0, in: 2...5) { Text("Ср.") } currentValueLabel: { Text(avg).monospacedDigit() }
                .gaugeStyle(.accessoryCircular)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Средний балл").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                Text(avg).font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(.white)
                Spacer(minLength: 0)
                Text(snapshot?.periodName ?? "").font(.caption).foregroundStyle(.white.opacity(0.8))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Live Activity

struct LessonLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LessonActivityAttributes.self) { ctx in
            LockScreenLessonView(state: ctx.state)
                .padding(16)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            let s = ctx.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.subject).font(.headline).lineLimit(1)
                        if let r = s.room { Text("Каб. \(r)").font(.caption).foregroundStyle(.secondary) }
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date.now...max(s.end, .now), countsDown: true)
                        .font(.title3.weight(.semibold).monospacedDigit()).multilineTextAlignment(.trailing).frame(width: 80)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(timerInterval: s.start...max(s.end, s.start.addingTimeInterval(60)), countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        if let n = s.nextSubject, let ns = s.nextStart {
                            Text("Дальше: \(n) в \(hm(ns))\(s.nextRoom.map { ", каб. \($0)" } ?? "")").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } compactLeading: {
                Text(String(s.subject.prefix(10))).font(.caption.weight(.semibold))
            } compactTrailing: {
                Text(timerInterval: Date.now...max(s.end, .now), countsDown: true).font(.caption.monospacedDigit()).frame(width: 44)
            } minimal: {
                Image(systemName: "book.closed.fill")
            }
        }
    }
}

struct LockScreenLessonView: View {
    let state: LessonActivityAttributes.ContentState
    var body: some View {
        let live = state.start <= .now
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(live ? "Сейчас идёт" : "Скоро начнётся").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                    Text(state.subject).font(.headline).foregroundStyle(.white)
                    if let r = state.room { Text("Каб. \(r)").font(.caption).foregroundStyle(.white.opacity(0.8)) }
                }
                Spacer()
                Text(timerInterval: Date.now...max(live ? state.end : state.start, .now), countsDown: true)
                    .font(.title2.weight(.bold).monospacedDigit()).foregroundStyle(.white).multilineTextAlignment(.trailing)
            }
            ProgressView(timerInterval: state.start...max(state.end, state.start.addingTimeInterval(60)), countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(.white)
            if let n = state.nextSubject, let ns = state.nextStart {
                Text("Дальше: \(n) в \(hm(ns))\(state.nextRoom.map { ", каб. \($0)" } ?? "")").font(.caption).foregroundStyle(.white.opacity(0.8))
            }
        }
    }
}
