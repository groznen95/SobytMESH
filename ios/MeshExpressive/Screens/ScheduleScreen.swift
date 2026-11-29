import SwiftUI

// Вкладка «Расписание». Порт ui/screens/ScheduleScreen.kt: неделя сверху, уроки дня списком.

struct ScheduleScreen: View {
    @Environment(AppStore.self) private var store
    @State private var weekStart = Calendar(identifier: .iso8601).dateInterval(of: .weekOfYear, for: Date())!.start
    @State private var selected = Calendar.current.startOfDay(for: Date())
    @State private var openLesson: EventItem?
    @State private var loading = false

    private var days: [Date] { (0..<6).map { Calendar.current.date(byAdding: .day, value: $0, to: weekStart)! } }

    var body: some View {
        List {
            Section {
                HStack(spacing: 0) {
                    ForEach(days, id: \.self) { d in
                        let on = Calendar.current.isDate(d, inSameDayAs: selected)
                        let today = Calendar.current.isDateInToday(d)
                        Button { selected = d } label: {
                            VStack(spacing: 4) {
                                Text(MeshDate.ru("EEEEEE").string(from: d).uppercased()).font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                                Text(MeshDate.ru("d").string(from: d)).font(.body.weight(on ? .bold : .regular))
                                    .foregroundStyle(on ? Color.white : (today ? Color.accentColor : Color.primary))
                                    .frame(width: 34, height: 34)
                                    .background { if on { Circle().fill(Color.accentColor) } }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                let lessons = store.lessons(on: selected)
                if loading && lessons.isEmpty {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if lessons.isEmpty {
                    Text("Уроков нет").foregroundStyle(.secondary)
                }
                ForEach(lessons) { l in
                    Button { openLesson = l } label: { LessonRow(lesson: l) }.tint(.primary)
                }
            } header: {
                Text(MeshDate.ru("EEEE, d MMMM").string(from: selected).capitalized)
            }
        }
        .navigationTitle(MeshDate.ru("LLLL").string(from: selected).capitalized)
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button("Назад", systemImage: "chevron.left") { shift(-7) }
                Button("Вперёд", systemImage: "chevron.right") { shift(7) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if !Calendar.current.isDateInToday(selected) {
                    Button("Сегодня") {
                        selected = Calendar.current.startOfDay(for: Date())
                        weekStart = Calendar(identifier: .iso8601).dateInterval(of: .weekOfYear, for: Date())!.start
                    }
                }
            }
        }
        .profileToolbar()
        .refreshable { await load() }
        .sheet(item: $openLesson) { LessonDetailSheet(lesson: $0) }
        .onChange(of: weekStart) { Task { await load() } }
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func load() async {
        loading = true; defer { loading = false }
        do { try await store.loadWeek(around: weekStart) } catch { store.error = error.localizedDescription }
    }

    private func shift(_ days: Int) {
        weekStart = Calendar.current.date(byAdding: .day, value: days, to: weekStart)!
        selected = Calendar.current.date(byAdding: .day, value: days, to: selected)!
    }
}
