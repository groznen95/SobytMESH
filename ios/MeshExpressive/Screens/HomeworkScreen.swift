import SwiftUI

// Вкладка «Задания». Порт ui/screens/HomeworkScreen.kt в стиле «Напоминаний».

struct HomeworkScreen: View {
    @Environment(AppStore.self) private var store
    enum Filter: String, CaseIterable { case tomorrow = "На завтра", all = "Все", undone = "Невыполненные" }
    @State private var filter: Filter = .tomorrow

    private var filtered: [HomeworkItem] {
        let tomorrow = MeshDate.day.string(from: Date().addingTimeInterval(86400))
        return store.homeworks.filter { hw in
            switch filter {
            case .tomorrow: (hw.date ?? "").hasPrefix(tomorrow)
            case .all: true
            case .undone: hw.isDone != true
            }
        }
    }

    var body: some View {
        let grouped = Dictionary(grouping: filtered) { String(($0.date ?? "").prefix(10)) }
        List {
            Section {
                Picker("Фильтр", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            if grouped.isEmpty {
                EmptyStateView(icon: "checkmark.circle", title: "Заданий нет", subtitle: "По выбранному фильтру ничего не найдено")
                    .listRowBackground(Color.clear)
            }
            ForEach(grouped.keys.sorted(), id: \.self) { key in
                Section(MeshDate.parse(key).map { MeshDate.ru("EEEE, d MMMM").string(from: $0).capitalized } ?? key) {
                    ForEach(grouped[key]!) { hw in HomeworkRow(hw: hw) }
                }
            }
        }
        .navigationTitle("Задания")
        .profileToolbar()
        .refreshable { try? await store.loadHomeworks() }
    }
}

struct HomeworkRow: View {
    @Environment(AppStore.self) private var store
    let hw: HomeworkItem
    @State private var openLesson: EventItem?

    /// Урок, к которому задано ДЗ (там материалы и тесты ЦДЗ).
    private var lesson: EventItem? {
        let day = String((hw.date ?? "").prefix(10))
        return store.events.first { e in
            (e.startAt ?? "").hasPrefix(day) && (e.subjectId == hw.subjectId || e.subjectName == hw.subjectName)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button { Task { await store.toggleHomework(hw) } } label: {
                Image(systemName: hw.isDone == true ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(hw.isDone == true ? Color.accentColor : Color(.tertiaryLabel))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: hw.isDone)
            VStack(alignment: .leading, spacing: 4) {
                Text(hw.subjectName ?? "").font(.body.weight(.semibold))
                Text(LocalizedStringKey(hw.description ?? "")).font(.subheadline)
                    .foregroundStyle(hw.isDone == true ? .secondary : .primary)
                ForEach(hw.attachments ?? [], id: \.self) { a in
                    if let s = a.link ?? a.url, let url = URL(string: s.hasPrefix("http") ? s : "https://school.mos.ru\(s)") {
                        Link(destination: url) { Label(a.name ?? a.fileName ?? "Файл", systemImage: "paperclip").font(.subheadline) }
                    }
                }
                if lesson != nil {
                    Button { openLesson = lesson } label: { Label("Материалы и ЦДЗ", systemImage: "doc.text") }
                        .font(.subheadline).buttonStyle(.borderless)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .contextMenu {
            if let lesson { Button("Материалы и ЦДЗ", systemImage: "doc.text") { openLesson = lesson } }
            Button("Скопировать", systemImage: "doc.on.doc") { UIPasteboard.general.string = hw.description }
        }
        .sheet(item: $openLesson) { LessonDetailSheet(lesson: $0) }
    }
}
