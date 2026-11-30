import SwiftUI

// Боковое меню + настройки оформления (порт части SettingsScreen.kt / AppearanceCustomizationSheets.kt).

struct MenuSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.mesh) private var c
    @Environment(\.dismiss) private var dismiss
    @AppStorage("accent") private var accent = AccentPalette.violet.rawValue
    @AppStorage("appearance") private var appearance = 0 // 0 системная, 1 светлая, 2 тёмная
    @AppStorage("notifyMarks") private var notifyMarks = true
    @AppStorage("liveActivity") private var liveActivity = true


    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        AvatarView(url: store.student.avatarURL, initials: store.student.initials, size: 56)
                        VStack(alignment: .leading) {
                            Text("\(store.student.lastName) \(store.student.firstName)").font(.meshTitleSmall)
                            Text("\(store.student.className) • \(store.student.schoolName)").font(.meshCaption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Оформление") {
                    Picker("Тема", selection: $appearance) {
                        Text("Системная").tag(0); Text("Светлая").tag(1); Text("Тёмная").tag(2)
                    }
                    .pickerStyle(.segmented)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(AccentPalette.allCases) { p in
                                let s = MeshScheme.make(hue: p.hue, dark: true)
                                Button { withAnimation { accent = p.rawValue } } label: {
                                    Circle().fill(s.primary).frame(width: 44, height: 44)
                                        .overlay { if accent == p.rawValue { Image(systemName: "checkmark").font(.headline).foregroundStyle(s.onPrimary) } }
                                }
                                .buttonStyle(.plain).accessibilityLabel(p.title)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section {
                    Toggle(isOn: $notifyMarks) { Label("Уведомления о новых оценках", systemImage: "bell.badge") }
                    Toggle(isOn: $liveActivity) { Label("Урок на экране блокировки", systemImage: "platter.filled.top.iphone") }
                        .onChange(of: liveActivity) { Task { await WidgetSync.updateLiveActivity() } }
                } header: { Text("Уведомления") } footer: {
                    Text("Оценки проверяются в фоне, когда это разрешает iOS. Виджеты «Урок» и «Средний балл» добавляются с экрана «Домой».")
                }
                Section("Разделы") {
                    NavigationLink { RatingScreen() } label: { Label("Рейтинг", systemImage: "trophy.fill") }
                    NavigationLink { GiftsScreen() } label: { Label("Награды и задания", systemImage: "star.circle.fill") }
                    NavigationLink { PortfolioScreen() } label: { Label("Портфолио и ГИА", systemImage: "medal.fill") }
                    NavigationLink { ClassmatesScreen() } label: { Label("Одноклассники", systemImage: "person.3.fill") }
                    NavigationLink { AttendanceScreen() } label: { Label("Посещения", systemImage: "door.left.hand.open") }
                    NavigationLink { MealsScreen() } label: { Label("Питание", systemImage: "fork.knife") }
                }
                .foregroundStyle(.primary)
                Section {
                    if store.isDemo {
                        Button("Войти через mos.ru") { dismiss(); Task { await store.login() } }
                    } else {
                        Button("Выйти", role: .destructive) { store.logout(); dismiss() }
                    }
                }
            }
            .navigationTitle("Меню").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово", systemImage: "checkmark") { dismiss() } } }
        }
        .presentationDetents([.large])
    }
}
