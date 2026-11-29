import SwiftUI

// Вкладка «Оценки». Порт ui/screens/MarksScreen.kt + MarkCalculatorScreen.kt в нативном iOS-стиле.

struct MarksScreen: View {
    @Environment(AppStore.self) private var store
    enum Mode: String, CaseIterable { case subjects = "Предметы", dates = "По датам" }
    @State private var mode: Mode = .subjects
    @State private var selected: StudyPeriod?
    @State private var openMark: MarkByDate?

    private var period: StudyPeriod? { selected ?? store.currentPeriod }

    /// Итоговая отметка предмета за выбранный период.
    private func summary(_ s: SubjectMarks) -> SubjectMarks.Period? {
        guard let name = period?.name else { return s.periods?.last }
        return s.periods?.first { $0.title == name }
    }
    /// Оценки предмета за период: /marks за учебный год, разложенные по предмету и датам периода (как в Android).
    private func marks(_ s: SubjectMarks) -> [MarkByDate] {
        store.marks(in: period).filter { m in
            (s.subjectId != nil && m.subjectId == s.subjectId) || m.subjectName == s.subjectName
        }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Средневзвешенный балл").font(.subheadline).foregroundStyle(.secondary)
                    Text(store.average(in: period).map { String(format: "%.2f", $0) } ?? "—")
                        .font(.system(size: 44, weight: .bold, design: .default).monospacedDigit())
                    if let p = period, let t = p.name, let b = p.begin, let e = p.end {
                        let f = MeshDate.ru("d MMMM")
                        Text("\(t), \(f.string(from: b)) — \(f.string(from: e))").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                Picker("Вид", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            if mode == .subjects {
                Section {
                    ForEach(store.subjects) { s in
                        let ms = marks(s)
                        NavigationLink {
                            SubjectDetailScreen(subject: s, summary: summary(s), marks: ms)
                        } label: {
                            SubjectRow(subject: s, summary: summary(s), marks: ms)
                        }
                    }
                } header: { Text(ruPlural(store.subjects.count, "предмет", "предмета", "предметов")) }
            } else {
                let grouped = Dictionary(grouping: store.marks(in: period)) { String(($0.date ?? "").prefix(10)) }
                ForEach(grouped.keys.sorted(by: >), id: \.self) { key in
                    Section(MeshDate.parse(key).map { MeshDate.ru("d MMMM, EEEE").string(from: $0) } ?? key) {
                        ForEach(grouped[key]!) { m in
                            Button { openMark = m } label: {
                                HStack(spacing: 12) {
                                    MarkPlaque(value: m.value ?? "?", weight: m.weight)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(m.subjectName ?? "")
                                        Text(m.controlFormName ?? "").font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .tint(.primary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Оценки")
        .toolbar {
            if store.periods.count > 1 {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Период", selection: Binding(get: { period ?? store.periods[0] }, set: { selected = $0 })) {
                            ForEach(store.periods) { Text($0.name ?? "").tag($0) }
                        }
                    } label: {
                        Label(period?.name ?? "Период", systemImage: "calendar")
                    }
                }
            }
        }
        .profileToolbar()
        .refreshable { try? await store.loadMarks() }
        .sheet(item: $openMark) { MarkDetailSheet(mark: $0) }
    }
}

struct SubjectRow: View {
    let subject: SubjectMarks
    let summary: SubjectMarks.Period?
    let marks: [MarkByDate]
    var body: some View {
        let avg = weightedAverage(marks.map { (value: $0.value, weight: $0.weight) })
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(subject.subjectName ?? "")
                HStack(spacing: 4) {
                    ForEach(Array(marks.suffix(8).enumerated()), id: \.offset) { _, m in
                        MarkPlaque(value: m.value ?? "?", size: 22)
                    }
                    if marks.isEmpty { Text("Нет оценок").font(.subheadline).foregroundStyle(.secondary) }
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let avg { Text(String(format: "%.2f", avg)).font(.headline.monospacedDigit()) }
                if let f = summary?.fixedValue { Text("Итог: \(f)").font(.caption).foregroundStyle(.secondary) }
            }
        }
        .padding(.vertical, 2)
    }
}

/// Предмет: все оценки периода и калькулятор.
struct SubjectDetailScreen: View {
    let subject: SubjectMarks
    let summary: SubjectMarks.Period?
    let marks: [MarkByDate]
    @State private var openMark: MarkByDate?

    var body: some View {
        List {
            Section {
                LabeledContent("Средний балл", value: weightedAverage(marks.map { (value: $0.value, weight: $0.weight) })
                    .map { String(format: "%.2f", $0) } ?? "—")
                if let f = summary?.fixedValue { LabeledContent("Итоговая", value: f) }
                LabeledContent("Оценок", value: "\(marks.count)")
            }
            MarkCalculatorSection(marks: marks)
            Section("Оценки") {
                if marks.isEmpty { Text("Оценок пока нет").foregroundStyle(.secondary) }
                ForEach(marks.sorted { ($0.date ?? "") > ($1.date ?? "") }) { m in
                    Button { openMark = m } label: {
                        HStack(spacing: 12) {
                            MarkPlaque(value: m.value ?? "?", weight: m.weight)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.controlFormName ?? "Оценка")
                                Text(MeshDate.parse(m.date).map { MeshDate.ru("d MMMM").string(from: $0) } ?? "")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .tint(.primary)
                }
            }
        }
        .navigationTitle(subject.subjectName ?? "Предмет")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $openMark) { MarkDetailSheet(mark: $0) }
    }
}

/// Калькулятор: сколько нужно отметок для целевого среднего.
struct MarkCalculatorSection: View {
    let marks: [MarkByDate]
    @State private var target = 4.5
    @State private var addValue = 5
    @State private var addWeight = 1.0

    private var needed: Int? {
        var sum = 0.0, w = 0.0
        for m in marks { if let v = markNumeric(m.value) { sum += v * (m.weight ?? 1); w += m.weight ?? 1 } }
        if w > 0, sum / w >= target { return 0 }
        guard Double(addValue) > target else { return nil }
        // (sum + n*v*wt) / (w + n*wt) >= target  ⇒  n >= (target*w - sum) / (wt*(v - target))
        return Int(ceil((target * w - sum) / (addWeight * (Double(addValue) - target)) - 1e-9))
    }

    var body: some View {
        Section {
            Stepper(value: $target, in: 2.5...5, step: 0.1) {
                LabeledContent("Цель", value: String(format: "%.1f", target))
            }
            Picker("Оценка", selection: $addValue) { ForEach([5, 4, 3], id: \.self) { Text("\($0)").tag($0) } }
            Picker("Вес", selection: $addWeight) { ForEach([1.0, 2.0, 3.0], id: \.self) { Text("\(Int($0))").tag($0) } }
            Group {
                if let n = needed {
                    Text(n == 0 ? "Цель уже достигнута" : "Нужно ещё \(n) × «\(addValue)»")
                } else {
                    Text("С оценкой «\(addValue)» цель недостижима")
                }
            }
            .font(.headline)
        } header: { Text("Калькулятор") }
    }
}

struct MarkDetailSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let mark: MarkByDate
    @State private var details: MarkDetails?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        MarkPlaque(value: mark.value ?? "?", weight: mark.weight, size: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mark.subjectName ?? "").font(.headline)
                            Text(mark.controlFormName ?? "").foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    LabeledContent("Вес", value: (mark.weight ?? 1).formatted())
                    if let d = mark.date { LabeledContent("Дата", value: d) }
                    if let t = details?.createdAt ?? mark.createdAt { LabeledContent("Выставлена", value: t.replacingOccurrences(of: "T", with: " ")) }
                    if let cm = details?.comment ?? mark.comment, !cm.isEmpty { LabeledContent("Комментарий", value: cm) }
                }
                if let hist = details?.history, !hist.isEmpty {
                    Section("История изменений") {
                        ForEach(hist, id: \.self) { h in
                            LabeledContent(h.date ?? "", value: "\(h.before?.value ?? "—") → \(h.after?.value ?? "—")")
                        }
                    }
                }
                if let dist = details?.classResults?.marksDistributions, !dist.isEmpty {
                    Section("Успеваемость класса") {
                        ForEach(dist, id: \.self) { d in
                            HStack(spacing: 10) {
                                MarkPlaque(value: d.markValue?.origin ?? "\(d.markValue?.five ?? 0)", size: 26)
                                ProgressView(value: Double(d.percentageOfStudents ?? 0), total: 100)
                                Text("\(d.numberOfStudents ?? 0)").monospacedDigit().foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Оценка").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .task {
            guard !store.isDemo, let id = mark.id else { return }
            details = try? await MeshAPI.shared.markDetails(markId: id, personGuid: store.student.personGuid)
        }
    }
}
