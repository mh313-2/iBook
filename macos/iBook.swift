import Cocoa
import WebKit
import CryptoKit

private let repository = "mh313-2/iBook-s-Library"
private let branch = "main"
private let maxLibrary = 10 * 1024 * 1024
private let maxState = 12 * 1024 * 1024
private func problem(_ message: String) -> NSError {
    NSError(domain: "iBook", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
}
private func object(_ data: Data) throws -> [String: Any] {
    guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw problem("Expected a JSON object")
    }
    return value
}
private func encode(_ value: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
}
private func validate(_ library: [String: Any]) throws {
    guard (library["schema"] as? Int) == 1,
          let books = library["books"] as? [[String: Any]],
          try encode(library).count <= maxLibrary else { throw problem("Invalid or oversized library") }
    var ids = Set<String>()
    func item(_ node: [String: Any]) throws {
        guard let id = node["id"] as? String,
              id.range(of: "^[A-Za-z0-9_-]{1,80}$", options: .regularExpression) != nil,
              ids.insert(id).inserted, ids.count <= 3000,
              let title = node["title"] as? String, title.utf16.count <= 160,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw problem("Invalid or duplicate library item")
        }
    }
    for b in books {
        try item(b)
        guard let chapters = b["chapters"] as? [[String: Any]] else { throw problem("Invalid chapters") }
        for c in chapters {
            try item(c)
            guard let lessons = c["lessons"] as? [[String: Any]] else { throw problem("Invalid lessons") }
            for l in lessons {
                try item(l)
                guard let html = l["html"] as? String, html.utf8.count <= 512 * 1024 else {
                    throw problem("Invalid or oversized lesson")
                }
            }
        }
    }
}

final class Bridge: NSObject, WKScriptMessageHandlerWithReply {
    let root: URL
    let index: URL
    weak var web: WKWebView?
    var enabled: Bool
    var snapshot: [String: Any]?
    var checked: Int?
    var lastError: String?
    var syncing = false
    var generation = 0
    let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 40
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()
    init(index: URL) throws {
        self.index = index
        root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                            appropriateFor: nil, create: true).appendingPathComponent("iBook", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        enabled = UserDefaults.standard.object(forKey: "publicSyncEnabled") as? Bool ?? true
        super.init()
        if let data = try? Data(contentsOf: file("remote.json")), data.count <= maxState,
           let saved = try? object(data), saved["repo"] as? String == repository,
           saved["branch"] as? String == branch,
           let lib = saved["library"] as? [String: Any], (try? validate(lib)) != nil {
            snapshot = saved
        }
    }
    func file(_ name: String) -> URL { root.appendingPathComponent(name) }
    func stateData(_ raw: String) throws -> Data {
        let data = Data(raw.utf8)
        guard data.count <= maxState, let lib = try object(data)["lib"] as? [String: Any] else {
            throw problem("Invalid local state")
        }
        try validate(lib)
        return data
    }
    func load() throws -> String {
        let url = file("state.json")
        if FileManager.default.fileExists(atPath: url.path) {
            do {
                let data = try Data(contentsOf: url)
                guard data.count <= maxState, let raw = String(data: data, encoding: .utf8) else { throw problem("Invalid state") }
                _ = try stateData(raw)
                return raw
            } catch { return "!ERROR!" }
        }
        let seed = index.deletingLastPathComponent().appendingPathComponent("library.json")
        let lib = try object(Data(contentsOf: seed))
        try validate(lib)
        var state: [String: Any] = ["lib":lib, "theme":"dark", "last":NSNull(), "base":NSNull(), "url":""]
        if enabled {
            state["github"] = ["paired":true,"repo":repository,"branch":branch,"digest":"","dirty":false]
        }
        let data = try encode(state)
        try data.write(to: url, options: .atomic)
        return String(decoding: data, as: UTF8.self)
    }
    func status() -> [String: Any] {
        guard enabled else { return [:] }
        var result: [String: Any] = ["repo":repository, "branch":branch]
        if let digest = snapshot?["digest"] { result["digest"] = digest }
        if let checked = checked { result["checked"] = checked }
        if let error = lastError { result["error"] = error }
        return result
    }
    func refresh(_ finish: @escaping (Result<Any, Error>) -> Void) {
        guard enabled else { finish(.success(false)); return }
        guard !syncing else { finish(.success(false)); return }
        syncing = true
        let started = generation
        var request = URLRequest(url: URL(string: "https://raw.githubusercontent.com/mh313-2/iBook-s-Library/main/library.json")!)
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        session.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self = self else { finish(.failure(problem("Window closed"))); return }
                self.syncing = false
                guard self.enabled, self.generation == started else { finish(.success(false)); return }
                do {
                    if let error = error { throw error }
                    guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                          http.url?.scheme == "https", http.url?.host == "raw.githubusercontent.com",
                          let data = data, data.count <= maxLibrary else { throw problem("GitHub download failed or exceeded size limit") }
                    let library = try object(data)
                    try validate(library)
                    let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                    let next: [String: Any] = ["repo":repository,"branch":branch,"digest":digest,"library":library]
                    if self.snapshot?["digest"] as? String != digest {
                        try encode(next).write(to: self.file("remote.json"), options: .atomic)
                        self.snapshot = next
                    }
                    self.checked = Int(Date().timeIntervalSince1970 * 1000)
                    self.lastError = nil
                    finish(.success(true))
                } catch {
                    self.lastError = "Offline or sync failed: " + error.localizedDescription
                    finish(.failure(error))
                }
            }
        }.resume()
    }
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame,
              message.frameInfo.request.url?.standardizedFileURL == index.standardizedFileURL,
              let raw = message.body as? String, raw.utf8.count <= maxState + 1024 * 1024,
              let request = try? object(Data(raw.utf8)), let id = request["id"] as? String,
              let method = request["method"] as? String else {
            replyHandler(nil, "Untrusted or invalid request")
            return
        }
        let args = request["args"] as? [String: Any] ?? [:]
        func finish(_ result: Result<Any, Error>) {
            switch result {
            case .success(let value): replyHandler(["id":id,"ok":true,"value":value], nil)
            case .failure(let error): replyHandler(["id":id,"ok":false,"error":error.localizedDescription], nil)
            }
        }
        do {
            switch method {
            case "load": finish(.success(try load()))
            case "save", "backup":
                guard let raw = args["raw"] as? String else { throw problem("Missing state") }
                try stateData(raw).write(to: file(method == "save" ? "state.json" : "previous.json"), options: .atomic)
                finish(.success(true))
            case "getBackup":
                let data = try Data(contentsOf: file("previous.json"))
                guard data.count <= maxState else { throw problem("Backup is too large") }
                finish(.success(String(decoding: data, as: UTF8.self)))
            case "status": finish(.success(status()))
            case "snapshot":
                guard enabled, let snapshot = snapshot else { throw problem("No downloaded GitHub copy yet") }
                finish(.success(snapshot))
            case "configure":
                guard args["repo"] as? String == repository, args["branch"] as? String == branch,
                      (args["token"] as? String ?? "").isEmpty else {
                    throw problem("This Mac build supports your public iBook library on main. Leave token empty.")
                }
                enabled = true
                generation += 1
                UserDefaults.standard.set(true, forKey: "publicSyncEnabled")
                lastError = nil
                finish(.success(true))
            case "disconnect":
                enabled = false
                generation += 1
                UserDefaults.standard.set(false, forKey: "publicSyncEnabled")
                finish(.success(true))
            case "sync": refresh(finish)
            case "theme":
                web?.window?.appearance = NSAppearance(named: (args["dark"] as? Bool == true) ? .darkAqua : .aqua)
                finish(.success(true))
            case "export":
                guard let raw = args["raw"] as? String, raw.utf8.count <= maxLibrary + 1024 * 1024 else {
                    throw problem("Invalid backup")
                }
                let panel = NSSavePanel()
                panel.nameFieldStringValue = "ibook-library.json"
                if panel.runModal() == .OK, let url = panel.url {
                    try Data(raw.utf8).write(to: url, options: .atomic)
                }
                finish(.success(true))
            default: throw problem("Unsupported operation")
            }
        } catch { finish(.failure(error)) }
    }
}

final class App: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate {
    var window: NSWindow!
    var web: WKWebView!
    var bridge: Bridge!
    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            guard let index = Bundle.main.url(forResource: "index", withExtension: "html") else {
                throw problem("Missing application interface")
            }
            bridge = try Bridge(index: index)
            let config = WKWebViewConfiguration()
            config.websiteDataStore = .default()
            config.preferences.javaScriptCanOpenWindowsAutomatically = false
            config.userContentController.addScriptMessageHandler(bridge, contentWorld: .page, name: "folio")
            let adapter = """
            window.FolioBridge = {
              onmessage: null,
              postMessage(raw) {
                const id = JSON.parse(raw).id;
                window.webkit.messageHandlers.folio.postMessage(raw).then(
                  result => this.onmessage?.({data: JSON.stringify(result)}),
                  error => this.onmessage?.({data: JSON.stringify({id,ok:false,error:String(error)})})
                );
              }
            };
            """
            config.userContentController.addUserScript(WKUserScript(source: adapter, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            web = WKWebView(frame: .zero, configuration: config)
            web.navigationDelegate = self
            web.uiDelegate = self
            bridge.web = web
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1050, height: 800),
                              styleMask: [.titled,.closable,.miniaturizable,.resizable], backing: .buffered, defer: false)
            window.title = "iBook"
            window.minSize = NSSize(width: 460, height: 460)
            window.contentView = web
            window.center()
            window.setFrameAutosaveName("iBookMainWindow")
            window.makeKeyAndOrderFront(nil)
            makeMenus()
            web.loadFileURL(index, allowingReadAccessTo: index.deletingLastPathComponent())
            NSApp.activate(ignoringOtherApps: true)
        } catch {
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
        }
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        web?.evaluateJavaScript("window.folioForeground && window.folioForeground()", completionHandler: nil)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let frame = navigationAction.targetFrame, let url = navigationAction.request.url else {
            decisionHandler(.cancel); return
        }
        if frame.isMainFrame {
            decisionHandler(url.standardizedFileURL == bridge.index.standardizedFileURL ? .allow : .cancel)
        } else {
            decisionHandler(url.absoluteString == "about:srcdoc" || url.absoluteString == "about:blank" ? .allow : .cancel)
        }
    }
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        guard frame.isMainFrame, frame.request.url?.standardizedFileURL == bridge.index.standardizedFileURL else {
            completionHandler(nil); return
        }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.beginSheetModal(for: window) { result in completionHandler(result == .OK ? panel.urls : nil) }
    }
    @objc func back() { command("back") }
    @objc func palette() { command("palette") }
    @objc func newTab() { command("new") }
    @objc func tabs() { command("tabs") }
    @objc func search() { command("search") }
    @objc func sync() { command("sync") }
    func command(_ name: String) {
        web.evaluateJavaScript("window.folioMacCommand && window.folioMacCommand('\(name)')", completionHandler: nil)
    }
    func makeMenus() {
        let bar = NSMenu()
        let appItem = NSMenuItem(); bar.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit iBook", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        let editItem = NSMenuItem(); bar.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        for (title, action, key) in [("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        editItem.submenu = edit
        let navigateItem = NSMenuItem(); bar.addItem(navigateItem)
        let nav = NSMenu(title: "Navigate")
        for (title, action, key) in [("Back",#selector(back),"["),("New Tab",#selector(newTab),"t"),
                                     ("Show Tabs",#selector(tabs),"l"),("Search Library",#selector(search),"f"),
                                     ("Quick Switcher",#selector(palette),"k"),
                                     ("Sync Library",#selector(sync),"r")] {
            let item = nav.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
        }
        navigateItem.submenu = nav
        NSApp.mainMenu = bar
    }
}
let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
