import SwiftUI

// Порт ui/screens/DashboardScreen.kt

struct LessonCard: View {
    @Environment(\.mesh) private var c
    let index: Int
    let lesson: EventItem
    var body: some View {
        ExpressiveCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Text("\(index)").font(.system(size: 15, weight: .bold, design: .rounded))
                        .frame(width: 36, height: 36).meshGlass(c.primary.opacity(0.2), in: Circle())
                        .foregroundStyle(c.onSurface)
                    Text(timeLine).font(.meshLabel).foregroundStyle(c.onSurfaceVariant).lineLimit(1)
                    Spacer(minLength: 4)
                    if let m = lesson.marks?.first, let v = m.value {
                        Pill(text: "Оценка: \(v)\((m.weight ?? 1) != 1 ? " (вес \(Int(m.weight ?? 1)))" : "")")
                    }
                }
                HStack {
                    Text(lesson.subjectName ?? lesson.title ?? "Урок").font(.meshTitle).foregroundStyle(c.onSurface)
                        .strikethrough(lesson.cancelled == true)
                    if lesson.cancelled == true { Pill(text: "Отменён", background: .red.opacity(0.2), foreground: .red) }
                    if lesson.replaced == true { Pill(text: "Замена", background: c.tertiaryContainer, foreground: c.onTertiaryContainer) }
                }
                if let hw = lesson.homework?.descriptions?.filter({ !$0.isEmpty }), !hw.isEmpty {
                    Text("\(Text("ДЗ: ").bold().foregroundStyle(c.primary))\(Text(hw.joined(separator: "\n")).foregroundStyle(c.onSurface))")
                        .font(.meshBody)
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .meshGlass(c.surfaceContainerHighest.opacity(0.35), in: M3.inner)
                }
            }
        }
    }
    private var timeLine: String {
        var s = "\(MeshDate.time(lesson.startAt)) – \(MeshDate.time(lesson.finishAt))"
        if let r = lesson.roomNumber ?? lesson.roomName, !r.isEmpty { s += " • Каб. \(r)" }
        return s
    }
}

struct DashboardScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(\.mesh) private var c
    @State private var day = 0
    @State private var openLesson: EventItem?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if store.isDemo { demoBanner }
                greeting
                GlassEffectContainer(spacing: 12) { HStack(spacing: 12) {
                    statCard(title: "Ср. балл", value: store.overallAverage.map { $0.formatted(.number.precision(.fractionLength(2))) } ?? "—",
                             subtitle: store.currentPeriod?.name ?? "Текущий период", icon: "chart.line.uptrend.xyaxis", valueColor: c.success)
                    statCard(title: "Москвёнок", value: store.mealsBalanceRub.map { $0.formatted(.currency(code: "RUB").locale(Locale(identifier: "ru_RU"))) } ?? "—",
                             subtitle: "Горячее питание", icon: "fork.knife", valueColor: c.onSurface)
                } }
                SectionHeader(title: "Расписание") {
                    ConnectedButtonGroup(options: [0, 1], selection: $day, label: { $0 == 0 ? "Сегодня" : "Завтра" })
                }
                .padding(.top, 8)
                let date = Calendar.current.date(byAdding: .day, value: day, to: Calendar.current.startOfDay(for: Date()))!
                let lessons = store.lessons(on: date)
                if lessons.isEmpty {
                    EmptyStateView(icon: "sun.max.fill", title: "Уроков нет", subtitle: "Можно отдохнуть")
                } else {
                    ForEach(Array(lessons.enumerated()), id: \.element) { i, l in
                        LessonCard(index: i + 1, lesson: l).onTapGesture { openLesson = l }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 110)
        }
        .refreshable { await store.refreshAll() }
        .sheet(item: $openLesson) { LessonDetailSheet(lesson: $0) }
    }

    private var demoBanner: some View {
        Button { Task { await store.login() } } label: {
            HStack(spacing: 14) {
                Image(systemName: "info.circle.fill").font(.system(size: 26))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Демонстрационный режим").font(.meshTitleSmall)
                    Text("Данные вымышлены. Нажмите для входа через mos.ru").font(.meshCaption).multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "arrow.right").font(.system(size: 20, weight: .semibold))
            }
            .foregroundStyle(c.onTertiaryContainer)
            .padding(20)
            .meshGlass(c.tertiaryContainer.opacity(0.85), in: M3.card, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private var greeting: some View {
        HStack(spacing: 18) {
            AvatarView(url: store.student.avatarURL, initials: store.student.initials, size: 84)
            VStack(alignment: .leading, spacing: 8) {
                Text("Привет, \(store.student.firstName)!").font(.meshHeadline).foregroundStyle(c.onPrimaryContainer)
                HStack(spacing: 8) {
                    if !store.student.className.isEmpty {
                        Pill(text: store.student.className, background: c.onPrimaryContainer.opacity(0.12), foreground: c.onPrimaryContainer)
                    }
                    Text(store.student.schoolName).font(.meshCaption).foregroundStyle(c.onPrimaryContainer.opacity(0.85)).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        .liquidGlass(c.primary.opacity(0.35), in: M3.hero, interactive: true)
    }

    private func statCard(title: String, value: String, subtitle: String, icon: String, valueColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.meshBody).foregroundStyle(c.onSurfaceVariant)
                Spacer()
                Image(systemName: icon).foregroundStyle(c.primary).font(.system(size: 17, weight: .bold))
            }
            Text(value).font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(valueColor)
                .minimumScaleFactor(0.6).lineLimit(1)
            Text(subtitle).font(.meshCaption).foregroundStyle(c.onSurfaceVariant)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass(in: M3.card, interactive: true)
    }
}
