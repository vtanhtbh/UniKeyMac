import Foundation

/// Hành động của một phím (tên giống file keymap của UniKey).
public enum KeyAction: String, CaseIterable, Sendable {
    case tone0 = "Tone0", tone1 = "Tone1", tone2 = "Tone2", tone3 = "Tone3", tone4 = "Tone4", tone5 = "Tone5"
    case roofAll = "Roof-All", roofA = "Roof-A", roofE = "Roof-E", roofO = "Roof-O"
    case hookBowl = "Hook-Bowl", hook = "Hook", bowl = "Bowl"
    case dMark = "D-Mark"
    case charUHorn = "Ư", charOHorn = "Ơ"

    public var displayName: String {
        switch self {
        case .tone0: return "Xoá dấu thanh"
        case .tone1: return "Dấu sắc"
        case .tone2: return "Dấu huyền"
        case .tone3: return "Dấu hỏi"
        case .tone4: return "Dấu ngã"
        case .tone5: return "Dấu nặng"
        case .roofAll: return "Dấu mũ (â, ê, ô)"
        case .roofA: return "Dấu mũ chữ a (â)"
        case .roofE: return "Dấu mũ chữ e (ê)"
        case .roofO: return "Dấu mũ chữ o (ô)"
        case .hookBowl: return "Dấu móc/trăng (ư, ơ, ă)"
        case .hook: return "Dấu móc (ư, ơ)"
        case .bowl: return "Dấu trăng (ă)"
        case .dMark: return "Dấu gạch (đ)"
        case .charUHorn: return "Ký tự ư"
        case .charOHorn: return "Ký tự ơ"
        }
    }
}

public enum InputMethodKind: String, CaseIterable, Sendable {
    case telex, vni, viqr, simpleTelex, custom

    public var displayName: String {
        switch self {
        case .telex: return "Telex"
        case .vni: return "VNI"
        case .viqr: return "VIQR"
        case .simpleTelex: return "Simple Telex"
        case .custom: return "Tự định nghĩa"
        }
    }
}

public struct InputMethod: Sendable {
    public var kind: InputMethodKind
    /// Phím (chữ thường) -> hành động.
    public var map: [Character: KeyAction]
    /// Telex: phím "w" đứng riêng tạo ư.
    public var standaloneW: Bool

    public static let telexMap: [Character: KeyAction] = [
        "z": .tone0, "s": .tone1, "f": .tone2, "r": .tone3, "x": .tone4, "j": .tone5,
        "w": .hookBowl, "a": .roofA, "e": .roofE, "o": .roofO, "d": .dMark,
        "[": .charOHorn, "]": .charUHorn,
    ]
    public static let simpleTelexMap: [Character: KeyAction] = [
        "z": .tone0, "s": .tone1, "f": .tone2, "r": .tone3, "x": .tone4, "j": .tone5,
        "w": .hookBowl, "a": .roofA, "e": .roofE, "o": .roofO, "d": .dMark,
    ]
    public static let vniMap: [Character: KeyAction] = [
        "0": .tone0, "1": .tone1, "2": .tone2, "3": .tone3, "4": .tone4, "5": .tone5,
        "6": .roofAll, "7": .hook, "8": .bowl, "9": .dMark,
    ]
    public static let viqrMap: [Character: KeyAction] = [
        "0": .tone0, "'": .tone1, "`": .tone2, "?": .tone3, "~": .tone4, ".": .tone5,
        "^": .roofAll, "+": .hook, "*": .hook, "(": .bowl, "d": .dMark,
    ]

    public init(kind: InputMethodKind, customMap: [Character: KeyAction] = [:]) {
        self.kind = kind
        switch kind {
        case .telex: map = Self.telexMap; standaloneW = true
        case .simpleTelex: map = Self.simpleTelexMap; standaloneW = false
        case .vni: map = Self.vniMap; standaloneW = false
        case .viqr: map = Self.viqrMap; standaloneW = false
        case .custom: map = customMap; standaloneW = false
        }
    }

    public func action(for c: Character) -> KeyAction? {
        if let a = map[c] { return a }
        let lower = Character(c.lowercased())
        if lower != c, lower.isLetter { return map[lower] }
        // Telex: '{' '}' là dạng shift của '[' ']'
        if kind == .telex {
            if c == "{" { return .charOHorn }
            if c == "}" { return .charUHorn }
        }
        return nil
    }

    // MARK: - File keymap (định dạng UniKey)

    /// Đọc file keymap kiểu UniKey: "KEY = Action", dòng bắt đầu bằng ';' là chú thích.
    public static func parseKeymap(_ text: String) -> [Character: KeyAction] {
        var m: [Character: KeyAction] = [:]
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix(";") { continue }
            guard let eq = line.lastIndex(of: "=") else { continue }
            let k = line[..<eq].trimmingCharacters(in: .whitespaces)
            let v = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            guard k.count == 1, let ch = k.first, let act = KeyAction(rawValue: v) else { continue }
            m[Character(ch.lowercased())] = act
        }
        return m
    }

    public static func serializeKeymap(_ m: [Character: KeyAction]) -> String {
        var s = "; This is UniKey user-defined key mapping file, generated from UniKeyMac\n\n"
        let order = KeyAction.allCases
        for (k, v) in m.sorted(by: { (order.firstIndex(of: $0.value)!, $0.key) < (order.firstIndex(of: $1.value)!, $1.key) }) {
            s += "\(String(k).uppercased()) = \(v.rawValue)\n"
        }
        return s
    }
}
