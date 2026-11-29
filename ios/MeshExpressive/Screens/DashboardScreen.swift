import SwiftUI

// Вкладка «Сегодня». Порт ui/screens/DashboardScreen.kt в нативном iOS-стиле.

struct DashboardScreen: View {
    @Environment(AppStore.self) private var store
    @State private var day = 0
    @State private var openLesson: EventItem?

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    AvatarView(url: store.student.avatarURL, initials: store.student.initials, size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Привет, \(store.student.firstName)!").font(.title3.weight(.semibold))
                        Text([store.student.className, store.student.schoolName].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .padding(.vertical, 4)
            }
            if store.isDemo {
                Section {
                    Button { Task { await store.login() } } label: {
                        Label("Войти через mos.ru", systemImage: "person.badge.key")
                    }
                } footer: { Text("Сейчас показаны вымышленные данные.") }
            }
            NowLessonSection()
            Section {
                LabeledContent("Средний балл") {
                    Text(store.overallAverage.map { String(format: "%.2f", $0) } ?? "—").monospacedDigit()
                }
                LabeledContent("Москвёнок") {
                    Text(store.mealsBalanceRub.map { $0.formatted(.currency(code: "RUB").locale(Locale(identifier: "ru_RU"))) } ?? "—")
                }
            }
            Section {
                Picker("День", selection: $day) {
                    Text("Сегодня").tag(0); Text("Завтра").tag(1)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } header: { Text("Расписание") }
            Section {
                let date = Calendar.current.date(byAdding: .day, value: day, to: Calendar.current.startOfDay(for: Date()))!
                let lessons = store.lessons(on: date)
                if lessons.isEmpty {
                    Text("Уроков нет").foregroundStyle(.secondary)
                }
                ForEach(lessons) { l in
                    Button { openLesson = l } label: { LessonRow(lesson: l) }.tint(.primary)
                }
            }
        }
        .navigationTitle("Сегодня")
        .profileToolbar()
        .refreshable { await store.refreshAll() }
        .sheet(item: $openLesson) { LessonDetailSheet(lesson: $0) }
    }
}

/// Текущий или следующий урок сегодня.
struct NowLessonSection: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let todayLessons = store.lessons(on: Calendar.current.startOfDay(for: Date())).filter { $0.cancelled != true }
        if todayLessons.contains(where: { (MeshDate.parse($0.finishAt) ?? .distantPast) > Date() }) {
            Section("Ближайший урок") { timeline }
        }
    }

    private var timeline: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let now = ctx.date
            let today = store.lessons(on: Calendar.current.startOfDay(for: now)).filter { $0.cancelled != true }
            let current = today.first { l in
                guard let a = MeshDate.parse(l.startAt), let b = MeshDate.parse(l.finishAt) else { return false }
                return a <= now && now <= b
            }
            let next = today.first { (MeshDate.parse($0.startAt) ?? .distantPast) > now }
            if let l = current ?? next, let a = MeshDate.parse(l.startAt), let b = MeshDate.parse(l.finishAt) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(current != nil ? "Сейчас идёт" : "Дальше").font(.caption.weight(.semibold)).foregroundStyle(.tint)
                        HStack {
                            Text(l.subjectName ?? "Урок").font(.headline)
                            Spacer()
                            if let r = l.roomNumber { Text("каб. \(r)").foregroundStyle(.secondary) }
                        }
                        if current != nil {
                            ProgressView(value: now.timeIntervalSince(a), total: b.timeIntervalSince(a))
                            Text("До конца \(minutes(b.timeIntervalSince(now)))").font(.subheadline).foregroundStyle(.secondary)
                        } else {
                            Text("Через \(minutes(a.timeIntervalSince(now))) · \(MeshDate.time(l.startAt))")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
            }
        }
    }

    private func minutes(_ t: TimeInterval) -> String {
        let m = max(0, Int(t / 60))
        return m >= 60 ? "\(m / 60) ч \(m % 60) мин" : "\(m) мин"
    }
}
