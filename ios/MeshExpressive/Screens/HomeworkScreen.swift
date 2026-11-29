import SwiftUI

// Порт ui/screens/HomeworkScreen.kt

struct HomeworkScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(\.mesh) private var c
    enum Filter: String, CaseIterable { case tomorrow = "На завтра", all = "Все", undone = "Невыполненные", cdz = "с ЦДЗ" }
    @State private var filter: Filter = .tomorrow

    private var filtered: [HomeworkItem] {
        let tomorrow = MeshDate.day.string(from: Date().addingTimeInterval(86400))
        return store.homeworks.filter { hw in
            switch filter {
            case .tomorrow: (hw.date ?? "").hasPrefix(tomorrow)
            case .all: true
            case .undone: hw.isDone != true
            case .cdz: hw.type?.uppercased() == "CDZ" || (hw.description ?? "").localizedCaseInsensitiveContains("ЦДЗ")
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView(.horizontal, showsIndicators: false) {
                    ConnectedButtonGroup(options: Filter.allCases, selection: $filter, label: { $0.rawValue })
                }
                .frame(maxWidth: .infinity)
                let grouped = Dictionary(grouping: filtered) { String(($0.date ?? "").prefix(10)) }
                if grouped.isEmpty {
                    EmptyStateView(icon: "checkmark.seal.fill", title: "Заданий нет", subtitle: "По выбранному фильтру ничего не найдено")
                }
                ForEach(grouped.keys.sorted(), id: \.self) { key in
                    if let d = MeshDate.parse(key) {
                        Text(MeshDate.ru("EEEE, d MMMM").string(from: d).capitalized)
                            .font(.meshTitleSmall).foregroundStyle(c.onSurfaceVariant).padding(.top, 8)
                    }
                    ForEach(grouped[key]!) { hw in HomeworkRow(hw: hw).meshScrollFade() }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 110)
        }
        .refreshable { try? await store.loadHomeworks() }
    }
}

struct HomeworkRow: View {
    @Environment(AppStore.self) private var store
    @Environment(\.mesh) private var c
    let hw: HomeworkItem
    @State private var expanded = false
    @State private var openLesson: EventItem?

    /// Урок, к которому задано ДЗ (там материалы и тесты ЦДЗ).
    private var lesson: EventItem? {
        let day = String((hw.date ?? "").prefix(10))
        return store.events.first { e in
            (e.startAt ?? "").hasPrefix(day) && (e.subjectId == hw.subjectId || e.subjectName == hw.subjectName)
        }
    }
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Button { Task { await store.toggleHomework(hw) } } label: {
                Image(systemName: hw.isDone == true ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 26)).foregroundStyle(hw.isDone == true ? c.success : c.outline)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: hw.isDone)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    SubjectBadge(name: hw.subjectName, size: 28)
                    Text(hw.subjectName ?? "").font(.meshTitleSmall).foregroundStyle(c.onSurface)
                }
                Text(LocalizedStringKey(hw.description ?? "")).font(.meshBody).foregroundStyle(c.onSurfaceVariant)
                    .lineLimit(expanded ? nil : 3)
                    .strikethrough(hw.isDone == true, color: c.outline)
                if let lesson {
                    Button { openLesson = lesson } label: {
                        Label("Материалы и ЦДЗ", systemImage: "checklist.checked").font(.meshLabel)
                    }
                    .buttonStyle(.glass).tint(c.primary).controlSize(.small)
                }
                ForEach(hw.attachments ?? [], id: \.self) { a in
                    if let s = a.link ?? a.url, let url = URL(string: s.hasPrefix("http") ? s : "https://school.mos.ru\(s)") {
                        Link(destination: url) { Label(a.name ?? a.fileName ?? "Файл", systemImage: "paperclip").font(.meshLabel) }
                            .tint(c.primary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .meshGlass(in: M3.sheetCard)
        .onTapGesture { withAnimation(.snappy) { expanded.toggle() } }
        .sheet(item: $openLesson) { LessonDetailSheet(lesson: $0) }
    }
}
