import AppKit
import Combine
import ServiceManagement
import VietEngine

enum SwitchKey: String, CaseIterable {
    case ctrlShift, cmdShift, ctrlOption, optionZ

    var displayName: String {
        switch self {
        case .ctrlShift: return "Ctrl + Shift"
        case .cmdShift: return "⌘ + Shift"
        case .ctrlOption: return "Ctrl + Option"
        case .optionZ: return "Option + Z"
        }
    }

    var modifiers: CGEventFlags? {
        switch self {
        case .ctrlShift: return [.maskControl, .maskShift]
        case .cmdShift: return [.maskCommand, .maskShift]
        case .ctrlOption: return [.maskControl, .maskAlternate]
        case .optionZ: return nil
        }
    }
}

/// Toàn bộ cấu hình, lưu bằng UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = UserDefaults.standard

    static let defaultFixApps: [String] = [
        "com.google.Chrome", "com.google.Chrome.canary", "com.apple.Safari", "com.apple.SafariTechnologyPreview",
        "org.mozilla.firefox", "com.microsoft.edgemac", "com.brave.Browser", "company.thebrowser.Browser",
        "com.operasoftware.Opera", "com.vivaldi.Vivaldi", "com.coccoc.Coccoc", "org.chromium.Chromium",
        "com.microsoft.Excel",
    ]

    static let defaultKeymap = """
        ; This is UniKey user-defined key mapping file, generated from UniKey (Windows)

        Z = Tone0
        S = Tone1
        F = Tone2
        R = Tone3
        X = Tone4
        J = Tone5
        W = Hook-Bowl
        A = Roof-A
        E = Roof-E
        O = Roof-O
        D = D-Mark
        """

    @Published var vietnamese: Bool { didSet { d.set(vietnamese, forKey: "vietnamese") } }
    @Published var inputMethod: InputMethodKind { didSet { d.set(inputMethod.rawValue, forKey: "inputMethod") } }
    @Published var charset: Charset { didSet { d.set(charset.rawValue, forKey: "charset") } }
    @Published var switchKey: SwitchKey { didSet { d.set(switchKey.rawValue, forKey: "switchKey") } }
    @Published var spellCheck: Bool { didSet { d.set(spellCheck, forKey: "spellCheck") } }
    @Published var autoRestore: Bool { didSet { d.set(autoRestore, forKey: "autoRestore") } }
    @Published var modernStyle: Bool { didSet { d.set(modernStyle, forKey: "modernStyle") } }
    @Published var freeMarking: Bool { didSet { d.set(freeMarking, forKey: "freeMarking") } }
    @Published var macroEnabled: Bool { didSet { d.set(macroEnabled, forKey: "macroEnabled") } }
    @Published var macroInEnglish: Bool { didSet { d.set(macroInEnglish, forKey: "macroInEnglish") } }
    @Published var autoUpcaseMacro: Bool { didSet { d.set(autoUpcaseMacro, forKey: "autoUpcaseMacro") } }
    @Published var perAppMode: Bool { didSet { d.set(perAppMode, forKey: "perAppMode") } }
    @Published var beepOnSwitch: Bool { didSet { d.set(beepOnSwitch, forKey: "beepOnSwitch") } }
    @Published var vietUI: Bool { didSet { d.set(vietUI, forKey: "vietUI") } }
    @Published var showDialogAtStartup: Bool { didSet { d.set(showDialogAtStartup, forKey: "showDialogAtStartup") } }
    @Published var fixAutocomplete: Bool { didSet { d.set(fixAutocomplete, forKey: "fixAutocomplete") } }
    @Published var fixApps: [String] { didSet { d.set(fixApps, forKey: "fixApps") } }
    @Published var excludedApps: [String] { didSet { d.set(excludedApps, forKey: "excludedApps") } }
    @Published var clipboardHotkey: Bool { didSet { d.set(clipboardHotkey, forKey: "clipboardHotkey") } }
    @Published var customKeymap: String { didSet { d.set(customKeymap, forKey: "customKeymap") } }
    @Published var convFrom: Charset { didSet { d.set(convFrom.rawValue, forKey: "convFrom") } }
    @Published var convTo: Charset { didSet { d.set(convTo.rawValue, forKey: "convTo") } }
    @Published var convLower: Bool { didSet { d.set(convLower, forKey: "convLower") } }
    @Published var convUpper: Bool { didSet { d.set(convUpper, forKey: "convUpper") } }
    @Published var convRemoveTones: Bool { didSet { d.set(convRemoveTones, forKey: "convRemoveTones") } }
    @Published var macros: MacroTable { didSet { saveMacros() } }
    @Published var autoCheckUpdates: Bool { didSet { d.set(autoCheckUpdates, forKey: "autoCheckUpdates") } }

    /// Lần kiểm tra cập nhật gần nhất.
    var lastUpdateCheck: Date? {
        get { d.object(forKey: "lastUpdateCheck") as? Date }
        set { d.set(newValue, forKey: "lastUpdateCheck") }
    }

    /// Phiên bản người dùng chọn "Bỏ qua bản này".
    var skippedVersion: String {
        get { d.string(forKey: "skippedVersion") ?? "" }
        set { d.set(newValue, forKey: "skippedVersion") }
    }

    /// Trạng thái bật/tắt theo từng ứng dụng.
    var perAppStates: [String: Bool] {
        get { d.dictionary(forKey: "perAppStates") as? [String: Bool] ?? [:] }
        set { d.set(newValue, forKey: "perAppStates") }
    }

    private init() {
        let ud = UserDefaults.standard
        func b(_ k: String, _ def: Bool) -> Bool { ud.object(forKey: k) == nil ? def : ud.bool(forKey: k) }
        vietnamese = b("vietnamese", true)
        inputMethod = InputMethodKind(rawValue: d.string(forKey: "inputMethod") ?? "") ?? .telex
        charset = Charset(rawValue: d.string(forKey: "charset") ?? "") ?? .unicode
        switchKey = SwitchKey(rawValue: d.string(forKey: "switchKey") ?? "") ?? .ctrlShift
        spellCheck = b("spellCheck", true)
        autoRestore = b("autoRestore", true)
        modernStyle = b("modernStyle", true)
        freeMarking = b("freeMarking", true)
        macroEnabled = b("macroEnabled", false)
        macroInEnglish = b("macroInEnglish", false)
        autoUpcaseMacro = b("autoUpcaseMacro", true)
        perAppMode = b("perAppMode", false)
        beepOnSwitch = b("beepOnSwitch", false)
        vietUI = b("vietUI", true)
        showDialogAtStartup = b("showDialogAtStartup", false)
        fixAutocomplete = b("fixAutocomplete", true)
        fixApps = d.stringArray(forKey: "fixApps") ?? Self.defaultFixApps
        excludedApps = d.stringArray(forKey: "excludedApps") ?? []
        clipboardHotkey = b("clipboardHotkey", true)
        customKeymap = d.string(forKey: "customKeymap") ?? Self.defaultKeymap
        convFrom = Charset(rawValue: d.string(forKey: "convFrom") ?? "") ?? .tcvn3
        convTo = Charset(rawValue: d.string(forKey: "convTo") ?? "") ?? .unicode
        convLower = b("convLower", false)
        convUpper = b("convUpper", false)
        convRemoveTones = b("convRemoveTones", false)
        autoCheckUpdates = b("autoCheckUpdates", true)
        macros = MacroTable()
        macros = loadMacros()
    }

    // MARK: Gõ tắt (file)

    static var supportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("UniKeyMac", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var macroFile: URL { supportDir.appendingPathComponent("ukmacro.txt") }

    private func loadMacros() -> MacroTable {
        guard let s = try? String(contentsOf: Self.macroFile, encoding: .utf8) else { return MacroTable() }
        return MacroTable.parse(s)
    }

    private func saveMacros() {
        try? macros.serialize().write(to: Self.macroFile, atomically: true, encoding: .utf8)
    }

    // MARK: Khởi động cùng hệ thống

    /// Đọc trạng thái SMAppService là một lời gọi XPC đồng bộ – chỉ đọc một lần rồi lưu lại,
    /// không gọi mỗi lần SwiftUI vẽ lại giao diện.
    private lazy var cachedLaunchAtLogin: Bool = SMAppService.mainApp.status == .enabled

    var launchAtLogin: Bool {
        get { cachedLaunchAtLogin }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("UniKeyMac: launch at login error: \(error)")
            }
            objectWillChange.send()
            cachedLaunchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    func makeInputMethod() -> InputMethod {
        InputMethod(kind: inputMethod, customMap: InputMethod.parseKeymap(customKeymap))
    }
}

/// Chuỗi giao diện song ngữ.
func L(_ vi: String, _ en: String) -> String {
    AppSettings.shared.vietUI ? vi : en
}
