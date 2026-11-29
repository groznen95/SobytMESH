import SwiftUI

// Порт ui/screens/MarksScreen.kt + MarkCalculatorScreen.kt

struct MarksScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(\.mesh) private var c
    enum Mode: String, CaseIterable { case subjects = "Предметы", dates = "Даты" }
    @State private var mode: Mode = .subjects
    @State private var selected: StudyPeriod?
    @State private var openMark: MarkByDate?
    @State private var calcSubject: SubjectMarks?

    private var period: StudyPeriod? { selected ?? store.currentPeriod }

    /// Итоговая отметка предмета за выбранный период (subject_marks отдаёт periods с названиями).
    private func summary(_ s: SubjectMarks) -> SubjectMarks.Period? {
        guard let name = period?.name else { return s.periods?.last }
        return s.periods?.first { $0.title == name }
    }
    /// Оценки предмета за период. Как в Android: /marks за учебный год, разложенные по предмету и датам периода.
    private func marks(_ s: SubjectMarks) -> [MarkByDate] {
        store.marks(in: period).filter { m in
            (s.subjectId != nil && m.subjectId == s.subjectId) || m.subjectName == s.subjectName
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero
                if store.periods.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        ConnectedButtonGroup(options: store.periods, selection: Binding(get: { period ?? store.periods[0] }, set: { selected = $0 }),
                                             label: { $0.name ?? "" })
                    }
                }
                SectionHeader(title: "Оценки", subtitle: ruPlural(store.subjects.count, "предмет", "предмета", "предметов")) {
                    ConnectedButtonGroup(options: Mode.allCases, selection: $mode, label: { $0.rawValue },
                                         icon: { $0 == .subjects ? "list.bullet" : "calendar" })
                }
                if mode == .subjects {
                    ForEach(store.subjects) { s in
                        SubjectCard(subject: s, period: summary(s), marks: marks(s), onMark: { openMark = $0 },
                                    onCalc: { calcSubject = s })
                            .meshScrollFade()
                    }
                } else {
                    datesList
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 110)
        }
        .refreshable { try? await store.loadMarks() }
        .sheet(item: $openMark) { MarkDetailSheet(mark: $0) }
        .sheet(item: $calcSubject) { s in MarkCalculatorSheet(subject: s, marks: marks(s)) }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Средневзвешенный балл").font(.meshBody).foregroundStyle(c.onPrimaryContainer.opacity(0.8))
            Text("Средний балл: \(store.average(in: period).map { String(format: "%.2f", $0) } ?? "—")")
                .font(.meshDisplay).foregroundStyle(c.onPrimaryContainer).minimumScaleFactor(0.7).lineLimit(1)
            if let p = period, let t = p.name, let b = p.begin, let e = p.end {
                let f = MeshDate.ru("d MMMM")
                Text("\(t) (\(f.string(from: b)) — \(f.string(from: e)))").font(.meshCaption)
                    .foregroundStyle(c.onPrimaryContainer.opacity(0.7))
            }
        }
        .padding(24).frame(maxWidth: .infinity, alignment: .leading)
        .meshGlass(c.primary.opacity(0.45), in: M3.hero)
    }

    private var datesList: some View {
        let grouped = Dictionary(grouping: store.marks(in: period)) { String(($0.date ?? "").prefix(10)) }
        return ForEach(grouped.keys.sorted(by: >), id: \.self) { key in
            VStack(alignment: .leading, spacing: 8) {
                if let d = MeshDate.parse(key) {
                    Text(MeshDate.ru("d MMMM, EEEE").string(from: d)).font(.meshTitleSmall).foregroundStyle(c.onSurfaceVariant)
                }
                ForEach(grouped[key]!) { m in
                    Button { openMark = m } label: {
                        HStack(spacing: 14) {
                            MarkPlaque(value: m.value ?? "?", weight: m.weight)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.subjectName ?? "").font(.meshTitleSmall).foregroundStyle(c.onSurface)
                                Text(m.controlFormName ?? "").font(.meshCaption).foregroundStyle(c.onSurfaceVariant)
                            }
                            Spacer()
                        }
                        .padding(14).meshGlass(in: M3.sheetCard)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct SubjectCard: View {
    @Environment(\.mesh) private var c
    let subject: SubjectMarks
    let period: SubjectMarks.Period?
    let marks: [MarkByDate]
    var onMark: (MarkByDate) -> Void
    var onCalc: () -> Void
    @State private var expanded = false

    var body: some View {
        let avg = weightedAverage(marks.map { (value: $0.value, weight: $0.weight) })
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                SubjectBadge(name: subject.subjectName, size: 42)
                VStack(alignment: .leading, spacing: 4) {
                    Text(subject.subjectName ?? "").font(.meshTitle).foregroundStyle(c.onSurface)
                    Text("\(ruPlural(marks.count, "оценка", "оценки", "оценок"))\(period?.fixedValue != nil ? " • Итоговая оценка выставлена" : "")")
                        .font(.meshCaption).foregroundStyle(c.onSurfaceVariant)
                }
                Spacer(minLength: 4)
                if let f = period?.fixedValue {
                    let numeric = markNumeric(f) != nil
                    Pill(text: "Итог: \(f)", background: numeric ? c.successContainer : c.surfaceContainerHighest,
                         foreground: numeric ? c.onSuccessContainer : c.onSurfaceVariant, icon: "checkmark.seal.fill")
                }
                if let avg { Pill(text: String(format: "%.2f", avg), background: c.surfaceContainerHigh, foreground: c.onSurface) }
                Image(systemName: "chevron.down").rotationEffect(.degrees(expanded ? 180 : 0)).foregroundStyle(c.onSurfaceVariant)
            }
            if expanded {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(marks) { m in
                            Button { onMark(m) } label: { MarkPlaque(value: m.value ?? "?", weight: m.weight) }.buttonStyle(.plain)
                        }
                    }
                }
                Button(action: onCalc) { Label("Калькулятор оценок", systemImage: "function") }
                    .buttonStyle(.glass).tint(c.primary)
            }
        }
        .padding(20)
        .meshGlass(in: M3.card)
        .contentShape(M3.card)
        .onTapGesture { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { expanded.toggle() } }
    }
}

struct MarkDetailSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.mesh) private var c
    let mark: MarkByDate
    @State private var details: MarkDetails?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    MarkPlaque(value: mark.value ?? "?", weight: mark.weight, size: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(mark.subjectName ?? "").font(.meshTitle)
                        Text(mark.controlFormName ?? "").font(.meshBody).foregroundStyle(c.onSurfaceVariant)
                    }
                }
                infoRow("Вес", (mark.weight ?? 1).formatted())
                if let d = mark.date { infoRow("Дата", d) }
                if let t = details?.createdAt ?? mark.createdAt { infoRow("Выставлена", t.replacingOccurrences(of: "T", with: " ")) }
                if let cm = details?.comment ?? mark.comment, !cm.isEmpty { infoRow("Комментарий", cm) }
                if let hist = details?.history, !hist.isEmpty {
                    Text("История изменений").font(.meshTitleSmall)
                    ForEach(hist, id: \.self) { h in
                        HStack { Text(h.before?.value ?? "—"); Image(systemName: "arrow.right"); Text(h.after?.value ?? "—"); Spacer(); Text(h.date ?? "") }
                            .font(.meshBody).padding(12).meshGlass(c.surfaceContainerHighest.opacity(0.35), in: M3.inner)
                    }
                }
                if let dist = details?.classResults?.marksDistributions, !dist.isEmpty {
                    Text("Успеваемость класса").font(.meshTitleSmall)
                    ForEach(dist, id: \.self) { d in
                        HStack(spacing: 10) {
                            MarkPlaque(value: d.markValue?.origin ?? "\(d.markValue?.five ?? 0)", size: 32)
                            GeometryReader { g in
                                Capsule().fill(c.primary).frame(width: g.size.width * CGFloat(d.percentageOfStudents ?? 0) / 100)
                            }.frame(height: 10)
                            Text("\(d.numberOfStudents ?? 0)").font(.meshLabel).frame(width: 32)
                        }
                    }
                }
            }
            .padding(24)
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.regularMaterial)
        .task {
            guard !store.isDemo, let id = mark.id else { return }
            details = try? await MeshAPI.shared.markDetails(markId: id, personGuid: store.student.personGuid)
        }
    }

    private func infoRow(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) { Text(k).foregroundStyle(c.onSurfaceVariant); Spacer(); Text(v).multilineTextAlignment(.trailing) }
            .font(.meshBody).padding(14).meshGlass(c.surfaceContainerHighest.opacity(0.35), in: M3.inner)
    }
}

/// Калькулятор: сколько пятёрок (или четвёрок) нужно для целевого среднего.
struct MarkCalculatorSheet: View {
    @Environment(\.mesh) private var c
    let subject: SubjectMarks
    let marks: [MarkByDate]
    @State private var target = 4.5
    @State private var addValue = 5
    @State private var addWeight = 1.0

    private var current: Double? { weightedAverage(marks.map { (value: $0.value, weight: $0.weight) }) }
    private var needed: Int? {
        var sum = 0.0, w = 0.0
        for m in marks { if let v = markNumeric(m.value) { sum += v * (m.weight ?? 1); w += m.weight ?? 1 } }
        if w > 0, sum / w >= target { return 0 }
        guard Double(addValue) > target else { return nil }
        // (sum + n*v*wt) / (w + n*wt) >= target  ⇒  n >= (target*w - sum) / (wt*(v - target))
        return Int(ceil((target * w - sum) / (addWeight * (Double(addValue) - target)) - 1e-9))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(subject.subjectName ?? "").font(.meshHeadline)
            Text("Сейчас: \(current.map { String(format: "%.2f", $0) } ?? "—")").font(.meshTitleSmall).foregroundStyle(c.onSurfaceVariant)
            VStack(alignment: .leading) {
                Text("Цель: \(String(format: "%.2f", target))").font(.meshLabel)
                Slider(value: $target, in: 2.5...5, step: 0.05).tint(c.primary)
            }
            Picker("Оценка", selection: $addValue) { ForEach([5, 4, 3], id: \.self) { Text("\($0)") } }.pickerStyle(.segmented)
            Picker("Вес", selection: $addWeight) { ForEach([1.0, 2.0, 3.0], id: \.self) { Text("вес \(Int($0))") } }.pickerStyle(.segmented)
            Group {
                if let n = needed {
                    Text(n == 0 ? "Цель уже достигнута 🎉" : "Нужно ещё \(n) × «\(addValue)»")
                } else {
                    Text("С оценкой «\(addValue)» цель недостижима")
                }
            }
            .font(.meshTitle).foregroundStyle(c.onPrimaryContainer)
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .meshGlass(c.primaryContainer.opacity(0.8), in: M3.card)
            Spacer()
        }
        .padding(24)
        .presentationDetents([.medium])
        .presentationBackground(.regularMaterial)
    }
}
