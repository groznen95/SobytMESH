import SwiftUI

// Порт ui/screens/ScheduleScreen.kt

struct ScheduleScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(\.mesh) private var c
    @State private var weekStart = Calendar(identifier: .iso8601).dateInterval(of: .weekOfYear, for: Date())!.start
    @State private var selected = Calendar.current.startOfDay(for: Date())
    @State private var openLesson: EventItem?
    @State private var loading = false

    private var days: [Date] { (0..<6).map { Calendar.current.date(byAdding: .day, value: $0, to: weekStart)! } }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                weekPicker
                let lessons = store.lessons(on: selected)
                if loading && lessons.isEmpty {
                    ProgressView().padding(40)
                } else if lessons.isEmpty {
                    EmptyStateView(icon: "calendar.badge.checkmark", title: "Нет уроков", subtitle: "В этот день занятий нет")
                } else {
                    ForEach(Array(lessons.enumerated()), id: \.element) { i, l in
                        LessonCard(index: i + 1, lesson: l).onTapGesture { openLesson = l }.meshScrollFade()
                            .transition(.asymmetric(insertion: .push(from: .trailing), removal: .opacity))
                    }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 110)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: selected)
        }
        .refreshable { await load() }
        .sheet(item: $openLesson) { LessonDetailSheet(lesson: $0) }
        .onChange(of: weekStart) { Task { await load() } }
    }

    private func load() async {
        loading = true; defer { loading = false }
        do { try await store.loadWeek(around: weekStart) } catch { store.error = error.localizedDescription }
    }

    private var weekPicker: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "calendar").foregroundStyle(c.primary)
                Text(MeshDate.ru("LLLL yyyy").string(from: selected).capitalized).font(.meshTitleSmall).foregroundStyle(c.onSurface)
                Button { shift(-7) } label: { Image(systemName: "chevron.left") }
                Button { shift(7) } label: { Image(systemName: "chevron.right") }
                Spacer()
                if !Calendar.current.isDateInToday(selected) {
                    Button("Сегодня") {
                        selected = Calendar.current.startOfDay(for: Date())
                        weekStart = Calendar(identifier: .iso8601).dateInterval(of: .weekOfYear, for: Date())!.start
                    }.font(.meshLabel)
                }
            }
            .tint(c.onSurfaceVariant)
            HStack(spacing: 4) {
                ForEach(days, id: \.self) { d in
                    let on = Calendar.current.isDate(d, inSameDayAs: selected)
                    Button { selected = d } label: {
                        HStack(spacing: 3) {
                            Text(MeshDate.ru("EE").string(from: d).uppercased()).font(.system(size: 13, weight: .medium, design: .rounded))
                            Text(MeshDate.ru("d").string(from: d)).font(.system(size: 16, weight: .bold, design: .rounded))
                        }
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .foregroundStyle(on ? c.onPrimaryContainer : c.onSurfaceVariant)
                        .background(on ? c.primaryContainer : c.surfaceContainerHigh,
                                    in: RoundedRectangle(cornerRadius: on ? 14 : 23, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .meshGlass(in: M3.card)
    }

    private func shift(_ days: Int) {
        weekStart = Calendar.current.date(byAdding: .day, value: days, to: weekStart)!
        selected = Calendar.current.date(byAdding: .day, value: days, to: selected)!
    }
}
