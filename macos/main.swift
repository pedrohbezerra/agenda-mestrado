// Agenda do Mestrado — app macOS
// Envolve a interface web (index.html) num WKWebView e acrescenta:
//  • armazenamento em arquivo (~/Library/Application Support/Agenda do Mestrado/agenda.json) com backups diários
//  • lembretes do sistema antes de cada prazo
//  • selo no Dock com o número de tarefas atrasadas + que vencem hoje
//  • menus nativos e atalhos de teclado

import Cocoa
import WebKit
import UserNotifications
import UniformTypeIdentifiers

let appName = "Agenda do Mestrado"

// MARK: - Armazenamento

enum Store {
    static let dir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent(appName, isDirectory: true)
        try? FileManager.default.createDirectory(at: d.appendingPathComponent("backups"), withIntermediateDirectories: true)
        return d
    }()
    static var file: URL { dir.appendingPathComponent("agenda.json") }
    static var backups: URL { dir.appendingPathComponent("backups", isDirectory: true) }

    /// Lê o arquivo de dados; se estiver corrompido, guarda uma cópia e começa vazio.
    static func read() -> String? {
        guard let s = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        if let d = s.data(using: .utf8), (try? JSONSerialization.jsonObject(with: d)) != nil { return s }
        let bad = dir.appendingPathComponent("agenda.corrompido-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: file, to: bad)
        return nil
    }

    static func write(_ json: String) {
        let fm = FileManager.default
        let day = DateFormatter.ymd.string(from: Date())
        let backup = backups.appendingPathComponent("agenda-\(day).json")
        if !fm.fileExists(atPath: backup.path), fm.fileExists(atPath: file.path) {
            try? fm.copyItem(at: file, to: backup)
            pruneBackups(keep: 30)
        }
        try? json.data(using: .utf8)?.write(to: file, options: .atomic)
    }

    static func pruneBackups(keep: Int) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(atPath: backups.path) else { return }
        let sorted = items.filter { $0.hasPrefix("agenda-") }.sorted()
        for name in sorted.dropLast(keep) { try? fm.removeItem(at: backups.appendingPathComponent(name)) }
    }
}

extension DateFormatter {
    static let ymd: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}

// MARK: - Tarefas (somente o necessário para lembretes e selo)

struct TaskInfo {
    let id: String, title: String, type: String, course: String
    let due: Date            // início do dia do prazo
    let hour: Int?, minute: Int?
    let hours: Double
    let done: Bool

    var typeLabel: String {
        switch type {
        case "artigo": return "Artigo"
        case "leitura": return "Leitura"
        case "lista": return "Lista de exercícios"
        case "experimento": return "Montagem de experimento"
        default: return "Tarefa"
        }
    }
    var timeLabel: String? { hour.map { String(format: "%02d:%02d", $0, minute ?? 0) } }
}

func parseTasks(_ json: String) -> [TaskInfo] {
    guard let data = json.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) else { return [] }
    let arr = (obj as? [String: Any])?["tasks"] as? [[String: Any]] ?? (obj as? [[String: Any]] ?? [])
    return arr.compactMap { t in
        guard let dueStr = t["due"] as? String, let due = DateFormatter.ymd.date(from: dueStr) else { return nil }
        var h: Int? = nil, m: Int? = nil
        if let time = t["time"] as? String, time.count >= 4 {
            let p = time.split(separator: ":").compactMap { Int($0) }
            if p.count >= 2 { h = p[0]; m = p[1] }
        }
        return TaskInfo(id: t["id"] as? String ?? UUID().uuidString,
                        title: t["title"] as? String ?? "Tarefa",
                        type: t["type"] as? String ?? "outro",
                        course: t["course"] as? String ?? "",
                        due: Calendar.current.startOfDay(for: due), hour: h, minute: m,
                        hours: (t["hours"] as? NSNumber)?.doubleValue ?? 0,
                        done: t["done"] as? Bool ?? false)
    }
}

// MARK: - Lembretes

enum Reminders {
    static let prefix = "agenda-"

    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Regras:
    ///  • artigos, montagens de experimento e tarefas grandes (≥ 8 h): 3 dias antes, às 9h
    ///  • todas: na véspera às 9h e no dia às 8h
    ///  • com horário: 2 h antes do horário
    static func reschedule(_ tasks: [TaskInfo]) {
        let center = UNUserNotificationCenter.current()
        let cal = Calendar.current
        let now = Date()
        var items: [(Date, String, String, String)] = []   // data, id, título, corpo

        for t in tasks where !t.done {
            let details = [t.typeLabel, t.course.isEmpty ? nil : t.course].compactMap { $0 }.joined(separator: " · ")
            func at(_ dayOffset: Int, _ hour: Int, _ minute: Int = 0) -> Date? {
                guard let d = cal.date(byAdding: .day, value: dayOffset, to: t.due) else { return nil }
                return cal.date(bySettingHour: hour, minute: minute, second: 0, of: d)
            }
            let prazo = t.timeLabel.map { "às \($0)" } ?? ""
            if t.type == "artigo" || t.type == "experimento" || t.hours >= 8, let d = at(-3, 9) {
                items.append((d, "\(t.id)-3d", "Faltam 3 dias: \(t.title)", "\(details) — prazo em 3 dias"))
            }
            if let d = at(-1, 9) {
                items.append((d, "\(t.id)-1d", "Amanhã: \(t.title)", "\(details) — prazo amanhã \(prazo)".trimmingCharacters(in: .whitespaces)))
            }
            if let d = at(0, 8) {
                items.append((d, "\(t.id)-0d", "Hoje: \(t.title)", "\(details) — vence hoje \(prazo)".trimmingCharacters(in: .whitespaces)))
            }
            if let h = t.hour, let full = at(0, h, t.minute ?? 0), let d = cal.date(byAdding: .hour, value: -2, to: full),
               cal.component(.hour, from: d) >= 8 {
                items.append((d, "\(t.id)-2h", "Em 2 horas: \(t.title)", "\(details) — prazo às \(t.timeLabel!)"))
            }
        }

        // o macOS mantém no máximo 64 pendentes; agenda os mais próximos
        let upcoming = items.filter { $0.0 > now }.sorted { $0.0 < $1.0 }.prefix(60)

        center.getPendingNotificationRequests { pending in
            let old = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            for (date, id, title, body) in upcoming {
                let content = UNMutableNotificationContent()
                content.title = title
                content.body = body
                content.sound = .default
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                center.add(UNNotificationRequest(identifier: prefix + id, content: content, trigger: trigger))
            }
        }
    }
}

// MARK: - App

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKUIDelegate,
                         WKNavigationDelegate, UNUserNotificationCenterDelegate {
    var window: NSWindow!
    var webView: WKWebView!
    var tasks: [TaskInfo] = []
    var dayTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        UNUserNotificationCenter.current().delegate = self
        Reminders.requestAuthorization()

        let initial = Store.read()
        tasks = initial.map(parseTasks) ?? []

        let ucc = WKUserContentController()
        ucc.addUserScript(WKUserScript(source: "window.__AGENDA_DATA__ = \(initial ?? "null");",
                                       injectionTime: .atDocumentStart, forMainFrameOnly: true))
        for name in ["store", "exportData", "importData"] { ucc.add(self, name: name) }

        let config = WKWebViewConfiguration()
        config.userContentController = ucc
        webView = WKWebView(frame: .zero, configuration: config)
        webView.uiDelegate = self
        webView.navigationDelegate = self
        webView.underPageBackgroundColor = .windowBackgroundColor
        webView.setValue(false, forKey: "drawsBackground")

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 820),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = appName
        window.minSize = NSSize(width: 720, height: 520)
        window.contentView = webView
        window.center()
        window.setFrameAutosaveName("JanelaPrincipal")
        window.makeKeyAndOrderFront(nil)

        if let url = Bundle.main.url(forResource: "index", withExtension: "html") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }

        updateBadge()
        Reminders.reschedule(tasks)
        // atualiza o selo quando o dia muda
        dayTimer = Timer.scheduledTimer(withTimeInterval: 15 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateBadge() }
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    // MARK: Mensagens da página

    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        switch message.name {
        case "store":
            guard let json = message.body as? String else { return }
            Store.write(json)
            tasks = parseTasks(json)
            updateBadge()
            Reminders.reschedule(tasks)
        case "exportData":
            guard let json = message.body as? String else { return }
            exportBackup(json)
        case "importData":
            importBackup()
        default: break
        }
    }

    func updateBadge() {
        let today = Calendar.current.startOfDay(for: Date())
        let n = tasks.filter { !$0.done && $0.due <= today }.count
        NSApp.dockTile.badgeLabel = n > 0 ? "\(n)" : nil
    }

    // MARK: Backup

    func exportBackup(_ json: String) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "agenda-mestrado-\(DateFormatter.ymd.string(from: Date())).json"
        panel.beginSheetModal(for: window) { resp in
            guard resp == .OK, let url = panel.url else { return }
            try? json.data(using: .utf8)?.write(to: url, options: .atomic)
        }
    }

    func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.beginSheetModal(for: window) { [weak self] resp in
            guard resp == .OK, let url = panel.url, let text = try? String(contentsOf: url, encoding: .utf8),
                  let lit = try? JSONEncoder().encode(text), let jsLit = String(data: lit, encoding: .utf8) else { return }
            self?.webView.evaluateJavaScript("window.__importData(\(jsLit))")
        }
    }

    // MARK: alert/confirm da página

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor () -> Void) {
        let a = NSAlert(); a.messageText = message; a.addButton(withTitle: "OK")
        a.beginSheetModal(for: window) { _ in completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor (Bool) -> Void) {
        let a = NSAlert(); a.messageText = message
        a.addButton(withTitle: "Confirmar"); a.addButton(withTitle: "Cancelar")
        a.beginSheetModal(for: window) { completionHandler($0 == .alertFirstButtonReturn) }
    }

    // links externos abrem no navegador padrão
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        if let url = action.request.url, url.scheme == "http" || url.scheme == "https" {
            NSWorkspace.shared.open(url); decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }

    // mostrar lembretes mesmo com o app aberto
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    // MARK: Menus

    func js(_ code: String) {
        window.makeKeyAndOrderFront(nil)
        webView.evaluateJavaScript(code)
    }
    @objc func newTask() { js("document.querySelectorAll('dialog[open]').forEach(d=>d.close()); openDialog()") }
    @objc func manageCourses() { js("document.querySelectorAll('dialog[open]').forEach(d=>d.close()); document.querySelector('#coursesBtn').click()") }
    @objc func exportMenu() { js("document.querySelector('#exportBtn').click()") }
    @objc func importMenu() { js("document.querySelector('#importBtn').click()") }
    @objc func showBoard() { js("document.querySelector('[data-view=painel]').click()") }
    @objc func showCalendar() { js("document.querySelector('[data-view=calendario]').click()") }
    @objc func showDone() { js("document.querySelector('[data-view=concluidas]').click()") }
    @objc func focusSearch() { js("document.querySelector('#search').focus()") }
    @objc func openDataFolder() { NSWorkspace.shared.open(Store.dir) }

    func buildMenu() {
        let main = NSMenu()
        func add(_ title: String, _ build: (NSMenu) -> Void) -> NSMenu {
            let item = NSMenuItem(); let m = NSMenu(title: title); build(m); item.submenu = m; main.addItem(item); return m
        }
        func item(_ m: NSMenu, _ title: String, _ sel: Selector?, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command, target: AnyObject? = nil) {
            let i = NSMenuItem(title: title, action: sel, keyEquivalent: key)
            i.keyEquivalentModifierMask = mods
            if let target { i.target = target }
            m.addItem(i)
        }
        _ = add(appName) { m in
            item(m, "Sobre \(appName)", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
            m.addItem(.separator())
            item(m, "Ocultar \(appName)", #selector(NSApplication.hide(_:)), "h")
            item(m, "Ocultar Outros", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
            item(m, "Mostrar Tudo", #selector(NSApplication.unhideAllApplications(_:)))
            m.addItem(.separator())
            item(m, "Encerrar \(appName)", #selector(NSApplication.terminate(_:)), "q")
        }
        _ = add("Arquivo") { m in
            item(m, "Nova Tarefa", #selector(newTask), "n", target: self)
            item(m, "Disciplinas…", #selector(manageCourses), "d", [.command, .shift], target: self)
            m.addItem(.separator())
            item(m, "Exportar Backup…", #selector(exportMenu), "e", [.command, .shift], target: self)
            item(m, "Importar Backup…", #selector(importMenu), "i", [.command, .shift], target: self)
            item(m, "Mostrar Pasta de Dados", #selector(openDataFolder), target: self)
            m.addItem(.separator())
            item(m, "Fechar Janela", #selector(NSWindow.performClose(_:)), "w")
        }
        _ = add("Editar") { m in
            item(m, "Desfazer", Selector(("undo:")), "z")
            item(m, "Refazer", Selector(("redo:")), "z", [.command, .shift])
            m.addItem(.separator())
            item(m, "Recortar", #selector(NSText.cut(_:)), "x")
            item(m, "Copiar", #selector(NSText.copy(_:)), "c")
            item(m, "Colar", #selector(NSText.paste(_:)), "v")
            item(m, "Selecionar Tudo", #selector(NSText.selectAll(_:)), "a")
            m.addItem(.separator())
            item(m, "Buscar", #selector(focusSearch), "f", target: self)
        }
        _ = add("Visualizar") { m in
            item(m, "Painel", #selector(showBoard), "1", target: self)
            item(m, "Calendário", #selector(showCalendar), "2", target: self)
            item(m, "Concluídas", #selector(showDone), "3", target: self)
            m.addItem(.separator())
            item(m, "Tela Cheia", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])
        }
        let win = add("Janela") { m in
            item(m, "Minimizar", #selector(NSWindow.performMiniaturize(_:)), "m")
            item(m, "Zoom", #selector(NSWindow.performZoom(_:)))
        }
        NSApp.mainMenu = main
        NSApp.windowsMenu = win
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { app.run() }
}
