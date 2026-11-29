import SwiftUI

/// Акцентный цвет (системные цвета iOS), выбирается в меню.
enum AccentPalette: String, CaseIterable, Identifiable {
    case violet, amber, green, blue, pink, teal, red
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .violet: .purple
        case .amber: .orange
        case .green: .green
        case .blue: .blue
        case .pink: .pink
        case .teal: .teal
        case .red: .red
        }
    }
    var title: String {
        switch self {
        case .violet: "Фиолетовый"
        case .amber: "Оранжевый"
        case .green: "Зелёный"
        case .blue: "Синий"
        case .pink: "Розовый"
        case .teal: "Бирюзовый"
        case .red: "Красный"
        }
    }
}
