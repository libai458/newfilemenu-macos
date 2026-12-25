import AppKit
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var setupWindow: NSWindow?
    private var handledURLOnLaunch = false
    private var statusLabel: NSTextField?
    private var pendingDialogWork: DispatchWorkItem?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleGetURL(event:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        // If launched directly (not via newfilemenu://), show lightweight setup window
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            if !self.handledURLOnLaunch {
                self.showSetupWindow()
            }
        }
    }

    @objc private func handleGetURL(event: NSAppleEventDescriptor, withReplyEvent replyEvent: NSAppleEventDescriptor) {
        guard let urlStr = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: urlStr) else {
            return
        }
        handledURLOnLaunch = true
        handleCustomURL(url)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            handledURLOnLaunch = true
            handleCustomURL(url)
        }
    }

    private func handleCustomURL(_ url: URL) {
        guard url.scheme == "newfilemenu",
              url.host == "create",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let dirPath = comps.queryItems?.first(where: { $0.name == "dir" })?.value else {
            return
        }

        let dirURL = URL(fileURLWithPath: dirPath, isDirectory: true)
        DispatchQueue.main.async { [weak self] in
            self?.promptAndCreateFile(in: dirURL)
        }
    }

    private func promptAndCreateFile(in directory: URL) {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: directory.path, isDirectory: &isDir), isDir.boolValue else {
            showAlert(title: "无法新建文件", message: "目标文件夹不存在：\(directory.path)")
            return
        }

        NSApp.activate(ignoringOtherApps: true)

        let defaultName = nextAvailableDefaultName(in: directory, base: "未命名", ext: "txt")

        let alert = NSAlert()
        alert.messageText = "新建文件"
        alert.informativeText = "位置：\(displayPath(directory.path))\n输入文件名（如 notes.md、app.py），回车立即创建："
        alert.alertStyle = .informational
        alert.icon = NSImage(systemSymbolName: "doc.badge.plus", accessibilityDescription: "新建文件")

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        textField.stringValue = defaultName
        textField.placeholderString = "例如：notes.md 或 script.py"
        textField.bezelStyle = .roundedBezel
        textField.font = .systemFont(ofSize: 13)
        alert.accessoryView = textField

        alert.addButton(withTitle: "创建")
        alert.addButton(withTitle: "取消")

        // Select filename stem without extension for instant typing
        DispatchQueue.main.async {
            textField.becomeFirstResponder()
            if let editor = textField.currentEditor() {
                let ns = defaultName as NSString
                let dot = ns.range(of: ".", options: .backwards)
                if dot.location != NSNotFound && dot.location > 0 {
                    editor.selectedRange = NSRange(location: 0, length: dot.location)
                } else {
                    editor.selectAll(nil)
                }
            }
        }

        alert.window.level = .floating
        alert.window.makeKeyAndOrderFront(nil)

        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return }

        let rawInput = textField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawInput.isEmpty else { return }

        if rawInput.hasPrefix("/") || rawInput.contains("..") {
            showAlert(title: "文件名无效", message: "请使用相对文件名，不要包含 \"..\" 或以 \"/\" 开头。")
            return
        }

        let targetURL = directory.appendingPathComponent(rawInput)
        let parentDir = targetURL.deletingLastPathComponent()

        if fm.fileExists(atPath: targetURL.path) {
            let confirm = NSAlert()
            confirm.messageText = "文件已存在"
            confirm.informativeText = "「\(targetURL.lastPathComponent)」已经存在，是否在访达中直接定位到它？"
            confirm.addButton(withTitle: "定位文件")
            confirm.addButton(withTitle: "取消")
            if confirm.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.activateFileViewerSelecting([targetURL])
            }
            return
        }

        do {
            try fm.createDirectory(at: parentDir, withIntermediateDirectories: true)
            let created = fm.createFile(atPath: targetURL.path, contents: Data(), attributes: nil)
            if created {
                NSWorkspace.shared.activateFileViewerSelecting([targetURL])
            } else {
                showAlert(title: "创建失败", message: "没有写入权限：\(targetURL.path)")
            }
        } catch {
            showAlert(title: "创建失败", message: error.localizedDescription)
        }
    }

    private func nextAvailableDefaultName(in dir: URL, base: String, ext: String) -> String {
        let fm = FileManager.default
        let first = "\(base).\(ext)"
        if !fm.fileExists(atPath: dir.appendingPathComponent(first).path) {
            return first
        }
        var idx = 2
        while idx < 1000 {
            let candidate = "\(base) \(idx).\(ext)"
            if !fm.fileExists(atPath: dir.appendingPathComponent(candidate).path) {
                return candidate
            }
            idx += 1
        }
        return "\(base)_\(Int(Date().timeIntervalSince1970)).\(ext)"
    }

    private func displayPath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "好")
        alert.window.level = .floating
        alert.runModal()
    }

    // MARK: - Setup Window (when launched directly)

    private func showSetupWindow() {
        if let win = setupWindow {
            refreshExtensionStatus()
            NSApp.activate(ignoringOtherApps: true)
            win.makeKeyAndOrderFront(nil)
            return
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 250),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "NewFileMenu — 访达右键新建文件"
        win.center()
        win.isReleasedWhenClosed = false

        let content = NSView(frame: win.contentView!.bounds)
        content.autoresizingMask = [.width, .height]

        let iconView = NSImageView(frame: NSRect(x: 28, y: 162, width: 52, height: 52))
        iconView.image = NSApp.applicationIconImage
        content.addSubview(iconView)

        let title = NSTextField(labelWithString: "访达右键「新建文件…」")
        title.font = .systemFont(ofSize: 18, weight: .semibold)
        title.frame = NSRect(x: 94, y: 186, width: 300, height: 26)
        content.addSubview(title)

        let subtitle = NSTextField(labelWithString: "在任意文件夹或桌面右键，即可看到一级「新建文件…」菜单。")
        subtitle.font = .systemFont(ofSize: 12)
        subtitle.textColor = .secondaryLabelColor
        subtitle.frame = NSRect(x: 94, y: 164, width: 300, height: 18)
        content.addSubview(subtitle)

        let status = NSTextField(labelWithString: "正在检查扩展状态…")
        status.font = .systemFont(ofSize: 13, weight: .medium)
        status.frame = NSRect(x: 28, y: 112, width: 364, height: 22)
        self.statusLabel = status
        content.addSubview(status)

        let tip = NSTextField(wrappingLabelWithString: "如果右键菜单尚未出现，点击下方「打开扩展设置」，在访达扩展里勾选「新建文件」，必要时重启访达即可。")
        tip.font = .systemFont(ofSize: 12)
        tip.textColor = .secondaryLabelColor
        tip.frame = NSRect(x: 28, y: 66, width: 364, height: 38)
        content.addSubview(tip)

        let openExtBtn = NSButton(title: "打开扩展设置", target: self, action: #selector(openExtensionSettings))
        openExtBtn.bezelStyle = .rounded
        openExtBtn.keyEquivalent = "\r"
        openExtBtn.frame = NSRect(x: 274, y: 20, width: 120, height: 32)
        content.addSubview(openExtBtn)

        let enableBtn = NSButton(title: "启用并刷新访达", target: self, action: #selector(enableAndRestartFinder))
        enableBtn.bezelStyle = .rounded
        enableBtn.frame = NSRect(x: 138, y: 20, width: 126, height: 32)
        content.addSubview(enableBtn)

        let testBtn = NSButton(title: "测试弹窗", target: self, action: #selector(testDialog))
        testBtn.bezelStyle = .rounded
        testBtn.frame = NSRect(x: 28, y: 20, width: 96, height: 32)
        content.addSubview(testBtn)

        win.contentView = content
        setupWindow = win
        refreshExtensionStatus()
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    private func refreshExtensionStatus() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        task.arguments = ["-m", "-v", "-i", "com.local.newfilemenu.findersync"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        try? task.run()
        task.waitUntilExit()
        let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        if out.contains("+    com.local.newfilemenu.findersync") || out.hasPrefix("+") {
            statusLabel?.stringValue = "✅ 扩展状态：已启用"
            statusLabel?.textColor = .systemGreen
        } else if out.contains("com.local.newfilemenu.findersync") {
            statusLabel?.stringValue = "⚠️ 扩展状态：已安装但未启用"
            statusLabel?.textColor = .systemOrange
        } else {
            statusLabel?.stringValue = "❌ 扩展状态：未注册"
            statusLabel?.textColor = .systemRed
        }
    }

    @objc private func openExtensionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func enableAndRestartFinder() {
        let appexPath = Bundle.main.bundleURL
            .appendingPathComponent("Contents/PlugIns/NewFileFinderSync.appex").path
        runTool("/usr/bin/pluginkit", ["-a", appexPath])
        runTool("/usr/bin/pluginkit", ["-e", "use", "-i", "com.local.newfilemenu.findersync"])
        runTool("/usr/bin/killall", ["Finder"])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.refreshExtensionStatus()
        }
    }

    @objc private func testDialog() {
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        promptAndCreateFile(in: desktop)
    }

    private func runTool(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
        p.waitUntilExit()
    }
}

@main
enum Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
