import SwiftUI

// Дополнительные разделы из профиля. Порт AttendanceScreen.kt, MealsScreen.kt, RatingScreen.kt,
// GiftsScreen.kt, PortfolioScreen.kt (+ ГИА из ExamsScreen.kt), ClassmatesScreen.kt — в нативном стиле.
// Не портировано намеренно: раскрытие анонимного рейтинга и «инспектор» ID одноклассников,
// отправка подарков, опросы об учителях.

/// Оболочка раздела: загрузка, ошибка, pull-to-refresh.
struct FeaturePage<Content: View>: View {
    let title: String
    let load: () async throws -> Void
    @ViewBuilder var content: Content
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        List {
            if loading {
                HStack { Spacer(); ProgressView(); Spacer() }.listRowBackground(Color.clear)
            } else if let error {
                EmptyStateView(icon: "exclamationmark.triangle", title: "Не удалось загрузить", subtitle: error)
                    .listRowBackground(Color.clear)
            } else {
                content
            }
        }
        .navigationTitle(title)
        .refreshable { await run() }
        .task { await run() }
    }

    private func run() async {
        do { try await load(); error = nil } catch { self.error = error.localizedDescription }
        loading = false
    }
}

private func rub(_ kopecks: Int?) -> String {
    (Double(kopecks ?? 0) / 100).formatted(.currency(code: "RUB").locale(Locale(identifier: "ru_RU")))
}

private func dayTitle(_ s: String?) -> String {
    MeshDate.parse(s).map { MeshDate.ru("EEEE, d MMMM").string(from: $0).capitalized } ?? (s ?? "")
}

// MARK: - Посещения (турникеты)

struct AttendanceScreen: View {
    @Environment(AppStore.self) private var store
    @State private var days: [VisitsResponse.Day] = []

    var body: some View {
        FeaturePage(title: "Посещения", load: {
            days = try await MeshAPI.shared.visits(personGuid: store.student.personGuid,
                                                   from: Date().addingTimeInterval(-30 * 86400), to: Date())
        }) {
            if days.isEmpty { EmptyStateView(icon: "door.left.hand.open", title: "Проходов нет", subtitle: "За последние 30 дней") }
            ForEach(days, id: \.self) { d in
                Section(dayTitle(d.date)) {
                    ForEach(d.visits ?? [], id: \.self) { v in
                        HStack {
                            Label(time(v.in), systemImage: "arrow.right.to.line")
                            Spacer()
                            Label(time(v.out), systemImage: "arrow.left.to.line")
                            Spacer()
                            Text(v.duration ?? "").foregroundStyle(.secondary)
                        }
                        .monospacedDigit()
                    }
                }
            }
        }
    }

    private func time(_ s: String?) -> String {
        guard let s, !s.isEmpty else { return "—" }
        let t = MeshDate.time(s)
        return t.isEmpty ? String(s.suffix(8).prefix(5)) : t
    }
}

// MARK: - Питание («Москвёнок»)

struct MealsScreen: View {
    @Environment(AppStore.self) private var store
    @State private var orders: [OrdersResponse.Order] = []

    var body: some View {
        FeaturePage(title: "Питание", load: {
            try await store.loadMeals()
            orders = try await MeshAPI.shared.mealOrders(personGuid: store.student.personGuid,
                                                         from: Date().addingTimeInterval(-60 * 86400), to: Date())
        }) {
            Section {
                LabeledContent("Баланс карты") {
                    Text(store.mealsBalanceRub.map { $0.formatted(.currency(code: "RUB").locale(Locale(identifier: "ru_RU"))) } ?? "—")
                        .font(.title2.weight(.semibold))
                }
            }
            Section("Покупки за 60 дней") {
                if orders.isEmpty { Text("Покупок нет").foregroundStyle(.secondary) }
                ForEach(orders) { o in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(dayTitle(o.createdAt)).font(.headline)
                            Spacer()
                            Text(rub(o.totalPrice ?? o.price)).monospacedDigit()
                        }
                        ForEach(o.items ?? [], id: \.self) { i in
                            let n = i.dish ?? i.complex
                            HStack { Text(n?.name ?? "Позиция"); Spacer(); Text(rub(n?.price)).monospacedDigit() }
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Рейтинг (успеваемость анонимно, звёзды — с именами от сервера)

struct RatingScreen: View {
    @Environment(AppStore.self) private var store
    @State private var short: RatingShort?
    @State private var rank: [ClassRankItem] = []
    @State private var stars: [StarRatingItem] = []
    enum Mode: String, CaseIterable { case marks = "Успеваемость", stars = "Звёзды" }
    @State private var mode: Mode = .marks

    var body: some View {
        FeaturePage(title: "Рейтинг", load: {
            stars = (try? await MeshAPI.shared.starRating(classUid: store.student.classUid)) ?? []
            let p = store.currentPeriod
            short = try? await MeshAPI.shared.ratingShort(personGuid: store.student.personGuid,
                                                          from: p?.begin ?? Date().addingTimeInterval(-60 * 86400), to: Date())
            rank = try await MeshAPI.shared.classRank(personGuid: store.student.personGuid, classUnitId: store.student.classUnitId)
        }) {
            let me = rank.first { $0.personId == store.student.personGuid }
            Section {
                LabeledContent("Место в классе", value: "\(me?.rank?.rankPlace ?? short?.rankPlace ?? 0) из \(short?.studentsCount ?? rank.count)")
                if let p = short?.parallelRank, p > 0 { LabeledContent("В параллели", value: "\(p) из \(short?.totalInParallel ?? 0)") }
            }
            Section {
                Picker("Рейтинг", selection: $mode) { ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            }
            if mode == .stars {
                Section {
                    if stars.isEmpty { Text("Рейтинг пуст").foregroundStyle(.secondary) }
                    ForEach(stars) { r in
                        let m = r.asClassmate
                        let mine = m.isSame(firstName: store.student.firstName, lastName: store.student.lastName)
                        HStack {
                            Text("\(r.rating ?? 0)").monospacedDigit().foregroundStyle(.secondary).frame(width: 28, alignment: .leading)
                            Text(m.name).fontWeight(mine ? .semibold : .regular)
                            if mine { Text("Вы").font(.caption).foregroundStyle(.tint) }
                            Spacer()
                            Label("\(r.spentPoints ?? 0)", systemImage: "star.fill").labelStyle(.titleAndIcon)
                                .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                } header: { Text("Потрачено звёзд") }
            } else {
                Section {
                    ForEach(rank) { r in
                        let mine = r.personId == store.student.personGuid
                        HStack {
                            Text("\(r.rank?.rankPlace ?? 0)").monospacedDigit().foregroundStyle(.secondary).frame(width: 28, alignment: .leading)
                            Text(mine ? "Вы" : "Ученик").fontWeight(mine ? .semibold : .regular)
                            Spacer()
                            if let a = r.rank?.averageMarkFive { Text(String(format: "%.2f", a)).monospacedDigit() }
                        }
                    }
                } header: { Text("Класс") } footer: { Text("МЭШ показывает этот рейтинг анонимно.") }
            }
        }
    }
}

// MARK: - Награды и задания за звёзды

struct GiftsScreen: View {
    @Environment(AppStore.self) private var store
    @State private var profile: GamificationProfile?
    @State private var works: [WorksResponse.Work] = []
    @State private var rewards: [ProfileRewardsResponse.Reward] = []

    var body: some View {
        FeaturePage(title: "Награды", load: {
            let p = try await MeshAPI.shared.gamificationProfile(personGuid: store.student.personGuid)
            profile = p
            if let id = p.id {
                works = (try? await MeshAPI.shared.gamificationWorks(profileId: id)) ?? []
                rewards = (try? await MeshAPI.shared.receivedRewards(profileId: id)) ?? []
            }
        }) {
            if let p = profile {
                Section {
                    LabeledContent("Звёзды", value: "\(p.balance ?? 0)")
                    LabeledContent("Уровень", value: "\(p.level ?? 1)")
                    ProgressView(value: Double(p.points ?? 0), total: Double(max(p.nextLevelXp ?? 1, 1)))
                }
            }
            Section("Задания") {
                if works.isEmpty { Text("Нет доступных заданий").foregroundStyle(.secondary) }
                ForEach(works) { w in
                    HStack(spacing: 12) {
                        AsyncImage(url: w.imageUrl.flatMap(URL.init)) { $0.resizable().scaledToFill() } placeholder: { Color(.systemGray5) }
                            .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(w.displayTitle)
                            if let d = w.description, !d.isEmpty { Text(d).font(.subheadline).foregroundStyle(.secondary).lineLimit(2) }
                        }
                        Spacer()
                        Text("+\(w.points ?? 0)").monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            }
            Section("Полученные награды") {
                if rewards.isEmpty { Text("Пока пусто").foregroundStyle(.secondary) }
                ForEach(rewards) { r in
                    HStack(spacing: 12) {
                        AsyncImage(url: r.imageUrl.flatMap(URL.init)) { $0.resizable().scaledToFit() } placeholder: { Color(.systemGray5) }
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name ?? "Награда")
                            if let f = r.from { Text("от \(f.firstName ?? "") \(f.lastName ?? "")").font(.subheadline).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Портфолио и ГИА

struct PortfolioScreen: View {
    @Environment(AppStore.self) private var store
    @State private var rewards: [PortfolioReward] = []
    @State private var events: [PortfolioEvent] = []
    @State private var exams: [GovExam] = []

    var body: some View {
        FeaturePage(title: "Портфолио", load: {
            let g = store.student.personGuid
            async let r = MeshAPI.shared.portfolioRewards(personGuid: g)
            async let e = MeshAPI.shared.portfolioEvents(personGuid: g)
            async let x = MeshAPI.shared.govExams(personGuid: g)
            rewards = (try? await r) ?? []; events = (try? await e) ?? []; exams = (try? await x) ?? []
        }) {
            if rewards.isEmpty && events.isEmpty && exams.isEmpty {
                EmptyStateView(icon: "rosette", title: "Портфолио пусто").listRowBackground(Color.clear)
            }
            if !exams.isEmpty {
                Section("Экзамены ГИА") {
                    ForEach(exams) { x in
                        HStack {
                            item(x.name, [x.formaGia, x.date])
                            Spacer()
                            if let m = x.normalizedMarkValue { MarkPlaque(value: m) }
                            if let p = x.primaryMarkValue { Text("\(p)/\(x.primaryMarkBasis ?? 0)").monospacedDigit().foregroundStyle(.secondary) }
                        }
                    }
                }
            }
            if !rewards.isEmpty {
                Section("Награды") { ForEach(rewards) { r in item(r.name, [r.levelReward?.text, r.rewardType?.text, r.date]) } }
            }
            if !events.isEmpty {
                Section("Олимпиады и мероприятия") {
                    ForEach(events) { e in item(e.name, [e.levelOlympiad?.text ?? e.levelEvent?.text, e.category?.text, e.startDate]) }
                }
            }
        }
    }

    private func item(_ title: String?, _ meta: [String?]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title ?? "")
            Text(meta.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Одноклассники (только список класса, без ID и без связи с рейтингом)

struct ClassmatesScreen: View {
    @Environment(AppStore.self) private var store
    @State private var list: [Classmate] = []
    @State private var query = ""

    private var filtered: [Classmate] {
        let l = list.sorted { $0.name < $1.name }
        return query.isEmpty ? l : l.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        FeaturePage(title: "Одноклассники", load: {
            list = try await MeshAPI.shared.classmates(classUid: store.student.classUid)
        }) {
            Section {
                ForEach(filtered) { m in
                    let me = m.isSame(firstName: store.student.firstName, lastName: store.student.lastName)
                    HStack(spacing: 12) {
                        AvatarView(url: me ? store.student.avatarURL : nil, initials: m.initials, size: 36)
                        Text(m.name)
                        Spacer()
                        if m.isBirthdayToday == true { Image(systemName: "birthday.cake").foregroundStyle(.tint) }
                        if me { Text("Вы").foregroundStyle(.secondary) }
                    }
                }
            } header: {
                Text("\(store.student.className) · \(ruPlural(list.count, "ученик", "ученика", "учеников"))")
            }
        }
        .searchable(text: $query, prompt: "Поиск")
    }
}
