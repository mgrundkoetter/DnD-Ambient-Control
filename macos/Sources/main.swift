import AppKit
import WebKit

/// Window hosting web/index.html. The page talks to `Controller` through the "lamp" message handler,
/// using the same routes as the Python server.
final class AppDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandlerWithReply, WKUIDelegate {
    private let controller = Controller()
    private var window: NSWindow!
    private let encoder = JSONEncoder()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let config = WKWebViewConfiguration()
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "lamp")
        config.mediaTypesRequiringUserActionForPlayback = []

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.uiDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        webView.isInspectable = true

        controller.onFlash = { [weak webView] flashes in
            webView?.evaluateJavaScript("window.lampEvent?.('flash', \(flashes))")
        }

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 900),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.title = "Lampen"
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
        case ("POST", "/api/scenes"):
            controller.addScene(named: body["name"] as? String ?? "", sound: body["sound"] as? String)
        case ("DELETE", _) where path.hasPrefix("/api/scenes/"):
            controller.deleteScene(id: String(path.dropFirst("/api/scenes/".count)))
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
        alert.addButton(withTitle: "Speichern")
        alert.addButton(withTitle: "Abbrechen")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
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
        alert.addButton(withTitle: "Abbrechen")
        alert.beginSheetModal(for: window) { completionHandler($0 == .alertFirstButtonReturn) }
    }
}

// MARK: - Menu and launch

func makeMenu() -> NSMenu {
    let main = NSMenu()

    let appItem = NSMenuItem()
    appItem.submenu = NSMenu()
    appItem.submenu!.addItem(withTitle: "Lampen ausblenden", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    appItem.submenu!.addItem(.separator())
    appItem.submenu!.addItem(withTitle: "Lampen beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    main.addItem(appItem)

    let editItem = NSMenuItem()
    editItem.submenu = NSMenu(title: "Bearbeiten")
    editItem.submenu!.addItem(withTitle: "Ausschneiden", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    editItem.submenu!.addItem(withTitle: "Kopieren", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    editItem.submenu!.addItem(withTitle: "Einsetzen", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    editItem.submenu!.addItem(withTitle: "Alles auswählen", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    main.addItem(editItem)

    let windowItem = NSMenuItem()
    windowItem.submenu = NSMenu(title: "Fenster")
    windowItem.submenu!.addItem(withTitle: "Schließen", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    windowItem.submenu!.addItem(withTitle: "Im Dock ablegen", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    main.addItem(windowItem)

    return main
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.mainMenu = makeMenu()
app.run()
