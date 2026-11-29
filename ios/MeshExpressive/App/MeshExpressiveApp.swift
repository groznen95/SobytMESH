import SwiftUI

@main
struct MeshExpressiveApp: App {
    @State private var store = AppStore()
    var body: some Scene {
        WindowGroup { RootView().environment(store) }
    }
}

struct RootView: View {
    @Environment(AppStore.self) private var store
    @AppStorage("accent") private var accent = AccentPalette.violet.rawValue
    @AppStorage("appearance") private var appearance = 0
    @State private var tab: MainTab = .home

    private var tint: Color { (AccentPalette(rawValue: accent) ?? .violet).color }

    var body: some View {
        @Bindable var store = store
        TabView(selection: $tab) {
            Tab(MainTab.home.title, systemImage: MainTab.home.icon, value: MainTab.home) {
                NavigationStack { DashboardScreen() }
            }
            Tab(MainTab.schedule.title, systemImage: MainTab.schedule.icon, value: MainTab.schedule) {
                NavigationStack { ScheduleScreen() }
            }
            Tab(MainTab.homework.title, systemImage: MainTab.homework.icon, value: MainTab.homework) {
                NavigationStack { HomeworkScreen() }
            }
            Tab(MainTab.marks.title, systemImage: MainTab.marks.icon, value: MainTab.marks) {
                NavigationStack { MarksScreen() }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tint(tint)
        .preferredColorScheme(appearance == 0 ? nil : (appearance == 2 ? .dark : .light))
        .alert("Ошибка", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(store.error ?? "") }
        .task { await store.refreshAll() }
    }
}
