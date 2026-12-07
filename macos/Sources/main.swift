import AppKit
import WebKit

/// Native strings follow the system language; the page gets it as its default too.
let language = Bundle.main.preferredLocalizations.first == "de" ? "de" : "en"
func L(_ en: String, _ de: String) -> String { language == "de" ? de : en }

let appName = "DnD-Ambient-Control"

/// Window hosting web/index.html. The page talks to `Controller` through the "lamp" message handler,
/// using the same routes as the Python server.
final class AppDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandlerWithReply, WKUIDelegate {
    private let controller = Controller()
    private let spotify = Spotify()
    private var window: NSWindow!
    private let encoder = JSONEncoder()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let config = WKWebViewConfiguration()
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "lamp")
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.addUserScript(WKUserScript(
            source: "window.appLanguage = '\(language)'", injectionTime: .atDocumentStart, forMainFrameOnly: true))

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.uiDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        webView.isInspectable = true

        controller.onCue = { [weak webView] cue, value in
            webView?.evaluateJavaScript("window.lampEvent?.('\(cue)', \(value))")
        }
        controller.onStatus = { [weak webView] connected in
            webView?.evaluateJavaScript("window.lampEvent?.('status', \(connected))")
        }

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 900),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.title = appName
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(red: 0x14 / 255, green: 0x11 / 255, blue: 0x0F / 255, alpha: 1)
        window.minSize = NSSize(width: 380, height: 520)
        window.contentView = webView
        window.setFrameAutosaveName("Main")
        if !window.setFrameUsingName("Main") { window.center() }
        window.makeKeyAndOrderFront(nil)

        let page = Bundle.main.url(forResource: "index", withExtension: "html")!
        webView.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    // MARK: Bridge

    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let msg = message.body as? [String: Any],
              let method = msg["method"] as? String,
              let path = msg["path"] as? String
        else { return replyHandler(nil, "bad request") }
        let body = msg["body"] as? [String: Any] ?? [:]

        switch (method, path) {
        case ("GET", "/api/state"):
            break
        case ("POST", "/api/set"):
            if let data = try? JSONSerialization.data(withJSONObject: body),
               let cmd = try? JSONDecoder().decode(Command.self, from: data) {
                controller.apply(cmd)
            }
        case ("POST", "/api/reconnect"):
            controller.lamp.reconnect()
        case ("POST", "/api/link"):
            controller.setLink(body["link"] as? String ?? "")
        case ("POST", "/api/lamps"):
            controller.setLampCount(body["count"] as? Int ?? 1)
        case ("POST", "/api/scenes"):
            controller.addScene(named: body["name"] as? String ?? "", sound: body["sound"] as? String)
        case ("DELETE", _) where path.hasPrefix("/api/scenes/"):
            controller.deleteScene(id: String(path.dropFirst("/api/scenes/".count)))
        case ("POST", "/api/playlists"):
            controller.setPlaylist(body["uri"] as? String, for: body["scene"] as? String ?? "")
        case ("POST", "/api/music"):
            return spotify.handle(body) { failure in replyHandler(failure == nil ? "null" : nil, failure?.rawValue) }
        default:
            return replyHandler(nil, "not found")
        }

        let json = (try? encoder.encode(controller.snapshot)).flatMap { String(data: $0, encoding: .utf8) }
        replyHandler(json, nil)
    }

    // MARK: JavaScript dialogs (prompt/confirm in the page)

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        let alert = NSAlert()
        alert.messageText = prompt
        alert.addButton(withTitle: L("Save", "Speichern"))
        alert.addButton(withTitle: L("Cancel", "Abbrechen"))
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 420, height: 24))
        field.stringValue = defaultText ?? ""
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { response in
            completionHandler(response == .alertFirstButtonReturn ? field.stringValue : nil)
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: L("Cancel", "Abbrechen"))
        alert.beginSheetModal(for: window) { completionHandler($0 == .alertFirstButtonReturn) }
    }
}

// MARK: - Menu and launch

func makeMenu() -> NSMenu {
    let main = NSMenu()

    let appItem = NSMenuItem()
    appItem.submenu = NSMenu()
    appItem.submenu!.addItem(withTitle: L("Hide \(appName)", "\(appName) ausblenden"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    appItem.submenu!.addItem(.separator())
    appItem.submenu!.addItem(withTitle: L("Quit \(appName)", "\(appName) beenden"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    main.addItem(appItem)

    let editItem = NSMenuItem()
    editItem.submenu = NSMenu(title: L("Edit", "Bearbeiten"))
    editItem.submenu!.addItem(withTitle: L("Cut", "Ausschneiden"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    editItem.submenu!.addItem(withTitle: L("Copy", "Kopieren"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    editItem.submenu!.addItem(withTitle: L("Paste", "Einsetzen"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    editItem.submenu!.addItem(withTitle: L("Select All", "Alles auswählen"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    main.addItem(editItem)

    let windowItem = NSMenuItem()
    windowItem.submenu = NSMenu(title: L("Window", "Fenster"))
    windowItem.submenu!.addItem(withTitle: L("Close", "Schließen"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    windowItem.submenu!.addItem(withTitle: L("Minimize", "Im Dock ablegen"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    main.addItem(windowItem)

    return main
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.mainMenu = makeMenu()
app.run()
