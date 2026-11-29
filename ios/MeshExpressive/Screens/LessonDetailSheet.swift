import SwiftUI
import PhotosUI

// Порт ui/components/LessonDetailBottomSheet.kt: тема, кабинет, учитель, ДЗ, материалы и тесты,
// прикрепление фото работы. Генератор «битого» JPEG не портирован.

struct LessonDetailSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let lesson: EventItem
    @State private var detail: LessonDetail?
    @State private var resolved: [String: LessonDetail.Material] = [:]
    @State private var openTest: (title: String, url: URL)?
    @State private var photo: PhotosPickerItem?
    @State private var status: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Время", value: "\(MeshDate.time(lesson.startAt)) – \(MeshDate.time(lesson.finishAt))")
                    if let r = lesson.roomNumber { LabeledContent("Кабинет", value: r) }
                    if let t = (lesson.teacher ?? detail?.teacher)?.fullName, !t.isEmpty { LabeledContent("Учитель", value: t) }
                }
                if let theme = detail?.details?.lessonTopic ?? lesson.lessonTheme, !theme.isEmpty {
                    Section("Тема") { Text(theme).textSelection(.enabled) }
                }
                if let ms = lesson.marks, !ms.isEmpty {
                    Section("Оценки") {
                        ForEach(ms, id: \.self) { m in
                            HStack(spacing: 12) {
                                MarkPlaque(value: m.value ?? "?", weight: m.weight)
                                if let cm = m.comment, !cm.isEmpty { Text(cm).foregroundStyle(.secondary) }
                            }
                        }
                    }
                }
                let hwTexts = detail?.lessonHomeworks?.compactMap(\.homework) ?? lesson.homework?.descriptions ?? []
                if !hwTexts.filter({ !$0.isEmpty }).isEmpty {
                    Section("Домашнее задание") {
                        ForEach(hwTexts, id: \.self) { Text(LocalizedStringKey($0)).textSelection(.enabled) }
                    }
                }
                let materials = (detail?.details?.additionalMaterials ?? []) + (detail?.lessonHomeworks ?? []).flatMap { $0.additionalMaterials ?? [] }
                if !materials.isEmpty {
                    Section("Материалы и тесты") {
                        ForEach(materials, id: \.self) { materialRow($0) }
                    }
                }
                if let hwId = detail?.lessonHomeworks?.first?.homeworkEntryStudentId {
                    Section {
                        PhotosPicker(selection: $photo, matching: .images) {
                            Label("Прикрепить фото работы", systemImage: "photo.badge.plus")
                        }
                        .onChange(of: photo) { Task { await upload(hwId) } }
                    } footer: { if let status { Text(status) } }
                }
            }
            .navigationTitle(lesson.subjectName ?? "Урок").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .task { await loadDetail() }
        .fullScreenCover(isPresented: Binding(get: { openTest != nil }, set: { if !$0 { openTest = nil } })) {
            if let t = openTest { TestWebView(title: t.title, url: t.url) }
        }
    }

    private func materialRow(_ raw: LessonDetail.Material) -> some View {
        let m = raw.uuid.flatMap { resolved[$0] } ?? raw
        let urls = (m.urls ?? []) + (raw.urls ?? [])
        let link = ["launch", "player", "view"].lazy.compactMap { t in urls.first { $0.type == t }?.url }.first ?? urls.first?.url
        let url = MeshAPI.launchURL(rawLink: link, uuid: raw.uuid)
        let isTest = (m.type ?? "").contains("test") || (m.actionName ?? "").localizedCaseInsensitiveContains("выполн")
        return Button {
            if let url { openTest = (m.title ?? "Материал", url) }
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.title ?? "Материал").foregroundStyle(.primary)
                    if let t = m.typeName ?? m.actionName { Text(t).font(.subheadline).foregroundStyle(.secondary) }
                }
            } icon: {
                Image(systemName: isTest ? "checklist" : "doc.richtext")
            }
        }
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
        guard let photo, let data = try? await photo.loadTransferable(type: Data.self) else { return }
        let jpeg = UIImage(data: data)?.jpegData(compressionQuality: 0.85) ?? data
        status = "Загрузка…"
        do {
            try await MeshAPI.shared.uploadHomeworkAttachment(hwId, fileName: "photo_\(Int(Date().timeIntervalSince1970)).jpg",
                                                              mime: "image/jpeg", data: jpeg)
            status = "Фото прикреплено"
        } catch { status = error.localizedDescription }
    }
}
