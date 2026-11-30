import SwiftUI

// Компоненты M3 Expressive + Liquid Glass. Порт ui/components (DockComponents, M3ConnectedButtonGroup,
// ExpressiveMarkPlaque, ExpressiveEmptyState…).

// MARK: - Surfaces

/// Карточная поверхность. Раньше здесь было стекло на каждой карточке — это и тормозило
/// (каждая карточка заново размывала фон). Теперь сплошная тональная заливка с лёгким тоном
/// и тонкой обводкой; настоящее стекло осталось только у навигации (док, кнопки шапки, всплывашки).
struct MeshSurface<S: Shape>: ViewModifier {
    @Environment(\.mesh) private var c
    let tint: Color?
    let shape: S
    func body(content: Content) -> some View {
        content
            .background {
                shape.fill(c.surfaceContainerLow.opacity(0.78))
                    .overlay { if let tint { shape.fill(tint) } }
                    .overlay { shape.stroke(LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8) }
            }
    }
}

extension View {
    /// Поверхность карточки (имя оставлено прежним, чтобы не трогать экраны).
    func meshGlass<S: Shape>(_ tint: Color? = nil, in shape: S, interactive: Bool = false) -> some View {
        modifier(MeshSurface(tint: tint, shape: shape))
    }
}

/// Настоящее Liquid Glass — только для крупных одиночных элементов (шапки, герои, переключатели,
/// карточки-статистики, док). В длинных списках остаются сплошные `meshGlass`: стекло на каждой
/// строке заново размывает фон при прокрутке, отсюда и были тормоза.
extension View {
    func liquidGlass<S: Shape>(_ tint: Color? = nil, in shape: S, interactive: Bool = false) -> some View {
        glassEffect(interactive ? Glass.regular.tint(tint).interactive() : Glass.regular.tint(tint), in: shape)
    }
}

/// Фон приложения: статичный MeshGradient в цветах темы. Рисуется один раз и не двигается,
/// поэтому дешёвый, но даёт стеклу что преломлять.
struct MeshBackdrop: View {
    @Environment(\.mesh) private var c
    var body: some View {
        MeshGradient(width: 3, height: 3, points: [
            [0, 0], [0.5, 0], [1, 0],
            [0, 0.45], [0.6, 0.35], [1, 0.5],
            [0, 1], [0.5, 1], [1, 1],
        ], colors: [
            c.primary.opacity(0.85), c.primaryContainer.opacity(0.9), c.tertiaryContainer.opacity(0.9),
            c.primaryContainer.opacity(0.55), c.surface, c.tertiaryContainer.opacity(0.45),
            c.surface, c.primaryContainer.opacity(0.35), c.primary.opacity(0.4),
        ])
        .background(c.surface)
        .drawingGroup()
        .ignoresSafeArea()
    }
}

// MARK: - Cards

struct ExpressiveCard<Content: View>: View {
    var tint: Color?
    var shape: AnyShape = AnyShape(M3.card)
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .meshGlass(tint, in: shape)
    }
}

struct Pill: View {
    @Environment(\.mesh) private var c
    let text: String
    var background: Color?
    var foreground: Color?
    var icon: String?
    var body: some View {
        HStack(spacing: 6) {
            if let icon { Image(systemName: icon).font(.system(size: 13, weight: .bold)).symbolRenderingMode(.hierarchical) }
            Text(text).font(.meshLabel)
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .foregroundStyle(foreground ?? c.onSurface)
        .meshGlass((background ?? c.primary).opacity(background == nil ? 0.25 : 0.6), in: Capsule())
    }
}

/// Аватар: фото из avatarmanagement в форме «печенья», иначе инициалы.
struct AvatarView: View {
    @Environment(\.mesh) private var c
    let url: URL?
    let initials: String
    var size: CGFloat = 44
    var body: some View {
        ZStack {
            Circle().fill(c.primaryContainer)
            Text(initials).font(.system(size: size * 0.36, weight: .bold, design: .rounded)).foregroundStyle(c.onPrimaryContainer)
            if let url {
                AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { Color.clear }
                    .frame(width: size, height: size).clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 1))
    }
}

/// Плашка оценки (ExpressiveMarkPlaque.kt): цвет по значению, «*» для заменённых точек, вес снизу.
struct MarkPlaque: View {
    @Environment(\.mesh) private var c
    let value: String
    var weight: Double? = nil
    var size: CGFloat = 44
    var color: Color {
        switch markNumeric(value).map({ Int($0.rounded()) }) {
        case 5: Color(red: 0.30, green: 0.69, blue: 0.31)
        case 4: Color(red: 0.25, green: 0.55, blue: 0.95)
        case 3: Color(red: 0.98, green: 0.65, blue: 0.15)
        case 2, 1: Color(red: 0.90, green: 0.27, blue: 0.27)
        default: c.outline
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            Text(value).font(.system(size: size * 0.45, weight: .heavy, design: .rounded))
            if let weight, weight != 1 {
                Text("×\(weight.formatted(.number.precision(.fractionLength(0...1))))").font(.system(size: size * 0.22, weight: .bold))
            }
        }
        .foregroundStyle(.white)
        .frame(minWidth: size, minHeight: size)
        .padding(.horizontal, value.count > 2 ? 6 : 0)
        .background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
    }
}

// MARK: - Connected button group (M3ConnectedButtonGroup.kt) на стекле

struct ConnectedButtonGroup<T: Hashable>: View {
    @Environment(\.mesh) private var c
    let options: [T]
    @Binding var selection: T
    let label: (T) -> String
    var icon: ((T) -> String?)? = nil
    @Namespace private var ns
    var body: some View {
        GlassEffectContainer(spacing: 4) {
            HStack(spacing: 2) {
                ForEach(options, id: \.self) { opt in
                    let on = opt == selection
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { selection = opt }
                    } label: {
                        HStack(spacing: 6) {
                            if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                            else if let i = icon?(opt) { Image(systemName: i).font(.system(size: 13, weight: .semibold)) }
                            Text(label(opt)).font(.meshLabel).lineLimit(1).fixedSize()
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .foregroundStyle(on ? c.onPrimaryContainer : c.onSurfaceVariant)
                        .background {
                            if on { Capsule().fill(c.primaryContainer.opacity(0.9)).matchedGeometryEffect(id: "sel", in: ns) }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .liquidGlass(in: Capsule(), interactive: true)
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

// MARK: - Top bar & dock with Liquid Glass

struct MeshTopBar: View {
    @Environment(\.mesh) private var c
    let title: String
    let initials: String
    var avatarURL: URL?
    var onMenu: () -> Void
    var onAvatar: () -> Void
    var body: some View {
        HStack {
            Button(action: onMenu) {
                Image(systemName: "line.3.horizontal.decrease").font(.system(size: 18, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            Spacer()
            Text(title).font(.meshTitle).foregroundStyle(c.onSurface).contentTransition(.opacity)
                .padding(.horizontal, 18).padding(.vertical, 10)
                .liquidGlass(in: Capsule())
            Spacer()
            Button(action: onAvatar) { AvatarView(url: avatarURL, initials: initials, size: 46) }
                .buttonStyle(.plain)
        }
        .tint(c.onSurface)
        .padding(.horizontal, 16).padding(.vertical, 6)
    }
}

enum MainTab: String, CaseIterable, Identifiable {
    case home, schedule, homework, marks
    var id: String { rawValue }
    var title: String {
        switch self { case .home: "Главная"; case .schedule: "Расписание"; case .homework: "Задания"; case .marks: "Оценки" }
    }
    var icon: String {
        switch self {
        case .home: "house.fill"
        case .schedule: "calendar.day.timeline.left"
        case .homework: "checklist"
        case .marks: "chart.bar.xaxis.ascending"
        }
    }
}

/// Плавающий док (DockComponents.kt) на Liquid Glass: активная вкладка — стеклянная капсула с подписью.
struct GlassDock: View {
    @Environment(\.mesh) private var c
    @Binding var selection: MainTab
    @Namespace private var ns
    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(MainTab.allCases) { tab in
                    let on = tab == selection
                    Button {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.72)) { selection = tab }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: tab.icon).font(.system(size: 19, weight: .semibold))
                                .symbolRenderingMode(.hierarchical)
                                .symbolEffect(.bounce, value: on)
                            if on { Text(tab.title).font(.meshLabel).fixedSize() }
                        }
                        .foregroundStyle(on ? c.onPrimaryContainer : c.onSurfaceVariant)
                        .padding(.horizontal, on ? 18 : 14).frame(height: 52)
                        .background {
                            if on {
                                Capsule().fill(c.primaryContainer.opacity(0.85))
                                    .matchedGeometryEffect(id: "tab", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
            .glassEffect(.regular.interactive(), in: Capsule())
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

// MARK: - States

struct EmptyStateView: View {
    @Environment(\.mesh) private var c
    let icon: String
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 40, weight: .semibold)).foregroundStyle(c.primary)
                .symbolRenderingMode(.hierarchical)
                .frame(width: 88, height: 88).meshGlass(c.primaryContainer.opacity(0.5), in: Circle())
            Text(title).font(.meshTitleSmall).foregroundStyle(c.onSurface)
            if let subtitle { Text(subtitle).font(.meshCaption).foregroundStyle(c.onSurfaceVariant).multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 40)
    }
}

struct SectionHeader<Trailing: View>: View {
    @Environment(\.mesh) private var c
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.meshHeadline).foregroundStyle(c.onSurface)
                if let subtitle { Text(subtitle).font(.meshCaption).foregroundStyle(c.onSurfaceVariant) }
            }
            Spacer()
            trailing
        }
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) { self.init(title: title, subtitle: subtitle) { EmptyView() } }
}
