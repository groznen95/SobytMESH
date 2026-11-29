import SwiftUI

// Нативные iOS-компоненты: системные шрифты и цвета, сгруппированные списки.
// Liquid Glass — только там, где его даёт система (таб-бар, навбар, кнопки .glass).

/// Аватар: фото из avatarmanagement, иначе инициалы на системном сером.
struct AvatarView: View {
    let url: URL?
    let initials: String
    var size: CGFloat = 44
    var body: some View {
        ZStack {
            Circle().fill(Color(.systemGray5))
            Text(initials).font(.system(size: size * 0.38, weight: .semibold)).foregroundStyle(.secondary)
            if let url {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    .frame(width: size, height: size).clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
    }
}

/// Отметка: цифра на скруглённой плашке системного цвета.
struct MarkPlaque: View {
    let value: String
    var weight: Double? = nil
    var size: CGFloat = 30
    var color: Color {
        switch markNumeric(value).map({ Int($0.rounded()) }) {
        case 5: .green
        case 4: .blue
        case 3: .orange
        case 2, 1: .red
        default: .gray
        }
    }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text(value).font(.system(size: size * 0.55, weight: .bold).monospacedDigit())
            if let weight, weight != 1 {
                Text("×\(Int(weight))").font(.system(size: size * 0.3, weight: .semibold))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 6)
        .frame(minWidth: size, minHeight: size)
        .background(color, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }
}

/// Строка урока в стиле «Календаря»: время слева, предмет и детали справа.
struct LessonRow: View {
    let lesson: EventItem
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(MeshDate.time(lesson.startAt)).font(.subheadline.weight(.semibold).monospacedDigit())
                Text(MeshDate.time(lesson.finishAt)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            .frame(width: 46, alignment: .trailing)
            Capsule().fill(Color.accentColor).frame(width: 3).padding(.vertical, 2)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(lesson.subjectName ?? lesson.title ?? "Урок").font(.body.weight(.semibold))
                        .strikethrough(lesson.cancelled == true)
                    if lesson.cancelled == true { Text("отменён").font(.caption).foregroundStyle(.red) }
                    if lesson.replaced == true { Text("замена").font(.caption).foregroundStyle(.orange) }
                }
                if let r = lesson.roomNumber ?? lesson.roomName, !r.isEmpty {
                    Text("Каб. \(r)").font(.subheadline).foregroundStyle(.secondary)
                }
                if let hw = lesson.homework?.descriptions?.filter({ !$0.isEmpty && $0 != "не задано" }), !hw.isEmpty {
                    Text(hw.joined(separator: "; ")).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                ForEach(lesson.marks ?? [], id: \.self) { m in MarkPlaque(value: m.value ?? "?", weight: m.weight, size: 26) }
            }
        }
        .padding(.vertical, 2)
    }
}

/// Кнопка профиля в навбаре (открывает меню). Добавляется ко всем вкладкам.
struct ProfileToolbar: ViewModifier {
    @Environment(AppStore.self) private var store
    @State private var showMenu = false
    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showMenu = true } label: {
                        AvatarView(url: store.student.avatarURL, initials: store.student.initials, size: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Профиль и настройки")
                }
            }
            .sheet(isPresented: $showMenu) { MenuSheet() }
    }
}

extension View {
    func profileToolbar() -> some View { modifier(ProfileToolbar()) }
}

enum MainTab: String, CaseIterable, Identifiable {
    case home, schedule, homework, marks
    var id: String { rawValue }
    var title: String {
        switch self { case .home: "Сегодня"; case .schedule: "Расписание"; case .homework: "Задания"; case .marks: "Оценки" }
    }
    var icon: String {
        switch self { case .home: "sun.max"; case .schedule: "calendar"; case .homework: "checklist"; case .marks: "chart.bar" }
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
        } description: {
            if let subtitle { Text(subtitle) }
        }
    }
}
