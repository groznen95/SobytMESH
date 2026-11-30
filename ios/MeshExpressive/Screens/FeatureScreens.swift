import SwiftUI

// Дополнительные разделы из бокового меню. Порт AttendanceScreen.kt, MealsScreen.kt, RatingScreen.kt,
// GiftsScreen.kt, PortfolioScreen.kt (+ ГИА из ExamsScreen.kt).
// Не портировано намеренно: раскрытие анонимного рейтинга и «инспектор» ID одноклассников, отправка подарков, опросы об учителях.

/// Общая оболочка раздела: фон со стеклом, загрузка, ошибка, pull-to-refresh.
struct FeaturePage<Content: View>: View {
    let title: String
    let load: () async throws -> Void
    @ViewBuilder var content: Content
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        ZStack {
            MeshBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if loading { ProgressView().frame(maxWidth: .infinity).padding(40) }
                    else if let error { EmptyStateView(icon: "exclamationmark.triangle.fill", title: "Не удалось загрузить", subtitle: error) }
                    else { content }
                }
                .padding(16).padding(.bottom, 40)
            }
            .refreshable { await run() }
        }
        .navigationTitle(title)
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
    @Environment(\.mesh) private var c
    @State private var days: [VisitsResponse.Day] = []

    var body: some View {
        FeaturePage(title: "Посещения", load: {
            days = try await MeshAPI.shared.visits(personGuid: store.student.personGuid,
                                                   from: Date().addingTimeInterval(-30 * 86400), to: Date())
        }) {
            if days.isEmpty { EmptyStateView(icon: "door.left.hand.open", title: "Проходов нет", subtitle: "За последние 30 дней") }
            ForEach(days, id: \.self) { d in
                ExpressiveCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(dayTitle(d.date)).font(.meshTitleSmall)
                        ForEach(d.visits ?? [], id: \.self) { v in
                            HStack(spacing: 10) {
                                Label(time(v.in), systemImage: "arrow.right.to.line").foregroundStyle(c.success)
                                Label(time(v.out), systemImage: "arrow.left.to.line").foregroundStyle(c.primary)
                                Spacer()
                                if let dur = v.duration { Pill(text: dur, icon: "clock") }
                                if v.isIncomplete == true { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange) }
                            }
                            .font(.meshBody)
                        }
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
    @Environment(\.mesh) private var c
    @State private var orders: [OrdersResponse.Order] = []

    var body: some View {
        FeaturePage(title: "Питание", load: {
            try await store.loadMeals()
            orders = try await MeshAPI.shared.mealOrders(personGuid: store.student.personGuid,
                                                         from: Date().addingTimeInterval(-60 * 86400), to: Date())
        }) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Баланс карты").font(.meshBody).foregroundStyle(c.onPrimaryContainer.opacity(0.8))
                Text(store.mealsBalanceRub.map { $0.formatted(.currency(code: "RUB").locale(Locale(identifier: "ru_RU"))) } ?? "—")
                    .font(.meshDisplay).foregroundStyle(c.onPrimaryContainer)
            }
            .padding(24).frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlass(c.primary.opacity(0.35), in: M3.hero, interactive: true)
            SectionHeader(title: "Покупки", subtitle: "за 60 дней")
            if orders.isEmpty { EmptyStateView(icon: "fork.knife", title: "Покупок нет") }
            ForEach(orders) { o in
                ExpressiveCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(dayTitle(o.createdAt)).font(.meshTitleSmall)
                            Spacer()
                            Pill(text: rub(o.totalPrice ?? o.price), icon: "creditcard")
                        }
                        ForEach(o.items ?? [], id: \.self) { i in
                            let n = i.dish ?? i.complex
                            HStack { Text(n?.name ?? "Позиция").font(.meshBody); Spacer(); Text(rub(n?.price)).font(.meshCaption).foregroundStyle(c.onSurfaceVariant) }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Рейтинг (без раскрытия одноклассников)

struct RatingScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(\.mesh) private var c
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
            HStack(spacing: 12) {
                stat("Место в классе", "\(me?.rank?.rankPlace ?? short?.rankPlace ?? 0)", "из \(short?.studentsCount ?? rank.count)", "trophy.fill")
                if let p = short?.parallelRank, p > 0 {
                    stat("В параллели", "\(p)", "из \(short?.totalInParallel ?? 0)", "person.3.fill")
                }
            }
            ConnectedButtonGroup(options: Mode.allCases, selection: $mode, label: { $0.rawValue },
                                 icon: { $0 == .marks ? "chart.bar.fill" : "star.fill" })
                .frame(maxWidth: .infinity)
            if mode == .stars { starList } else { marksList }
        }
    }

    /// Рейтинг по звёздам: сервер отдаёт его с именами (фамилия — одной буквой), как в официальном приложении.
    @ViewBuilder private var starList: some View {
        SectionHeader(title: "Звёзды", subtitle: "Потрачено звёзд в магазине наград")
        if stars.isEmpty { EmptyStateView(icon: "star", title: "Рейтинг пуст") }
        ForEach(stars) { r in
            let m = r.asClassmate
            let mine = m.isSame(firstName: store.student.firstName, lastName: store.student.lastName)
            HStack(spacing: 14) {
                Text("\(r.rating ?? 0)").font(.system(size: 17, weight: .bold, design: .rounded))
                    .frame(width: 40, height: 40).meshGlass((mine ? c.primary : c.surfaceContainerHighest).opacity(0.5), in: Circle())
                Text(mine ? "\(m.name) (Вы)" : m.name).font(.meshTitleSmall)
                Spacer()
                Pill(text: "\(r.spentPoints ?? 0)", icon: "star.fill")
            }
            .padding(12)
            .meshGlass(mine ? c.primaryContainer.opacity(0.6) : nil, in: M3.sheetCard)
        }
    }

    /// Рейтинг успеваемости МЭШ анонимен: имена к нему не привязываем.
    @ViewBuilder private var marksList: some View {
            SectionHeader(title: "Класс", subtitle: "МЭШ показывает этот рейтинг анонимно")
            ForEach(rank) { r in
                let mine = r.personId == store.student.personGuid
                HStack(spacing: 14) {
                    Text("\(r.rank?.rankPlace ?? 0)").font(.system(size: 17, weight: .bold, design: .rounded))
                        .frame(width: 40, height: 40).meshGlass((mine ? c.primary : c.surfaceContainerHighest).opacity(0.5), in: Circle())
                    Text(mine ? "Вы" : "Ученик").font(.meshTitleSmall)
                    Spacer()
                    if let a = r.rank?.averageMarkFive { Pill(text: String(format: "%.2f", a)) }
                }
                .padding(12)
                .meshGlass(mine ? c.primaryContainer.opacity(0.6) : nil, in: M3.sheetCard)
            }
    }

    private func stat(_ t: String, _ v: String, _ sub: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text(t).font(.meshBody).foregroundStyle(c.onSurfaceVariant); Spacer(); Image(systemName: icon).foregroundStyle(c.primary) }
            Text(v).font(.system(size: 34, weight: .bold, design: .rounded))
            Text(sub).font(.meshCaption).foregroundStyle(c.onSurfaceVariant)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).meshGlass(in: M3.card)
    }
}

// MARK: - Награды и задания за звёзды

struct GiftsScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(\.mesh) private var c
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
                HStack(spacing: 16) {
                    Image(systemName: "star.circle.fill").font(.system(size: 48)).symbolRenderingMode(.multicolor)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(p.balance ?? 0) звёзд").font(.meshHeadline)
                        Text("Уровень \(p.level ?? 1)").font(.meshBody).foregroundStyle(c.onPrimaryContainer.opacity(0.8))
                        ProgressView(value: Double(p.points ?? 0), total: Double(max(p.nextLevelXp ?? 1, 1))).tint(c.primary)
                    }
                }
                .padding(22).frame(maxWidth: .infinity, alignment: .leading)
                .liquidGlass(c.primary.opacity(0.35), in: M3.hero, interactive: true)
            }
            SectionHeader(title: "Задания", subtitle: ruPlural(works.count, "доступно", "доступно", "доступно"))
            if works.isEmpty { EmptyStateView(icon: "sparkles", title: "Нет доступных заданий") }
            ForEach(works) { w in
                ExpressiveCard {
                    HStack(alignment: .top, spacing: 12) {
                        AsyncImage(url: w.imageUrl.flatMap(URL.init)) { $0.resizable().scaledToFill() } placeholder: {
                            Image(systemName: "puzzlepiece.fill").font(.title2).foregroundStyle(c.primary)
                        }
                        .frame(width: 52, height: 52).clipShape(M3.badge)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(w.displayTitle).font(.meshTitleSmall)
                            if let d = w.description, !d.isEmpty { Text(d).font(.meshCaption).foregroundStyle(c.onSurfaceVariant).lineLimit(3) }
                        }
                        Spacer()
                        Pill(text: "+\(w.points ?? 0)", icon: "star.fill")
                    }
                }
            }
            SectionHeader(title: "Полученные награды")
            if rewards.isEmpty { EmptyStateView(icon: "gift.fill", title: "Пока пусто") }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(rewards) { r in
                    VStack(spacing: 8) {
                        AsyncImage(url: r.imageUrl.flatMap(URL.init)) { $0.resizable().scaledToFit() } placeholder: {
                            Image(systemName: "gift.fill").font(.largeTitle).foregroundStyle(c.primary)
                        }
                        .frame(height: 90)
                        Text(r.name ?? "Награда").font(.meshLabel).multilineTextAlignment(.center)
                        if let f = r.from { Text("от \(f.firstName ?? "") \(f.lastName ?? "")").font(.meshCaption).foregroundStyle(c.onSurfaceVariant) }
                    }
                    .padding(14).frame(maxWidth: .infinity).meshGlass(in: M3.card)
                }
            }
        }
    }
}

// MARK: - Портфолио и ГИА

struct PortfolioScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(\.mesh) private var c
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
                EmptyStateView(icon: "medal.fill", title: "Портфолио пусто")
            }
            if !exams.isEmpty {
                SectionHeader(title: "Экзамены ГИА")
                ForEach(exams) { x in
                    ExpressiveCard {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(x.name ?? "Экзамен").font(.meshTitleSmall)
                                Text([x.formaGia, x.date].compactMap { $0 }.joined(separator: " • ")).font(.meshCaption).foregroundStyle(c.onSurfaceVariant)
                            }
                            Spacer()
                            if let m = x.normalizedMarkValue { MarkPlaque(value: m) }
                            if let p = x.primaryMarkValue { Pill(text: "\(p)/\(x.primaryMarkBasis ?? 0)") }
                        }
                    }
                }
            }
            if !rewards.isEmpty {
                SectionHeader(title: "Награды", subtitle: ruPlural(rewards.count, "запись", "записи", "записей"))
                ForEach(rewards) { r in item("rosette", r.name, [r.levelReward?.text, r.rewardType?.text, r.date]) }
            }
            if !events.isEmpty {
                SectionHeader(title: "Олимпиады и мероприятия")
                ForEach(events) { e in item("flag.checkered", e.name, [e.levelOlympiad?.text ?? e.levelEvent?.text, e.category?.text, e.startDate]) }
            }
        }
    }

    private func item(_ icon: String, _ title: String?, _ meta: [String?]) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(c.primary).symbolRenderingMode(.hierarchical)
                .frame(width: 44, height: 44).meshGlass(c.primaryContainer.opacity(0.5), in: M3.badge)
            VStack(alignment: .leading, spacing: 4) {
                Text(title ?? "").font(.meshTitleSmall)
                Text(meta.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " • ")).font(.meshCaption).foregroundStyle(c.onSurfaceVariant)
            }
            Spacer(minLength: 0)
        }
        .padding(14).meshGlass(in: M3.sheetCard)
    }
}

// MARK: - Одноклассники (только список класса, без ID и без связи с рейтингом)

struct ClassmatesScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(\.mesh) private var c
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
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(c.onSurfaceVariant)
                TextField("Поиск одноклассника", text: $query).textInputAutocapitalization(.words)
            }
            .padding(14).liquidGlass(in: Capsule(), interactive: true)
            SectionHeader(title: store.student.className.isEmpty ? "Класс" : store.student.className,
                          subtitle: ruPlural(list.count, "ученик", "ученика", "учеников"))
            ForEach(filtered) { m in
                let me = m.isSame(firstName: store.student.firstName, lastName: store.student.lastName)
                HStack(spacing: 14) {
                    AvatarView(url: me ? store.student.avatarURL : nil, initials: m.initials, size: 44)
                    Text(m.name).font(.meshTitleSmall)
                    Spacer()
                    if m.isBirthdayToday == true { Pill(text: "День рождения", background: c.tertiaryContainer, icon: "birthday.cake.fill") }
                    if me { Pill(text: "Вы") }
                }
                .padding(12)
                .meshGlass(me ? c.primaryContainer.opacity(0.6) : nil, in: M3.sheetCard)
            }
        }
    }
}
