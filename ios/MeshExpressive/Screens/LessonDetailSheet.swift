import SwiftUI
import PhotosUI

// Порт ui/components/LessonDetailBottomSheet.kt: тема, кабинет, учитель, ДЗ, материалы/тесты,
// прикрепление фото работы (галерея). Генератор «битого» JPEG не портирован.

struct LessonDetailSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.mesh) private var c
    let lesson: EventItem
    @State private var detail: LessonDetail?
    @State private var openTest: (title: String, url: URL)?
    @State private var photo: PhotosPickerItem?
    @State private var status: String?
    @State private var uploading = false
    @State private var uploaded = false

    /// ID записи ДЗ ученика: из деталей урока, иначе из списка ДЗ на этот день по предмету.
    private var homeworkEntryId: Int64? {
        if let id = detail?.lessonHomeworks?.compactMap(\.homeworkEntryStudentId).first { return id }
        let day = String((lesson.startAt ?? "").prefix(10))
        return store.homeworks.first { ($0.date ?? "").hasPrefix(day) && ($0.subjectId == lesson.subjectId || $0.subjectName == lesson.subjectName) }?
            .homeworkEntryStudentId
    }
    @State private var resolved: [String: LessonDetail.Material] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(lesson.subjectName ?? "Урок").font(.meshHeadline).foregroundStyle(c.onSurface)
                HStack {
                    Pill(text: "\(MeshDate.time(lesson.startAt)) – \(MeshDate.time(lesson.finishAt))", icon: "clock")
                    if let r = lesson.roomNumber { Pill(text: "Каб. \(r)", icon: "door.left.hand.open") }
                }
                if let t = (lesson.teacher ?? detail?.teacher)?.fullName, !t.isEmpty { row("person.fill", "Учитель", t) }
                if let theme = detail?.details?.lessonTopic ?? lesson.lessonTheme, !theme.isEmpty { row("text.book.closed.fill", "Тема", theme) }
                ForEach(lesson.marks ?? [], id: \.self) { m in
                    HStack(spacing: 12) {
                        MarkPlaque(value: m.value ?? "?", weight: m.weight)
                        VStack(alignment: .leading) {
                            Text("Оценка").font(.meshLabel)
                            if let cm = m.comment, !cm.isEmpty { Text(cm).font(.meshCaption).foregroundStyle(c.onSurfaceVariant) }
                        }
                    }
                }
                if let hws = detail?.lessonHomeworks, !hws.isEmpty {
                    ForEach(hws, id: \.self) { h in row("list.bullet.clipboard.fill", "Домашнее задание", h.homework ?? "") }
                } else if let hw = lesson.homework?.descriptions, !hw.isEmpty {
                    row("list.bullet.clipboard.fill", "Домашнее задание", hw.joined(separator: "\n"))
                }
                let materials = (detail?.details?.additionalMaterials ?? []) + (detail?.lessonHomeworks ?? []).flatMap { $0.additionalMaterials ?? [] }
                if !materials.isEmpty {
                    Text("Материалы и тесты").font(.meshTitleSmall).padding(.top, 6)
                    ForEach(materials, id: \.self) { m in materialRow(m) }
                }
                if let hwId = homeworkEntryId {
                    PhotosPicker(selection: $photo, matching: .images) {
                        HStack(spacing: 12) {
                            Group {
                                if uploading { ProgressView() }
                                else { Image(systemName: uploaded ? "checkmark" : "photo.badge.plus").font(.system(size: 18, weight: .semibold)) }
                            }
                            .frame(width: 40, height: 40).meshGlass(c.primaryContainer.opacity(0.8), in: M3.badge).foregroundStyle(c.onPrimaryContainer)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Прикрепить фото работы").font(.meshTitleSmall).foregroundStyle(c.onSurface)
                                Text(status ?? "Выбрать из галереи").font(.meshCaption).foregroundStyle(c.onSurfaceVariant)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(c.onSurfaceVariant)
                        }
                        .padding(12).meshGlass(c.surfaceContainerHighest.opacity(0.35), in: M3.sheetCard)
                    }
                    .buttonStyle(.plain)
                    .disabled(uploading)
                    .onChange(of: photo) { if photo != nil { Task { await upload(hwId) } } }
                }
            }
            .padding(24)
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.regularMaterial)
        .presentationCornerRadius(32)
        .task { await loadDetail() }
        .fullScreenCover(isPresented: Binding(get: { openTest != nil }, set: { if !$0 { openTest = nil } })) {
            if let t = openTest { TestWebView(title: t.title, url: t.url) }
        }
    }

    private func row(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundStyle(c.primary).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.meshCaption).foregroundStyle(c.onSurfaceVariant)
                Text(LocalizedStringKey(value)).font(.meshBody).foregroundStyle(c.onSurface).textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
        .padding(14).meshGlass(c.surfaceContainerHighest.opacity(0.35), in: M3.sheetCard)
    }

    private func materialRow(_ raw: LessonDetail.Material) -> some View {
        let m = raw.uuid.flatMap { resolved[$0] } ?? raw
        let urls = (m.urls ?? []) + (raw.urls ?? [])
        let link = ["launch", "player", "view"].lazy.compactMap { t in urls.first { $0.type == t }?.url }.first ?? urls.first?.url
        let url = MeshAPI.launchURL(rawLink: link, uuid: raw.uuid)
        let isTest = (m.type ?? "").contains("test") || (m.actionName ?? "").localizedCaseInsensitiveContains("выполн")
        return Button {
            guard let url else { return }
            openTest = (m.title ?? "Материал", url)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isTest ? "checklist" : "doc.richtext").font(.system(size: 18, weight: .semibold))
                    .frame(width: 40, height: 40).meshGlass(c.primaryContainer.opacity(0.8), in: M3.badge).foregroundStyle(c.onPrimaryContainer)
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.title ?? "Материал").font(.meshTitleSmall).foregroundStyle(c.onSurface).multilineTextAlignment(.leading)
                    Text(m.typeName ?? m.actionName ?? "").font(.meshCaption).foregroundStyle(c.onSurfaceVariant)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(c.onSurfaceVariant)
            }
            .padding(12).meshGlass(c.surfaceContainerHighest.opacity(0.35), in: M3.sheetCard)
        }
        .buttonStyle(.plain)
        .disabled(url == nil)
    }

    private func loadDetail() async {
        guard !store.isDemo, lesson.source == "PLAN", let id = lesson.id else { return }
        detail = try? await MeshAPI.shared.lessonDetails(lessonId: id, studentId: store.student.studentId, personGuid: store.student.personGuid)
        // Как в Android: названия и ссылки материалов по uuid.
        var items: [[String: Any]] = (detail?.details?.additionalMaterials ?? []).compactMap { m in
            m.uuid.map { ["uuid": $0, "selected_mode": m.selectedMode ?? "learn", "purpose": "for_lesson"] }
        }
        for h in detail?.lessonHomeworks ?? [] {
            for m in h.additionalMaterials ?? [] {
                guard let u = m.uuid else { continue }
                var item: [String: Any] = ["uuid": u, "selected_mode": m.selectedMode ?? "execute", "purpose": "for_home"]
                if let id = h.homeworkEntryStudentId { item["homework_entry_student_id"] = id }
                items.append(item)
            }
        }
        if !items.isEmpty, let r = try? await MeshAPI.shared.additionalMaterials(items) { resolved = r }
    }

    private func upload(_ hwId: Int64) async {
        defer { photo = nil; uploading = false } // сброс, чтобы можно было выбрать ещё одно фото
        guard let photo, let data = try? await photo.loadTransferable(type: Data.self) else {
            status = "Не удалось прочитать фото"; return
        }
        uploading = true
        // Сжимаем до ~2000 px по длинной стороне: оригиналы с камеры сервер может отклонить по размеру.
        var image = UIImage(data: data)
        if let img = image, max(img.size.width, img.size.height) > 2000 {
            let k = 2000 / max(img.size.width, img.size.height)
            image = UIGraphicsImageRenderer(size: CGSize(width: img.size.width * k, height: img.size.height * k)).image { _ in
                img.draw(in: CGRect(origin: .zero, size: CGSize(width: img.size.width * k, height: img.size.height * k)))
            }
        }
        let jpeg = image?.jpegData(compressionQuality: 0.85) ?? data
        status = "Загрузка…"
        do {
            try await MeshAPI.shared.uploadHomeworkAttachment(hwId, fileName: "photo_\(Int(Date().timeIntervalSince1970)).jpg",
                                                              mime: "image/jpeg", data: jpeg)
            status = "Фото прикреплено"; uploaded = true
        } catch { status = error.localizedDescription; uploaded = false }
    }
}
