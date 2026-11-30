import SwiftUI

@main
struct MeshExpressiveApp: App {
    @State private var store = AppStore()
    @Environment(\.scenePhase) private var phase
    init() { MarksNotifier.register() }
    var body: some Scene {
        WindowGroup { RootView().environment(store) }
            .onChange(of: phase) {
                if phase == .background { MarksNotifier.schedule() }
                if phase == .active { Task { await WidgetSync.updateLiveActivity() } }
            }
    }
}

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var systemScheme
    @AppStorage("accent") private var accent = AccentPalette.violet.rawValue
    @AppStorage("appearance") private var appearance = 0
    @State private var tab: MainTab = .home
    @State private var showMenu = false

    private var isDark: Bool { appearance == 0 ? systemScheme == .dark : appearance == 2 }
    private var scheme: MeshScheme { MeshScheme.make(hue: (AccentPalette(rawValue: accent) ?? .violet).hue, dark: isDark) }

    var body: some View {
        @Bindable var store = store
        ZStack(alignment: .bottom) {
            MeshBackdrop()
            VStack(spacing: 0) {
                MeshTopBar(title: tab == .home ? "Дневник МЭШ" : tab.title, initials: store.student.initials, avatarURL: store.student.avatarURL,
                           onMenu: { showMenu = true }, onAvatar: { showMenu = true })
                Group {
                    switch tab {
                    case .home: DashboardScreen()
                    case .schedule: ScheduleScreen()
                    case .homework: HomeworkScreen()
                    case .marks: MarksScreen()
                    }
                }
                .frame(maxHeight: .infinity)
                .transition(.opacity)
            }
            GlassDock(selection: $tab).padding(.bottom, 8)
        }
        .environment(\.mesh, scheme)
        .preferredColorScheme(appearance == 0 ? nil : (appearance == 2 ? .dark : .light))
        .tint(scheme.primary)
        .sheet(isPresented: $showMenu) { MenuSheet().environment(\.mesh, scheme) }
        .alert("Ошибка", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(store.error ?? "") }
        .task { await store.refreshAll() }
    }
}
