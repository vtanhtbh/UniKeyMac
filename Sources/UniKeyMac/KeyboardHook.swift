import AppKit
import ApplicationServices
import Carbon.HIToolbox
import VietEngine

/// Bắt phím toàn hệ thống bằng CGEventTap, xử lý gõ tiếng Việt bằng cách xoá lùi + gõ lại.
///
/// Event tap chạy trên một luồng riêng (không phải main thread). Mọi phím và cú bấm chuột của
/// toàn hệ thống đều phải chờ callback này trả lời, nên nếu để trên main thread thì bất kỳ việc
/// chậm nào của giao diện (SwiftUI, hộp thoại, gọi XPC…) cũng làm cả máy bị đơ.
/// Trạng thái dùng chung giữa main thread và luồng tap được bảo vệ bằng `lock`.
final class KeyboardHook {
    static let shared = KeyboardHook()

    let controller = TypingController()
    private let lock = NSLock()
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var tapRunLoop: CFRunLoop?
    private let source = CGEventSource(stateID: .privateState)
    /// Đánh dấu sự kiện do chính ứng dụng tạo ra để bỏ qua.
    private let marker: Int64 = 0x554B_4D43

    private var switchArmed = false
    private var _frontBundleID: String = ""
    private var _frontIsChromium = false
    /// Gán trên main thread khi đổi ứng dụng.
    var frontBundleID: String {
        get { lock.lock(); defer { lock.unlock() }; return _frontBundleID }
        set {
            let chromium = Self.isChromiumBased(newValue)
            lock.lock(); _frontBundleID = newValue; _frontIsChromium = chromium; lock.unlock()
        }
    }

    private static var chromiumCache: [String: Bool] = [:]

    /// Ô tìm kiếm có tự hoàn thành (gợi ý bôi đen ngay sau con trỏ). Các cửa sổ này thường KHÔNG
    /// trở thành ứng dụng phía trước (Spotlight), nên phải nhận ra qua tiến trình nhận phím.
    static let autocompleteApps: Set<String> = [
        "com.apple.dock", "com.apple.systemuiserver",
        "com.runningwithcrayons.Alfred", "com.raycast.macos", "com.apple.launchpad.launcher",
    ]

    /// Ô tìm kiếm hệ thống (Spotlight/Apps trên macOS mới nằm trong tiến trình com.apple.campo).
    /// Phím xoá đầu tiên ở đây chỉ tắt phần gợi ý mờ sau con trỏ, nên chữ được thay qua Accessibility
    /// (xem replaceViaAX); nếu không được thì gửi phím chậm hơn và không gõ ký tự tạm.
    static let slowSearchApps: Set<String> = ["com.apple.campo", "com.apple.Spotlight"]

    /// pid -> bundle id của tiến trình nhận phím (chỉ dùng trong luồng tap, đã giữ lock).
    private var pidBundleCache: [pid_t: String] = [:]
    private var _targetBundleID = ""

    private func bundleID(forPid pid: pid_t) -> String {
        if let b = pidBundleCache[pid] { return b }
        var b = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
        if b.isEmpty, let path = Self.executablePath(pid) {
            // Tiến trình không phải "ứng dụng" (vd Spotlight trên một số bản macOS): suy từ đường dẫn .app
            if let r = path.range(of: ".app/", options: .backwards) {
                let appPath = String(path[..<r.lowerBound]) + ".app"
                b = Bundle(path: appPath)?.bundleIdentifier ?? ""
            }
        }
        if pidBundleCache.count > 256 { pidBundleCache.removeAll() }
        pidBundleCache[pid] = b
        return b
    }

    private static func executablePath(_ pid: pid_t) -> String? {
        var buf = [CChar](repeating: 0, count: 4096)
        let n = proc_pidpath(pid, &buf, UInt32(buf.count))
        return n > 0 ? String(cString: buf) : nil
    }

    /// Hỏi Accessibility xem ứng dụng nào đang giữ ô nhập (có giới hạn thời gian để không làm treo phím).
    private func focusedAppPid() -> pid_t? {
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, 0.05)
        var el: CFTypeRef?
        // Ô nhập đang có con trỏ (đúng cả với Spotlight, vốn không làm thay đổi ứng dụng phía trước)
        guard AXUIElementCopyAttributeValue(sys, kAXFocusedUIElementAttribute as CFString, &el) == .success,
              let e = el, CFGetTypeID(e) == AXUIElementGetTypeID() else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(e as! AXUIElement, &pid) == .success, pid > 0 else { return nil }
        return pid
    }

    /// Bundle id của ứng dụng thực sự nhận phím (có thể khác ứng dụng phía trước, vd Spotlight).
    private func resolveTarget(_ event: CGEvent) -> String {
        // Hỏi Accessibility trước: eventTargetUnixProcessID báo sai khi đang gõ trong Spotlight
        // (vẫn là ứng dụng phía sau). Ứng dụng Electron thường không trả lời → dùng giá trị của sự kiện.
        let evPid = pid_t(truncatingIfNeeded: event.getIntegerValueField(.eventTargetUnixProcessID))
        var pid = focusedAppPid() ?? 0
        if pid <= 0 || pid == getpid() { pid = evPid }
        guard pid > 0 else { return _frontBundleID }
        let b = bundleID(forPid: pid)
        return b.isEmpty ? _frontBundleID : b
    }

    /// Ứng dụng Electron / nhân Chromium (Zalo, Slack, VS Code, Discord, Messenger…)
    /// cần cùng cách sửa như trình duyệt.
    static func isChromiumBased(_ bundleID: String) -> Bool {
        if bundleID.isEmpty { return false }
        if let v = chromiumCache[bundleID] { return v }
        var result = false
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let fw = url.appendingPathComponent("Contents/Frameworks")
            let items = (try? FileManager.default.contentsOfDirectory(atPath: fw.path)) ?? []
            result = items.contains { name in
                name == "Electron Framework.framework" || name == "Chromium Embedded Framework.framework"
                    || (name.hasSuffix(" Framework.framework") && (name.contains("Chrome") || name.contains("Chromium")
                        || name.contains("Edge") || name.contains("Brave") || name.contains("Opera")
                        || name.contains("Vivaldi") || name.contains("CocCoc") || name.contains("Arc")))
            }
        }
        chromiumCache[bundleID] = result
        return result
    }

    // Bản sao cấu hình dùng trong luồng tap (không đọc AppSettings từ luồng khác)
    private var cfgSwitchKey: SwitchKey = .ctrlShift
    private var cfgClipboardHotkey = true
    private var cfgFixAutocomplete = true
    private var cfgFixApps: Set<String> = []

    /// Luôn được gọi trên main thread.
    var onToggle: (() -> Void)?
    var onClipboardHotkey: (() -> Void)?
    /// Gọi (trên main thread) khi quyền Trợ năng bị thu hồi và tap đã được gỡ.
    var onPermissionLost: (() -> Void)?


    // Theo dõi quyền Trợ năng trên một hàng đợi riêng (không phụ thuộc main thread).
    // macOS có lỗi: nếu quyền Trợ năng bị tắt khi app vẫn còn event tap chặn phím/chuột,
    // bàn phím và chuột của cả máy bị đơ cho tới khi tap được gỡ. Vì vậy phải gỡ tap ngay.
    private let watchQueue = DispatchQueue(label: "UniKeyMac.PermissionWatch", qos: .userInteractive)
    private var watchdog: DispatchSourceTimer?
    private var axObserver: NSObjectProtocol?

    var isRunning: Bool {
        lock.lock(); let t = tap; lock.unlock()
        guard let t else { return false }
        return CGEvent.tapIsEnabled(tap: t)
    }

    private init() {}

    /// Khởi động (một lần) luồng riêng chạy run loop cho event tap.
    private func ensureTapThread() -> CFRunLoop {
        if let rl = tapRunLoop { return rl }
        let sem = DispatchSemaphore(value: 0)
        var rl: CFRunLoop?
        let th = Thread {
            rl = CFRunLoopGetCurrent()
            // Giữ run loop sống kể cả khi chưa có source nào
            let keepAlive = CFRunLoopTimerCreateWithHandler(kCFAllocatorDefault, .greatestFiniteMagnitude, 0, 0, 0) { _ in }
            CFRunLoopAddTimer(rl, keepAlive, .commonModes)
            sem.signal()
            CFRunLoopRun()
        }
        th.name = "UniKeyMac.EventTap"
        th.qualityOfService = .userInteractive
        th.start()
        sem.wait()
        tapRunLoop = rl
        return rl!
    }

    // MARK: Quyền truy cập

    static func hasAccessibility(prompt: Bool) -> Bool {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(opts)
    }

    // MARK: Bật / tắt

    @discardableResult
    func start() -> Bool {
        if isRunning { return true }
        stop()
        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
            | (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.rightMouseDown.rawValue)
            | (1 << CGEventType.otherMouseDown.rawValue)
        let callback: CGEventTapCallBack = { proxy, type, event, _ in
            KeyboardHook.shared.handle(proxy: proxy, type: type, event: event)
        }
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: mask, callback: callback, userInfo: nil)
        else {
            return false
        }
        let rl = ensureTapThread()
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        lock.lock()
        tap = t
        runLoopSource = src
        lock.unlock()
        CFRunLoopAddSource(rl, src, .commonModes)
        CFRunLoopWakeUp(rl)
        CGEvent.tapEnable(tap: t, enable: true)
        startWatchdog()
        return true
    }

    private func startWatchdog() {
        guard watchdog == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: watchQueue)
        t.schedule(deadline: .now() + 0.3, repeating: 0.3, leeway: .milliseconds(50))
        t.setEventHandler { [weak self] in self?.checkPermission() }
        t.resume()
        watchdog = t
        // macOS phát thông báo này mỗi khi danh sách Trợ năng thay đổi – phản ứng ngay lập tức
        axObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.accessibility.api"), object: nil, queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            for delay in [0.0, 0.05, 0.15, 0.4, 1.0] {
                self.watchQueue.asyncAfter(deadline: .now() + delay) { [weak self] in self?.checkPermission() }
            }
        }
    }

    /// Chạy trên watchQueue.
    private func checkPermission() {
        lock.lock(); let hasTap = tap != nil; lock.unlock()
        guard hasTap, !AXIsProcessTrusted() else { return }
        NSLog("UniKeyMac: Accessibility permission revoked – removing event tap")
        stop()
        DispatchQueue.main.async { [weak self] in self?.onPermissionLost?() }
    }

    func stop() {
        lock.lock()
        let t = tap, s = runLoopSource
        tap = nil
        runLoopSource = nil
        lock.unlock()
        if let t {
            CGEvent.tapEnable(tap: t, enable: false)
            CFMachPortInvalidate(t)
        }
        if let s, let rl = tapRunLoop {
            CFRunLoopRemoveSource(rl, s, .commonModes)
            CFRunLoopWakeUp(rl)
        }
    }

    // MARK: Cấu hình

    /// Gọi trên main thread.
    func applySettings(_ s: AppSettings) {
        let front = frontBundleID
        lock.lock()
        defer { lock.unlock() }
        cfgSwitchKey = s.switchKey
        cfgClipboardHotkey = s.clipboardHotkey
        cfgFixAutocomplete = s.fixAutocomplete
        cfgFixApps = Set(s.fixApps)
        controller.engine.options.inputMethod = s.makeInputMethod()
        controller.engine.options.spellCheck = s.spellCheck
        controller.engine.options.modernStyle = s.modernStyle
        controller.engine.options.freeMarking = s.freeMarking
        controller.charset = s.charset
        controller.autoRestore = s.autoRestore
        controller.macroEnabled = s.macroEnabled
        controller.macroInEnglish = s.macroInEnglish
        controller.autoUpcaseMacro = s.autoUpcaseMacro
        controller.macros = s.macros
        let viet = s.vietnamese && !s.excludedApps.contains(front)
        if controller.vietnamese != viet { controller.vietnamese = viet }
        controller.reset()
    }

    // MARK: Xử lý sự kiện

    private func handle(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        lock.lock()
        defer { lock.unlock() }
        return handleLocked(proxy: proxy, type: type, event: event)
    }

    private func handleLocked(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
            controller.reset()
            return Unmanaged.passUnretained(event)
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            controller.reset()
            switchArmed = false
            return Unmanaged.passUnretained(event)
        case .flagsChanged:
            handleFlags(event)
            return Unmanaged.passUnretained(event)
        case .keyDown:
            break
        default:
            return Unmanaged.passUnretained(event)
        }

        if event.getIntegerValueField(.eventSourceUserData) == marker {
            return Unmanaged.passUnretained(event)
        }
        switchArmed = false

        let flags = event.flags
        let keycode = Int(event.getIntegerValueField(.keyboardEventKeycode))
        // Phím chuyển Option+Z
        if cfgSwitchKey == .optionZ && keycode == kVK_ANSI_Z && flags.contains(.maskAlternate)
            && !flags.contains(.maskCommand) && !flags.contains(.maskControl) {
            DispatchQueue.main.async { self.onToggle?() }
            return nil
        }
        // Chuyển mã clipboard: Ctrl+Shift+F9 (giống UniKey)
        if cfgClipboardHotkey && keycode == kVK_F9 && flags.contains(.maskControl) && flags.contains(.maskShift) {
            DispatchQueue.main.async { self.onClipboardHotkey?() }
            return nil
        }

        // Tổ hợp phím lệnh: kết thúc từ, cho đi qua
        if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate) {
            controller.reset()
            return Unmanaged.passUnretained(event)
        }

        if keycode == kVK_Delete {
            _ = controller.backspace()
            return Unmanaged.passUnretained(event)
        }
        if isNavigationKey(keycode) {
            controller.reset()
            return Unmanaged.passUnretained(event)
        }

        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &chars)
        guard length > 0 else {
            controller.reset()
            return Unmanaged.passUnretained(event)
        }
        let str = String(utf16CodeUnits: chars, count: length)
        guard str.count == 1, let c = str.first else {
            controller.reset()
            return Unmanaged.passUnretained(event)
        }
        // Ký tự điều khiển khác (Esc...) – trừ Enter/Tab là phím ngắt từ
        if let sc = c.unicodeScalars.first, sc.value < 0x20, c != "\r", c != "\t", c != "\n" {
            controller.reset()
            return Unmanaged.passUnretained(event)
        }

        lastScreen = controller.screen
        let result = controller.keyTyped(c)
        switch result {
        case .pass:
            return Unmanaged.passUnretained(event)
        case .replace(let edit):
            if edit.backspaces > 0 { _targetBundleID = resolveTarget(event) }
            send(edit, proxy: proxy)
            return nil
        case .passAfter(let edit):
            if edit.backspaces > 0 { _targetBundleID = resolveTarget(event) }
            send(edit, proxy: proxy)
            return Unmanaged.passUnretained(event)
        }
    }

    private func isNavigationKey(_ k: Int) -> Bool {
        switch k {
        case kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow, kVK_Home, kVK_End, kVK_PageUp,
             kVK_PageDown, kVK_ForwardDelete, kVK_Escape, kVK_Help:
            return true
        case kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12:
            return true
        default:
            return false
        }
    }

    private func handleFlags(_ event: CGEvent) {
        guard let target = cfgSwitchKey.modifiers else { return }
        let all: CGEventFlags = [.maskControl, .maskShift, .maskCommand, .maskAlternate]
        let mods = event.flags.intersection(all)
        if mods == target {
            switchArmed = true
        } else if switchArmed && target.contains(mods) {
            // Nhả phím đầu tiên của tổ hợp (không gõ phím nào khác xen giữa) -> chuyển ngay
            switchArmed = false
            DispatchQueue.main.async { self.onToggle?() }
        } else {
            switchArmed = false
        }
    }

    // MARK: Gửi phím

    private func post(_ e: CGEvent, _ proxy: CGEventTapProxy) {
        e.setIntegerValueField(.eventSourceUserData, value: marker)
        e.tapPostEvent(proxy)
    }

    /// Khoảng nghỉ (micro giây) giữa các phím tự gửi. Gửi dồn dập nhiều phím xoá lùi liền nhau làm
    /// một số ứng dụng (Electron/Chromium, Word…) bỏ mất một phím, ví dụ "màn" thành "maàn".
    private let stepDelay: useconds_t = 3000

    /// Đang gửi cho ô tìm kiếm chậm (xem slowSearchApps).
    private var slowTarget = false

    private func pace() {
        let d = slowTarget ? max(stepDelay, 15000) : stepDelay
        if d > 0 { usleep(d) }
    }

    private func sendBackspaces(_ n: Int, _ proxy: CGEventTapProxy) {
        for _ in 0..<n {
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Delete), keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Delete), keyDown: false)
            else { continue }
            down.flags = []
            up.flags = []
            post(down, proxy)
            post(up, proxy)
            pace()
        }
    }

    /// Mã phím gắn cho sự kiện gõ ký tự Unicode. KHÔNG dùng 0 (phím A): khi người dùng còn đang giữ
    /// phím A thật (gõ nhanh, "va" + f), ứng dụng Chromium/Electron bỏ qua sự kiện trùng mã phím đang giữ,
    /// làm mất ký tự và xoá thừa chữ trước đó.
    /// kVK_ISO_Section: phím có thật nhưng không có trên bàn phím ANSI, nên không bao giờ đang bị giữ.
    private let unicodeKeyCode: CGKeyCode = 10

    /// Gửi chuỗi, mỗi ký tự (grapheme) một cặp sự kiện phím riêng.
    /// Nhiều ứng dụng (ngoài trình duyệt) chỉ nhận ký tự đầu tiên nếu một sự kiện chứa nhiều ký tự,
    /// ví dụ "ặt" bị mất chữ "t" khi gõ "mặt".
    private func sendText(_ text: String, _ proxy: CGEventTapProxy, paceText: Bool = true) {
        for ch in text {
            var units = Array(String(ch).utf16)
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: unicodeKeyCode, keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: unicodeKeyCode, keyDown: false)
            else { return }
            down.flags = []
            up.flags = []
            down.keyboardSetUnicodeString(stringLength: units.count, unicodeString: &units)
            up.keyboardSetUnicodeString(stringLength: units.count, unicodeString: &units)
            post(down, proxy)
            post(up, proxy)
            if paceText { pace() }
        }
    }

    /// Thay chữ trực tiếp qua Accessibility (không gửi phím). Dùng cho ô tìm kiếm hệ thống: ở đó phím xoá
    /// đầu tiên bị dùng để tắt phần gợi ý mờ sau con trỏ, nên xoá lùi luôn thiếu một ký tự.
    /// Trả về false nếu không làm được (khi đó gửi phím như bình thường).
    private func replaceViaAX(_ edit: TextEdit) -> Bool {
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, 0.05)
        var el: CFTypeRef?
        guard AXUIElementCopyAttributeValue(sys, kAXFocusedUIElementAttribute as CFString, &el) == .success,
              let e = el, CFGetTypeID(e) == AXUIElementGetTypeID() else { return false }
        let ax = e as! AXUIElement
        AXUIElementSetMessagingTimeout(ax, 0.05)
        var rv: CFTypeRef?
        var cur = CFRange()
        guard AXUIElementCopyAttributeValue(ax, kAXSelectedTextRangeAttribute as CFString, &rv) == .success,
              let r = rv, AXValueGetValue(r as! AXValue, .cfRange, &cur), cur.length == 0 else { return false }
        var vv: CFTypeRef?
        guard AXUIElementCopyAttributeValue(ax, kAXValueAttribute as CFString, &vv) == .success,
              let value = vv as? String else { return false }
        // Vị trí tính theo UTF-16
        let utf16 = Array(value.utf16)
        let old = String(lastScreen.suffix(edit.backspaces))
        let delUnits = old.utf16.count
        guard cur.location <= utf16.count, cur.location >= delUnits else { return false }
        // Kiểm tra ô nhập đúng là đang chứa chữ cần thay (ứng dụng đã xử lý hết các phím trước)
        let before = String(utf16CodeUnits: Array(utf16[(cur.location - delUnits)..<cur.location]), count: delUnits)
        guard before == old else { return false }
        var newRange = CFRange(location: cur.location - delUnits, length: delUnits)
        guard let sel = AXValueCreate(.cfRange, &newRange),
              AXUIElementSetAttributeValue(ax, kAXSelectedTextRangeAttribute as CFString, sel) == .success
        else { return false }
        guard AXUIElementSetAttributeValue(ax, kAXSelectedTextAttribute as CFString, edit.text as CFString) == .success
        else { return false }
        return true
    }

    /// Chữ hiển thị trước phím hiện tại (gán trong handleLocked trước khi gọi controller.keyTyped).
    private var lastScreen = ""

    private func send(_ edit: TextEdit, proxy: CGEventTapProxy) {
        var bs = edit.backspaces
        let target = _targetBundleID.isEmpty ? _frontBundleID : _targetBundleID
        // (không gọi isChromiumBased từ luồng tap: bộ nhớ đệm của nó chỉ dùng trên main thread)
        let targetChromium = target == _frontBundleID && _frontIsChromium
        slowTarget = Self.slowSearchApps.contains(target)
        if slowTarget && bs > 0 && replaceViaAX(edit) { return }
        if bs > 0 && cfgFixAutocomplete && !slowTarget
            && (cfgFixApps.contains(target) || targetChromium || Self.autocompleteApps.contains(target)) {
            // Sửa lỗi gợi ý (autocomplete) trên thanh địa chỉ trình duyệt/Excel:
            // gõ một ký tự giả để thay thế phần gợi ý đang được bôi đen, rồi xoá nó.
            sendText("\u{202F}", proxy)
            bs += 1
        }
        sendBackspaces(bs, proxy)
        // Ký tự cuối cùng không cần nghỉ thêm (phím thật tiếp theo vẫn xếp hàng sau)
        if !edit.text.isEmpty {
            if edit.text.count > 1 { sendText(String(edit.text.dropLast()), proxy) }
            sendText(String(edit.text.last!), proxy, paceText: false)
        }
    }
}
