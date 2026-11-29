import SwiftUI

/// Цветовая схема Material 3 Expressive. Порт ui/theme (Color.kt, AccentPalettes.kt, HctColorEngine.kt).
/// Тона строятся из одного seed-оттенка — упрощённая замена HCT, визуально совпадает с M3 tonal palettes.
struct MeshScheme: Equatable {
    var primary, onPrimary, primaryContainer, onPrimaryContainer: Color
    var secondaryContainer, onSecondaryContainer: Color
    var tertiaryContainer, onTertiaryContainer: Color
    var surface, surfaceContainerLow, surfaceContainer, surfaceContainerHigh, surfaceContainerHighest: Color
    var onSurface, onSurfaceVariant, outline: Color
    var success, onSuccessContainer, successContainer: Color

    static func make(hue: Double, chroma: Double = 0.45, dark: Bool) -> MeshScheme {
        func tone(_ t: Double, _ c: Double = chroma, h: Double = hue) -> Color {
            // t: 0…100 (тон M3). Насыщенность падает к краям, как в HCT.
            let l = t / 100
            let s = c * (1 - pow(abs(2 * l - 1), 3))
            return Color(hue: h, saturation: min(1, s * 1.15), brightness: min(1, l * (1 + s * 0.35)))
                .opacity(1)
        }
        let n: (Double) -> Color = { tone($0, 0.06) }          // нейтральная палитра
        let nv: (Double) -> Color = { tone($0, 0.12) }         // нейтрально-вариантная
        let tert = (hue + 0.12).truncatingRemainder(dividingBy: 1)
        if dark {
            return MeshScheme(
                primary: tone(80), onPrimary: tone(20), primaryContainer: tone(30), onPrimaryContainer: tone(90),
                secondaryContainer: tone(30, 0.2), onSecondaryContainer: tone(90, 0.2),
                tertiaryContainer: tone(30, 0.35, h: tert), onTertiaryContainer: tone(90, 0.35, h: tert),
                surface: n(6), surfaceContainerLow: n(10), surfaceContainer: n(12), surfaceContainerHigh: n(17),
                surfaceContainerHighest: n(22), onSurface: n(90), onSurfaceVariant: nv(80), outline: nv(60),
                success: Color(red: 0.49, green: 0.85, blue: 0.51), onSuccessContainer: Color(red: 0.6, green: 0.95, blue: 0.6),
                successContainer: Color(red: 0.07, green: 0.30, blue: 0.13))
        }
        return MeshScheme(
            primary: tone(40), onPrimary: .white, primaryContainer: tone(90), onPrimaryContainer: tone(10),
            secondaryContainer: tone(90, 0.2), onSecondaryContainer: tone(10, 0.2),
            tertiaryContainer: tone(90, 0.35, h: tert), onTertiaryContainer: tone(10, 0.35, h: tert),
            surface: n(98), surfaceContainerLow: n(96), surfaceContainer: n(94), surfaceContainerHigh: n(92),
            surfaceContainerHighest: n(90), onSurface: n(10), onSurfaceVariant: nv(30), outline: nv(50),
            success: Color(red: 0.18, green: 0.49, blue: 0.20), onSuccessContainer: Color(red: 0.0, green: 0.22, blue: 0.05),
            successContainer: Color(red: 0.75, green: 0.94, blue: 0.75))
    }
}

/// Акцентные палитры, как в «Оформлении» Android-версии.
enum AccentPalette: String, CaseIterable, Identifiable {
    case violet, amber, green, blue, pink, teal, red
    var id: String { rawValue }
    var hue: Double {
        switch self {
        case .violet: 0.74
        case .amber: 0.09
        case .green: 0.33
        case .blue: 0.6
        case .pink: 0.93
        case .teal: 0.5
        case .red: 0.01
        }
    }
    var title: String {
        switch self {
        case .violet: "Фиолетовый"
        case .amber: "Янтарный"
        case .green: "Зелёный"
        case .blue: "Синий"
        case .pink: "Розовый"
        case .teal: "Бирюзовый"
        case .red: "Красный"
        }
    }
}

private struct SchemeKey: EnvironmentKey { static let defaultValue = MeshScheme.make(hue: 0.74, dark: true) }
extension EnvironmentValues {
    var mesh: MeshScheme {
        get { self[SchemeKey.self] }
        set { self[SchemeKey.self] = newValue }
    }
}

// MARK: - Shapes (ui/theme/M3Shapes.kt)

enum M3 {
    static let card = RoundedRectangle(cornerRadius: 28, style: .continuous)
    static let hero = UnevenRoundedRectangle(topLeadingRadius: 32, bottomLeadingRadius: 32, bottomTrailingRadius: 48,
                                             topTrailingRadius: 32, style: .continuous)
    static let sheetCard = RoundedRectangle(cornerRadius: 20, style: .continuous)
    static let inner = RoundedRectangle(cornerRadius: 16, style: .continuous)
    static let badge = RoundedRectangle(cornerRadius: 12, style: .continuous)
}

/// «Печенье» M3 Expressive (аватар в шапке).
struct CookieShape: Shape {
    var lobes = 9
    var depth: CGFloat = 0.08
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        var p = Path()
        let steps = 180
        for i in 0...steps {
            let a = Double(i) / Double(steps) * 2 * .pi
            let rr = r * (1 - depth + depth * CGFloat(cos(Double(lobes) * a)))
            let pt = CGPoint(x: c.x + rr * CGFloat(cos(a - .pi / 2)), y: c.y + rr * CGFloat(sin(a - .pi / 2)))
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath()
        return p
    }
}

// MARK: - Typography

extension Font {
    static let meshDisplay = Font.system(size: 34, weight: .bold, design: .rounded)
    static let meshHeadline = Font.system(size: 28, weight: .bold, design: .rounded)
    static let meshTitle = Font.system(size: 20, weight: .bold, design: .rounded)
    static let meshTitleSmall = Font.system(size: 16, weight: .semibold, design: .rounded)
    static let meshBody = Font.system(size: 16, weight: .regular, design: .rounded)
    static let meshLabel = Font.system(size: 14, weight: .semibold, design: .rounded)
    static let meshCaption = Font.system(size: 13, weight: .regular, design: .rounded)
}

// MARK: - Subject style (иконка + цвет предмета)

struct SubjectStyle {
    let icon: String
    let color: Color

    static func of(_ name: String?) -> SubjectStyle {
        let n = (name ?? "").lowercased()
        let table: [([String], String)] = [
            (["вероятн", "статист"], "chart.bar.fill"),
            (["алгебр", "математ"], "function"),
            (["геометр"], "triangle.fill"),
            (["физическ", "физкульт"], "figure.run"),
            (["физик"], "atom"),
            (["хими"], "flask.fill"),
            (["биолог"], "leaf.fill"),
            (["русск"], "character.book.closed.fill"),
            (["литерат", "чтени"], "book.fill"),
            (["англ", "иностр", "немец", "франц", "english"], "globe"),
            (["истор"], "building.columns.fill"),
            (["обществ", "право"], "person.2.fill"),
            (["географ"], "globe.europe.africa.fill"),
            (["информат", "программ"], "laptopcomputer"),
            (["музык"], "music.note"),
            (["изобраз", "изо", "искусств"], "paintpalette.fill"),
            (["обж", "обзр", "безопасн"], "cross.case.fill"),
            (["технолог", "труд"], "hammer.fill"),
            (["разговор"], "bubble.left.and.bubble.right.fill"),
            (["проект"], "lightbulb.fill"),
        ]
        let icon = table.first { keys, _ in keys.contains { n.contains($0) } }?.1 ?? "book.closed.fill"
        // Стабильный оттенок по названию (без зависимости от hashValue, который меняется между запусками).
        let seed = n.unicodeScalars.reduce(UInt32(5381)) { ($0 &* 33) &+ $1.value }
        let hue = Double(seed % 360) / 360
        return SubjectStyle(icon: icon, color: Color(hue: hue, saturation: 0.55, brightness: 0.9))
    }
}

/// Значок предмета на стекле с оттенком предмета.
struct SubjectBadge: View {
    let name: String?
    var size: CGFloat = 44
    var body: some View {
        let s = SubjectStyle.of(name)
        Image(systemName: s.icon)
            .font(.system(size: size * 0.42, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(s.color)
            .frame(width: size, height: size)
            .glassEffect(.regular.tint(s.color.opacity(0.25)), in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
    }
}

extension View {
    /// Мягкое появление карточек у краёв прокрутки.
    func meshScrollFade() -> some View {
        scrollTransition(.interactive, axis: .vertical) { content, phase in
            content
                .opacity(phase.isIdentity ? 1 : 0.55)
                .scaleEffect(phase.isIdentity ? 1 : 0.94)
                .blur(radius: phase.isIdentity ? 0 : 1.5)
        }
    }
}
