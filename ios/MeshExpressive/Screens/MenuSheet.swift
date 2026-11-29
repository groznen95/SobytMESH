import SwiftUI

// Профиль, разделы и настройки (порт части SettingsScreen.kt / AppearanceCustomizationSheets.kt).

struct MenuSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("accent") private var accent = AccentPalette.violet.rawValue
    @AppStorage("appearance") private var appearance = 0 // 0 системная, 1 светлая, 2 тёмная

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        AvatarView(url: store.student.avatarURL, initials: store.student.initials, size: 60)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(store.student.lastName) \(store.student.firstName)").font(.title3.weight(.semibold))
                            Text([store.student.className, store.student.schoolName].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("Разделы") {
                    NavigationLink { RatingScreen() } label: { Label("Рейтинг", systemImage: "trophy") }
                    NavigationLink { ClassmatesScreen() } label: { Label("Одноклассники", systemImage: "person.3") }
                    NavigationLink { GiftsScreen() } label: { Label("Награды", systemImage: "star") }
                    NavigationLink { PortfolioScreen() } label: { Label("Портфолио и ГИА", systemImage: "rosette") }
                    NavigationLink { AttendanceScreen() } label: { Label("Посещения", systemImage: "door.left.hand.open") }
                    NavigationLink { MealsScreen() } label: { Label("Питание", systemImage: "fork.knife") }
                }
                Section("Оформление") {
                    Picker("Тема", selection: $appearance) {
                        Text("Системная").tag(0); Text("Светлая").tag(1); Text("Тёмная").tag(2)
                    }
                    Picker("Акцент", selection: $accent) {
                        ForEach(AccentPalette.allCases) { p in
                            Label { Text(p.title) } icon: { Image(systemName: "circle.fill").foregroundStyle(p.color) }.tag(p.rawValue)
                        }
                    }
                    .pickerStyle(.navigationLink)
                }
                Section {
                    if store.isDemo {
                        Button("Войти через mos.ru") { dismiss(); Task { await store.login() } }
                    } else {
                        Button("Выйти", role: .destructive) { store.logout(); dismiss() }
                    }
                }
            }
            .navigationTitle("Профиль").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
    }
}
