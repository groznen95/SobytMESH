import SwiftUI
import WebKit

// Порт ui/components/TestExecutionWebViewDialog.kt + нативный просмотр заданий ЦДЗ.
// Тест открывается в WebView (там же отправляются ответы). Вкладка «Задания» показывает условия нативно:
// их достаёт JS из Android-версии без изменений (Resources/cdz_hook.js, Resources/cdz_extract.js).

// MARK: - Model

struct CdzTask: Identifiable, Hashable {
    struct Option: Hashable { let text: String; let imageTag: String }
    let id: Int
    let number: String
    let type: String
    let group: String
    let text: String
    let options: [Option]
    let matchLeftLabel: String
    let matchRightLabel: String
    let matchLeft: [Option]
    let matchRight: [Option]
    let imageTags: [String]
    let table: String

    init(_ d: [String: Any], index: Int) {
        func str(_ v: Any?) -> String { (v as? String) ?? (v as? NSNumber)?.stringValue ?? "" }
        func opts(_ v: Any?) -> [Option] {
            (v as? [Any] ?? []).map { o in
                if let d = o as? [String: Any] { return Option(text: str(d["text"]), imageTag: str(d["imageTag"])) }
                return Option(text: str(o), imageTag: "")
            }
        }
        id = index
        number = str(d["number"]).isEmpty ? "\(index + 1)" : str(d["number"])
        type = str(d["answerType"])
        group = str(d["groupTitle"])
        text = str(d["text"]).trimmingCharacters(in: .whitespacesAndNewlines)
        options = opts(d["options"])
        let m = d["matching"] as? [String: Any] ?? [:]
        matchLeftLabel = str(m["leftLabel"]).isEmpty ? "Левая часть" : str(m["leftLabel"])
        matchRightLabel = str(m["rightLabel"]).isEmpty ? "Правая часть" : str(m["rightLabel"])
        matchLeft = opts(m["left"]); matchRight = opts(m["right"])
        imageTags = (d["imageTags"] as? [Any] ?? []).map(str).filter { !$0.isEmpty }
        table = str((d["tableData"] as? [String: Any])?["markdown"])
    }

    var typeTitle: String {
        [
            "answer/single": "Один вариант", "answer/multiple": "Несколько вариантов",
            "answer/number": "Число", "answer/number/interval": "Числовой интервал", "answer/string": "Короткий ответ",
            "answer/string/multiple": "Несколько ответов", "answer/free": "Развёрнутый ответ", "answer/order": "Порядок",
            "answer/order/multiple": "Порядок по группам", "answer/groups": "По группам", "answer/match": "Сопоставление",
            "answer/match/timeline": "Хронология", "answer/table": "Таблица", "answer/grid": "Сетка",
            "answer/gap/match/text": "Пропуски из списка", "answer/gap/text/input": "Ввод в пропуски",
            "answer/inline/choice/single": "Выбор в тексте",
        ][type] ?? (type.isEmpty ? "Задание" : type)
    }

    static func letter(_ i: Int) -> String {
        let l = Array("АБВГДЕЖЗИКЛМНОПРСТУФХЦЧШЩЭЮЯ")
        return i < l.count ? String(l[i]) : "\(i + 1)"
    }

    /// Текст задания для копирования / отправки в ИИ.
    func plain(images: [String: String]) -> String {
        var s = "--- Задание \(number) [\(typeTitle)] ---"
        if !group.isEmpty { s += " (Блок: \(group))" }
        s += "\n"
        if !text.isEmpty { s += "Условие:\n\(text)\n" }
        if !table.isEmpty { s += "\(table)\n" }
        let imgs = imageTags.compactMap { t in images[t].map { "\(t): \($0)" } }
        if !imgs.isEmpty { s += "Изображения:\n" + imgs.joined(separator: "\n") + "\n" }
        if !options.isEmpty {
            s += "Варианты ответа:\n" + options.enumerated().map { "\(Self.letter($0.offset))) \($0.element.text)" }.joined(separator: "\n") + "\n"
        }
        if !matchLeft.isEmpty {
            s += "\(matchLeftLabel):\n" + matchLeft.enumerated().map { "\($0.offset + 1)) \($0.element.text)" }.joined(separator: "\n") + "\n"
            s += "\(matchRightLabel):\n" + matchRight.enumerated().map { "\(Self.letter($0.offset))) \($0.element.text)" }.joined(separator: "\n") + "\n"
        }
        return s
    }
}

struct CdzPayload {
    var title = ""
    var tasks: [CdzTask] = []
    var images: [String: String] = [:] // tag -> url
    var rawText = ""
    /// true — задания взяты из ответа сервера со всем тестом, false — только из видимой страницы.
    var wholeTest = false
    /// Страницы партнёрского теста, собранные по мере пролистывания (у таких тестов нет общего JSON).
    var pages: [String] = []

    func allText() -> String {
        var s = title.isEmpty ? "Задания ЦДЗ\n" : "Задания ЦДЗ: \(title)\n"
        s += tasks.map { "\n" + $0.plain(images: images) }.joined()
        if tasks.isEmpty {
            let list = pages.isEmpty ? [rawText] : pages
            s += list.enumerated().map { "\n--- Задание \($0.offset + 1) ---\n\($0.element)\n" }.joined()
        }
        return s
    }

    /// Запрос для нейросети: разобрать и решить по шагам.
    func aiPrompt() -> String {
        "Реши задания из домашней работы. Для каждого задания: кратко объясни ход решения по шагам и дай итоговый ответ " +
        "в формате «Задание N: ответ». Для заданий с вариантами укажи букву варианта.\n\n" + allText()
    }
}

// MARK: - Screen

struct TestWebView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mesh) private var c
    let title: String
    let url: URL
    enum Mode: String, CaseIterable { case test = "Тест", tasks = "Задания" }
    @State private var mode: Mode = .test
    @State private var controller = WebController()
    @State private var toast: String?

    var body: some View {
        NavigationStack {
            ZStack {
                WebViewRepresentable(url: url, controller: controller)
                    .ignoresSafeArea(edges: .bottom)
                    .opacity(mode == .test ? 1 : 0)
                if mode == .tasks {
                    MeshBackdrop()
                    CdzTasksList(controller: controller, toast: $toast)
                }
            }
            .safeAreaInset(edge: .top) {
                ConnectedButtonGroup(options: Mode.allCases, selection: $mode, label: { $0.rawValue },
                                     icon: { $0 == .test ? "safari" : "list.number" })
                    .padding(.vertical, 6)
            }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Обновить", systemImage: "arrow.clockwise") {
                        if mode == .test { controller.webView?.reload() } else { controller.extract(fallbackTitle: title) }
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(toast).font(.meshLabel).padding(.horizontal, 18).padding(.vertical, 12)
                        .glassEffect(.regular, in: Capsule()).padding(.bottom, 30)
                        .task { try? await Task.sleep(for: .seconds(2.5)); self.toast = nil }
                }
            }
            .overlay(alignment: .top) {
                if controller.progress < 1 && mode == .test { ProgressView(value: controller.progress).tint(c.primary) }
            }
            .onChange(of: mode) { if mode == .tasks { controller.extract(fallbackTitle: title) } }
            // Пока открыт тест, тихо собираем каждую новую страницу вопроса (для партнёрских тестов).
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(3))
                    if mode == .test && controller.progress >= 1 { controller.extract(fallbackTitle: title) }
                }
            }
        }
    }
}

struct CdzTasksList: View {
    @Environment(\.mesh) private var c
    let controller: WebController
    @Binding var toast: String?

    var body: some View {
        let p = controller.payload
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if controller.extracting && p == nil {
                    ProgressView("Достаю задания…").frame(maxWidth: .infinity).padding(40)
                } else if let p, !(p.tasks.isEmpty && p.rawText.isEmpty) {
                    actions(p)
                    ForEach(p.tasks) { t in CdzTaskCard(task: t, images: p.images) { copy(t.plain(images: p.images), "Задание \(t.number) скопировано") } }
                    if p.tasks.isEmpty {
                        ForEach(Array((p.pages.isEmpty ? [p.rawText] : p.pages).enumerated()), id: \.offset) { i, page in
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Задание \(i + 1)").font(.meshLabel).foregroundStyle(c.onSurfaceVariant)
                                Text(page).font(.meshBody).textSelection(.enabled)
                            }
                            .padding(18).frame(maxWidth: .infinity, alignment: .leading).meshGlass(in: M3.card)
                        }
                    }
                } else {
                    EmptyStateView(icon: "doc.text.magnifyingglass", title: controller.error ?? "Задания не найдены",
                                   subtitle: "Откройте тест на вкладке «Тест», дождитесь загрузки вопросов и вернитесь сюда")
                }
            }
            .padding(16).padding(.bottom, 40)
        }
    }

    private func actions(_ p: CdzPayload) -> some View {
        VStack(alignment: .leading, spacing: 10) {
        Label(p.wholeTest ? "Весь тест: \(ruPlural(p.tasks.count, "задание", "задания", "заданий"))"
                          : "Собрано \(ruPlural(max(p.pages.count, 1), "страница", "страницы", "страниц")) — пролистайте тест до конца на вкладке «Тест»",
              systemImage: p.wholeTest ? "checkmark.circle.fill" : "exclamationmark.circle")
            .font(.meshCaption).foregroundStyle(p.wholeTest ? c.success : .orange)
        HStack(spacing: 10) {
            Button { copy(p.aiPrompt(), "Весь тест скопирован: \(ruPlural(max(p.tasks.count, 1), "задание", "задания", "заданий"))") } label: {
                Label("Копировать всё", systemImage: "doc.on.doc").lineLimit(1).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            ShareLink(item: p.aiPrompt(), preview: SharePreview("Задания ЦДЗ для ИИ")) {
                Label("Решить с ИИ", systemImage: "sparkles").lineLimit(1).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent).tint(c.primary)
        }
        .controlSize(.large)
        }
    }

    private func copy(_ s: String, _ msg: String) {
        UIPasteboard.general.string = s
        toast = msg
    }
}

struct CdzTaskCard: View {
    @Environment(\.mesh) private var c
    let task: CdzTask
    let images: [String: String]
    var onCopy: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text(task.number).font(.system(size: 15, weight: .bold, design: .rounded))
                    .frame(width: 36, height: 36).meshGlass(c.primary.opacity(0.35), in: Circle())
                Pill(text: task.typeTitle)
                Spacer()
                Button(action: onCopy) { Image(systemName: "doc.on.doc").font(.system(size: 16, weight: .semibold)) }
                    .buttonStyle(.glass).buttonBorderShape(.circle)
            }
            if !task.group.isEmpty { Text(task.group).font(.meshCaption).foregroundStyle(c.onSurfaceVariant) }
            if !task.text.isEmpty {
                Text(task.text).font(.meshBody).foregroundStyle(c.onSurface).textSelection(.enabled)
            }
            ForEach(task.imageTags, id: \.self) { tag in image(tag) }
            if !task.table.isEmpty {
                Text(task.table).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                    .padding(12).meshGlass(c.surfaceContainerHighest.opacity(0.35), in: M3.inner)
            }
            ForEach(Array(task.options.enumerated()), id: \.offset) { i, o in optionRow(CdzTask.letter(i), o) }
            if !task.matchLeft.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    column(task.matchLeftLabel, task.matchLeft, numbered: true)
                    column(task.matchRightLabel, task.matchRight, numbered: false)
                }
            }
        }
        .padding(18)
        .meshGlass(in: M3.card)
    }

    private func optionRow(_ label: String, _ o: CdzTask.Option) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label).font(.meshLabel).frame(width: 28, height: 28).meshGlass(c.primaryContainer.opacity(0.6), in: Circle())
            VStack(alignment: .leading, spacing: 6) {
                if !o.text.isEmpty { Text(o.text).font(.meshBody).textSelection(.enabled) }
                if !o.imageTag.isEmpty { image(o.imageTag) }
            }
            Spacer(minLength: 0)
        }
        .padding(10).meshGlass(c.surfaceContainerHighest.opacity(0.3), in: M3.inner)
    }

    private func column(_ title: String, _ items: [CdzTask.Option], numbered: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.meshLabel).foregroundStyle(c.onSurfaceVariant)
            ForEach(Array(items.enumerated()), id: \.offset) { i, o in
                Text("\(numbered ? "\(i + 1)" : CdzTask.letter(i))) \(o.text)").font(.meshCaption).textSelection(.enabled)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .meshGlass(c.surfaceContainerHighest.opacity(0.3), in: M3.badge)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func image(_ tag: String) -> some View {
        if let s = images[tag], let url = URL(string: s) {
            AsyncImage(url: url) { img in img.resizable().scaledToFit() } placeholder: { ProgressView() }
                .frame(maxWidth: .infinity, maxHeight: 260)
                .clipShape(M3.inner)
                .contextMenu { Button("Скопировать ссылку", systemImage: "link") { UIPasteboard.general.string = s } }
        }
    }
}

// MARK: - WebView bridge

@Observable
final class WebController: NSObject, WKScriptMessageHandler {
    weak var webView: WKWebView?
    var progress: Double = 0
    var payload: CdzPayload?
    var extracting = false
    var error: String?
    private var pendingNonce: String?
    private var fallbackTitle = ""
    /// Весь тест (challenge JSON), перехваченный в любом фрейме. Берём самый большой ответ —
    /// это полный набор заданий, а не служебные запросы.
    private(set) var capturedJSON: String?
    /// Собранные страницы партнёрского теста (без дублей).
    private(set) var collectedPages: [String] = []

    func extract(fallbackTitle: String) {
        guard let webView, let url = Bundle.main.url(forResource: "cdz_extract", withExtension: "js"),
              let src = try? String(contentsOf: url, encoding: .utf8) else { return }
        let nonce = UUID().uuidString
        pendingNonce = nonce
        extracting = true
        error = nil
        self.fallbackTitle = fallbackTitle
        // Подкладываем перехваченный тест в главный фрейм: тогда скрипт разберёт ВСЕ задания теста,
        // а не только видимую страницу.
        let preload = capturedJSON.map { "window.__meshCapturedChallengeJson = \($0);\n" } ?? ""
        webView.evaluateJavaScript(preload + src.replacingOccurrences(of: "__NONCE__", with: "\"\(nonce)\""))
    }

    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "cdzCapture" {
            if let body = message.body as? [String: Any], let json = body["json"] as? String,
               json.count > (capturedJSON?.count ?? 0) { capturedJSON = json }
            return
        }
        guard let body = message.body as? [String: Any], let nonce = body["nonce"] as? String, nonce == pendingNonce else { return }
        pendingNonce = nil
        extracting = false
        guard let s = body["payload"] as? String, let data = s.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            error = "Не удалось извлечь задания со страницы"; return
        }
        var p = CdzPayload()
        p.title = (root["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? fallbackTitle
        p.tasks = (root["tasks"] as? [[String: Any]] ?? []).enumerated().map { CdzTask($0.element, index: $0.offset) }
        p.wholeTest = (root["source"] as? String) == "api_intercept" && !p.tasks.isEmpty
        p.rawText = (root["rawText"] as? String ?? "").replacingOccurrences(of: "\\n\\s*\\n+", with: "\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        for img in root["images"] as? [[String: Any]] ?? [] {
            if let tag = img["tag"] as? String, let u = img["url"] as? String, !u.isEmpty { p.images[tag] = u }
        }
        if !p.wholeTest {
            // Убираем таймер и кнопки, чтобы одна и та же страница не считалась новой.
            let page = p.rawText.split(separator: "\n").map(String.init)
                .filter { $0.range(of: #"^\s*\d{1,2}:\d{2}(:\d{2})?\s*$"#, options: .regularExpression) == nil }
                .filter { !["Ответить", "Далее", "Назад", "Пропустить"].contains($0.trimmingCharacters(in: .whitespaces)) }
                .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if page.count > 20, !collectedPages.contains(page) { collectedPages.append(page) }
            p.pages = collectedPages
        }
        payload = p
    }
}

struct WebViewRepresentable: UIViewRepresentable {
    let url: URL
    let controller: WebController

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let ucc = WKUserContentController()
        // Мост, совместимый с Android JavascriptInterface «MeshCdzBridge».
        ucc.addUserScript(WKUserScript(source: """
            window.MeshCdzBridge = { onTasksExtracted: function(n, p) { window.webkit.messageHandlers.cdz.postMessage({nonce: n, payload: p}); } };
            """, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        if let hookURL = Bundle.main.url(forResource: "cdz_hook", withExtension: "js"),
           let hook = try? String(contentsOf: hookURL, encoding: .utf8) {
            ucc.addUserScript(WKUserScript(source: hook, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }
        ucc.add(controller, name: "cdz")
        ucc.add(controller, name: "cdzCapture")
        config.userContentController = ucc
        config.websiteDataStore = .default()
        let wv = WKWebView(frame: .zero, configuration: config)
        wv.allowsBackForwardNavigationGestures = true
        controller.webView = wv
        context.coordinator.observation = wv.observe(\.estimatedProgress) { wv, _ in
            Task { @MainActor in controller.progress = wv.estimatedProgress }
        }

        // Как в Android: cookie aupd_token на домены МЭШ, затем загрузка.
        let store = config.websiteDataStore.httpCookieStore
        let token = (Session.shared.authToken ?? "").replacingOccurrences(of: "Bearer ", with: "")
        Task { @MainActor in
            if !token.isEmpty {
                for d in [".mos.ru", "uchebnik.mos.ru", "school.mos.ru"] {
                    if let cookie = HTTPCookie(properties: [.domain: d, .path: "/", .name: "aupd_token", .value: token, .secure: "TRUE"]) {
                        await store.setCookie(cookie)
                    }
                }
            }
            wv.load(URLRequest(url: url))
        }
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var observation: NSKeyValueObservation? }
}
