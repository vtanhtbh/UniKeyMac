import AppKit
import Combine
import SwiftUI
import VietEngine

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let settings = AppSettings.shared
    private let hook = KeyboardHook.shared
    private var cancellables = Set<AnyCancellable>()
    private var windows: [String: NSWindow] = [:]
    private var permissionTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Chỉ cho chạy một bản: hai bản cùng bắt phím sẽ xử lý trùng
        let me = ProcessInfo.processInfo.processIdentifier
        if let other = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .first(where: { $0.processIdentifier != me }) {
            NSLog("UniKeyMac already running (pid %d, %@) – exiting", other.processIdentifier, other.bundleURL?.path ?? "")
            NSApp.terminate(nil)
            return
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateIcon()

        hook.frontBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        hook.onToggle = { [weak self] in self?.toggleVietnamese() }
        hook.onClipboardHotkey = { [weak self] in self?.convertClipboard(showResult: true) }
        hook.onPermissionLost = { [weak self] in
            guard let self else { return }
            self.logState("permission revoked – event tap removed")
            self.startHookOrWaitForPermission(prompt: false)
            self.settings.objectWillChange.send()
        }
        hook.applySettings(settings)

        // Áp dụng lại cấu hình mỗi khi thay đổi
        settings.objectWillChange
            .debounce(for: .milliseconds(10), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.hook.applySettings(self.settings)
                self.updateIcon()
            }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appActivated(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)

        let firstRun = !UserDefaults.standard.bool(forKey: "didFirstRun")
        // Hộp thoại xin quyền của macOS không tự đóng khi quyền đã được cấp, nên chỉ hiện nó
        // ở lần chạy đầu (để app có tên trong danh sách Trợ năng). Các lần sau cửa sổ cài đặt
        // đã có thông báo và nút mở thẳng Cài đặt hệ thống.
        startHookOrWaitForPermission(prompt: firstRun)

        if firstRun || settings.showDialogAtStartup || !KeyboardHook.hasAccessibility(prompt: false) {
            UserDefaults.standard.set(true, forKey: "didFirstRun")
            showSettings()
        }
        Updater.shared.start()
    }

    // MARK: Quyền Trợ năng

    private var requestedListenAccess = false
    private var lastLoggedState = ""

    private func tryStartHook() -> Bool {
        let ax = KeyboardHook.hasAccessibility(prompt: false)
        let listen = CGPreflightListenEventAccess()
        // Không có quyền Trợ năng thì tuyệt đối không cài tap
        let started = ax ? hook.start() : false
        let state = "ax=\(ax) inputMonitoring=\(listen) tap=\(started)"
        if state != lastLoggedState {
            logState(state)
            lastLoggedState = state
        }
        if !started && ax && !listen && !requestedListenAccess {
            // Một số phiên bản macOS cần thêm quyền "Theo dõi đầu vào" (Input Monitoring)
            requestedListenAccess = true
            CGRequestListenEventAccess()
        }
        return started
    }

    private func logState(_ state: String) {
        NSLog("UniKeyMac permission state: %@", state)
    }

    private func startHookOrWaitForPermission(prompt: Bool = true) {
        if prompt { _ = KeyboardHook.hasAccessibility(prompt: true) }
        if tryStartHook() {
            updateIcon()
            return
        }
        // Chờ người dùng cấp quyền rồi tự khởi động
        permissionTimer?.invalidate()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            if self.tryStartHook() {
                t.invalidate()
                self.permissionTimer = nil
                self.updateIcon()
                self.settings.objectWillChange.send()
            }
        }
        updateIcon()
    }

    // MARK: Ứng dụng đang dùng

    @objc private func appActivated(_ n: Notification) {
        guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        let id = app.bundleIdentifier ?? ""
        hook.frontBundleID = id
        if settings.perAppMode, let state = settings.perAppStates[id], state != settings.vietnamese {
            settings.vietnamese = state
        }
        hook.applySettings(settings)
        updateIcon()
    }

    private lazy var switchSounds: (on: NSSound?, off: NSSound?) = (NSSound(named: "Tink"), NSSound(named: "Pop"))

    func toggleVietnamese() {
        // Cập nhật bộ gõ và biểu tượng ngay lập tức, việc lưu cấu hình để sau
        settings.vietnamese.toggle()
        let on = settings.vietnamese
        hook.applySettings(settings)
        updateIcon()
        if settings.beepOnSwitch {
            let snd = on ? switchSounds.on : switchSounds.off
            snd?.stop()
            snd?.play()
        }
        if settings.perAppMode && !hook.frontBundleID.isEmpty {
            let id = hook.frontBundleID
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                var m = self.settings.perAppStates
                m[id] = on
                self.settings.perAppStates = m
            }
        }
    }

    // MARK: Biểu tượng

    private func updateIcon() {
        guard let button = statusItem?.button else { return }
        let excluded = settings.excludedApps.contains(hook.frontBundleID)
        let on = settings.vietnamese && !excluded
        let running = hook.isRunning
        // Chỉ vẽ lại khi trạng thái đổi. Không dùng tooltip: gán lại toolTip/image liên tục
        // (mỗi lần đổi cấu hình, đổi ứng dụng) làm tooltip của macOS hiện lại và kẹt trên màn hình.
        let key = "\(on)-\(running)"
        if key != lastIconKey || button.image == nil {
            lastIconKey = key
            button.image = Self.makeIcon(letter: on ? "V" : "E", filled: on, warning: !running)
        }
        if button.toolTip != nil { button.toolTip = nil }
    }

    private var lastIconKey = ""

    static func makeIcon(letter: String, filled: Bool, warning: Bool) -> NSImage {
        let size = NSSize(width: 20, height: 16)
        let img = NSImage(size: size, flipped: false) { rect in
            let box = NSRect(x: 1.5, y: 1, width: 17, height: 14)
            let path = NSBezierPath(roundedRect: box, xRadius: 3.5, yRadius: 3.5)
            NSColor.black.setStroke()
            NSColor.black.setFill()
            let font = NSFont.systemFont(ofSize: 11.5, weight: .bold)
            if filled {
                path.fill()
                // khoét chữ
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
                let str = NSAttributedString(string: letter, attributes: attrs)
                let sz = str.size()
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                str.draw(at: NSPoint(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2 + 0.5))
                NSGraphicsContext.current?.compositingOperation = .sourceOver
            } else {
                path.lineWidth = 1.2
                path.stroke()
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
                let str = NSAttributedString(string: letter, attributes: attrs)
                let sz = str.size()
                str.draw(at: NSPoint(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2 + 0.5))
            }
            if warning {
                NSColor.black.setFill()
                NSBezierPath(ovalIn: NSRect(x: 14, y: 0, width: 6, height: 6)).fill()
            }
            return true
        }
        img.isTemplate = true
        return img
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        toggleKeyPaths = []
        let s = settings

        if !hook.isRunning {
            let warn = NSMenuItem(title: L("⚠︎ Cần cấp quyền Trợ năng – bấm để mở", "⚠︎ Grant Accessibility permission…"),
                                  action: #selector(openAccessibility), keyEquivalent: "")
            warn.target = self
            menu.addItem(warn)
            menu.addItem(.separator())
        }

        if let r = Updater.shared.available {
            menu.addItem(item(L("Cập nhật lên \(r.version)…", "Update to \(r.version)…"), #selector(promptUpdate)))
            menu.addItem(.separator())
        }

        let vn = item(L("Bật tiếng Việt", "Vietnamese mode") + "  (\(s.switchKey.displayName))", #selector(menuToggle))
        vn.state = s.vietnamese ? .on : .off
        menu.addItem(vn)

        if !hook.frontBundleID.isEmpty, let app = NSWorkspace.shared.frontmostApplication,
           app.bundleIdentifier == hook.frontBundleID {
            let name = app.localizedName ?? hook.frontBundleID
            let ex = item(L("Luôn tắt tiếng Việt trong \(name)", "Always English in \(name)"), #selector(toggleExclude))
            ex.state = s.excludedApps.contains(hook.frontBundleID) ? .on : .off
            menu.addItem(ex)
        }
        menu.addItem(.separator())

        let imMenu = NSMenu()
        for k in InputMethodKind.allCases {
            let it = item(k == .custom ? L("Tự định nghĩa", "User-defined") : k.displayName, #selector(selectInputMethod(_:)))
            it.representedObject = k.rawValue
            it.state = s.inputMethod == k ? .on : .off
            imMenu.addItem(it)
        }
        imMenu.addItem(.separator())
        imMenu.addItem(item(L("Định nghĩa kiểu gõ…", "Define input method…"), #selector(showKeymap)))
        let imItem = NSMenuItem(title: L("Kiểu gõ", "Input method") + ": " + (s.inputMethod == .custom ? L("Tự định nghĩa", "User-defined") : s.inputMethod.displayName), action: nil, keyEquivalent: "")
        imItem.submenu = imMenu
        menu.addItem(imItem)

        let csMenu = NSMenu()
        for c in Charset.typingCharsets {
            let it = item(c.displayName, #selector(selectCharset(_:)))
            it.representedObject = c.rawValue
            it.state = s.charset == c ? .on : .off
            csMenu.addItem(it)
        }
        let csItem = NSMenuItem(title: L("Bảng mã", "Character set") + ": " + s.charset.displayName, action: nil, keyEquivalent: "")
        csItem.submenu = csMenu
        menu.addItem(csItem)
        menu.addItem(.separator())

        menu.addItem(toggleItem(L("Kiểm tra chính tả", "Spell check"), \.spellCheck))
        menu.addItem(toggleItem(L("Tự khôi phục phím với từ sai", "Auto restore keys for invalid words"), \.autoRestore))
        menu.addItem(toggleItem(L("Đặt dấu oà, uý (kiểu mới)", "Use oà, uý (modern style)"), \.modernStyle))
        menu.addItem(toggleItem(L("Cho phép gõ tự do", "Allow free marking"), \.freeMarking))
        menu.addItem(.separator())
        menu.addItem(toggleItem(L("Bật gõ tắt", "Enable macro"), \.macroEnabled))
        menu.addItem(item(L("Soạn bảng gõ tắt…", "Macro table…"), #selector(showMacros)))
        menu.addItem(.separator())
        menu.addItem(item(L("Công cụ chuyển mã…", "Converter…"), #selector(showConverter)))
        let conv = item(L("Chuyển mã clipboard", "Convert clipboard") + "  (\(s.convFrom.displayName) → \(s.convTo.displayName))", #selector(menuConvertClipboard))
        menu.addItem(conv)
        menu.addItem(.separator())
        menu.addItem(item(L("Bảng điều khiển…", "Settings…"), #selector(showSettingsAction), key: ","))
        menu.addItem(item(L("Kiểm tra cập nhật…", "Check for Updates…"), #selector(checkForUpdates)))
        menu.addItem(item(L("Giới thiệu UniKeyMac", "About UniKeyMac"), #selector(showAbout)))
        menu.addItem(.separator())
        menu.addItem(item(L("Thoát", "Quit"), #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ sel: Selector, key: String = "") -> NSMenuItem {
        let it = NSMenuItem(title: title, action: sel, keyEquivalent: key)
        it.target = self
        return it
    }

    private var toggleKeyPaths: [ReferenceWritableKeyPath<AppSettings, Bool>] = []

    private func toggleItem(_ title: String, _ kp: ReferenceWritableKeyPath<AppSettings, Bool>) -> NSMenuItem {
        let it = item(title, #selector(toggleSetting(_:)))
        toggleKeyPaths.append(kp)
        it.tag = toggleKeyPaths.count - 1
        it.state = settings[keyPath: kp] ? .on : .off
        return it
    }

    @objc private func toggleSetting(_ sender: NSMenuItem) {
        guard sender.tag < toggleKeyPaths.count else { return }
        let kp = toggleKeyPaths[sender.tag]
        settings[keyPath: kp].toggle()
    }

    @objc private func menuToggle() { toggleVietnamese() }

    @objc private func toggleExclude() {
        let id = hook.frontBundleID
        if let i = settings.excludedApps.firstIndex(of: id) {
            settings.excludedApps.remove(at: i)
        } else {
            settings.excludedApps.append(id)
        }
    }

    @objc private func selectInputMethod(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let k = InputMethodKind(rawValue: raw) {
            settings.inputMethod = k
        }
    }

    @objc private func selectCharset(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let c = Charset(rawValue: raw) {
            settings.charset = c
        }
    }

    @objc private func menuConvertClipboard() { convertClipboard(showResult: true) }

    @objc func openAccessibility() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func checkForUpdates() { Updater.shared.check(userInitiated: true) }

    @objc private func promptUpdate() { Updater.shared.promptAvailable() }

    // MARK: Chuyển mã clipboard

    func convertClipboard(showResult: Bool) {
        let ok = ClipboardConverter.convert(from: settings.convFrom, to: settings.convTo, options: settings.convertOptions)
        if showResult {
            notify(ok ? L("Đã chuyển mã clipboard: \(settings.convFrom.displayName) → \(settings.convTo.displayName)",
                          "Clipboard converted")
                : L("Clipboard không có văn bản", "No text in clipboard"))
        }
    }

    private func notify(_ text: String) {
        guard let button = statusItem.button else { return }
        let pop = NSPopover()
        pop.behavior = .transient
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 12)
        let vc = NSViewController()
        let v = NSView(frame: NSRect(x: 0, y: 0, width: label.intrinsicContentSize.width + 24, height: 32))
        label.frame = NSRect(x: 12, y: 8, width: label.intrinsicContentSize.width, height: 16)
        v.addSubview(label)
        vc.view = v
        pop.contentViewController = vc
        pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { pop.close() }
    }

    // MARK: Cửa sổ

    @objc private func showSettingsAction() { showSettings() }
    func showSettings() {
        showWindow(id: "settings", title: "UniKeyMac", view: SettingsView(openAccessibility: { [weak self] in self?.openAccessibility() },
                                                                            openMacros: { [weak self] in self?.showMacros() },
                                                                            openKeymap: { [weak self] in self?.showKeymap() },
                                                                            openConverter: { [weak self] in self?.showConverter() }))
    }

    @objc func showMacros() {
        showWindow(id: "macros", title: L("Bảng gõ tắt", "Macro table"), view: MacroEditorView())
    }

    @objc func showKeymap() {
        showWindow(id: "keymap", title: L("Định nghĩa kiểu gõ", "Key definition"), view: KeymapEditorView())
    }

    @objc func showConverter() {
        showWindow(id: "converter", title: L("Công cụ chuyển mã", "UniKey Toolkit"), view: ConverterView())
    }

    @objc func showAbout() {
        showWindow(id: "about", title: L("Giới thiệu", "About"), view: AboutView())
    }

    private func showWindow<V: View>(id: String, title: String, view: V) {
        if let w = windows[id] {
            w.title = title
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
            return
        }
        let host = NSHostingController(rootView: view.environmentObject(settings))
        let w = NSWindow(contentViewController: host)
        w.title = title
        w.styleMask = [.titled, .closable, .miniaturizable]
        w.isReleasedWhenClosed = false
        w.center()
        windows[id] = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }
}
