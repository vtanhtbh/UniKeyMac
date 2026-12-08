import Foundation

/// Thao tác cần gửi tới ứng dụng: xoá lùi n ký tự rồi gõ chuỗi.
public struct TextEdit: Equatable, Sendable {
    public var backspaces: Int
    public var text: String
    public init(backspaces: Int, text: String) {
        self.backspaces = backspaces
        self.text = text
    }
    public var isEmpty: Bool { backspaces == 0 && text.isEmpty }
}

public enum KeyResult: Equatable, Sendable {
    /// Cho phím đi qua bình thường.
    case pass
    /// Chặn phím gốc, gửi thao tác thay thế.
    case replace(TextEdit)
    /// Gửi thao tác rồi cho phím gốc đi qua (phím ngắt từ).
    case passAfter(TextEdit)
}

/// Bảng gõ tắt.
public struct MacroTable: Sendable {
    public private(set) var items: [(key: String, value: String)] = []
    private var exact: [String: String] = [:]
    private var lower: [String: String] = [:]

    public init() {}

    public init(items: [(String, String)]) {
        for (k, v) in items { set(k, v) }
    }

    public var isEmpty: Bool { items.isEmpty }

    public mutating func set(_ key: String, _ value: String) {
        let k = key.trimmingCharacters(in: .whitespaces)
        guard !k.isEmpty else { return }
        if let i = items.firstIndex(where: { $0.key == k }) {
            items[i].value = value
        } else {
            items.append((k, value))
        }
        rebuild()
    }

    public mutating func remove(_ key: String) {
        items.removeAll { $0.key == key }
        rebuild()
    }

    private mutating func rebuild() {
        exact = [:]
        lower = [:]
        for (k, v) in items {
            exact[k] = v
            if lower[k.lowercased()] == nil { lower[k.lowercased()] = v }
        }
    }

    public func lookup(_ word: String, autoUpcase: Bool) -> String? {
        if let v = exact[word] { return v }
        guard autoUpcase, let v = lower[word.lowercased()] else { return nil }
        let letters = word.filter { $0.isLetter }
        if letters.count > 1 && letters.allSatisfy({ $0.isUppercase }) {
            return v.uppercased()
        }
        if let f = word.first, f.isUppercase, let vf = v.first {
            return String(vf).uppercased() + v.dropFirst()
        }
        return v
    }

    // Định dạng file: mỗi dòng "khoá:nội dung", dòng bắt đầu bằng ';' là chú thích.
    public static func parse(_ text: String) -> MacroTable {
        var t = MacroTable()
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = String(raw)
            if line.hasPrefix(";") || line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            guard let colon = line.firstIndex(of: ":") else { continue }
            let k = String(line[..<colon])
            let v = String(line[line.index(after: colon)...])
            t.set(k, v)
        }
        return t
    }

    public func serialize() -> String {
        var s = ";DO NOT DELETE THIS LINE*** version=1 ***\n"
        for (k, v) in items { s += "\(k):\(v)\n" }
        return s
    }
}

/// Điều phối gõ: nhận phím, gọi engine, tính thao tác cần gửi.
public final class TypingController {
    public let engine = Engine()
    public var charset: Charset = .unicode
    public var vietnamese = true { didSet { reset() } }
    public var autoRestore = true
    public var macroEnabled = false
    public var macroInEnglish = false
    public var autoUpcaseMacro = true
    public var macros = MacroTable()

    /// Chuỗi (đã mã hoá theo bảng mã) đang hiển thị của từ hiện tại.
    public private(set) var screen = ""

    public init() {}

    private var trackingWords: Bool { vietnamese || (macroEnabled && macroInEnglish) }

    public func reset() {
        engine.reset()
        screen = ""
    }

    /// Phím ký tự thường.
    public func keyTyped(_ c: Character) -> KeyResult {
        guard trackingWords else { return .pass }
        engine.vietnameseMode = vietnamese
        if engine.isWordKey(c) {
            engine.process(c)
            let newOut = CharsetConverter.encode(engine.render(), to: charset)
            let edit = Self.diff(screen, newOut)
            screen = newOut
            if edit.backspaces == 0 && edit.text == String(c) { return .pass }
            return .replace(edit)
        }
        return wordBreak()
    }

    /// Kết thúc từ (dấu cách, Enter, Tab, dấu câu...). Áp dụng gõ tắt hoặc khôi phục phím.
    public func wordBreak() -> KeyResult {
        defer { reset() }
        guard trackingWords, !engine.isEmpty else { return .pass }
        var target: String?
        if vietnamese && engine.finalizeWord() {
            target = CharsetConverter.encode(engine.render(), to: charset)
        }
        if macroEnabled && (vietnamese || macroInEnglish) {
            let word = engine.render()
            if let rep = macros.lookup(word, autoUpcase: autoUpcaseMacro)
                ?? (engine.rawKeys != word ? macros.lookup(engine.rawKeys, autoUpcase: autoUpcaseMacro) : nil) {
                target = CharsetConverter.encode(rep, to: charset)
            }
        }
        if target == nil && vietnamese && autoRestore && engine.shouldRestore {
            target = CharsetConverter.encode(engine.rawKeys, to: charset)
        }
        guard let t = target else { return .pass }
        let edit = Self.diff(screen, t)
        return edit.isEmpty ? .pass : .passAfter(edit)
    }

    /// Phím xoá lùi.
    public func backspace() -> KeyResult {
        guard !screen.isEmpty else { reset(); return .pass }
        var s = screen
        s.removeLast()
        if s.isEmpty { reset(); return .pass }
        let uni = CharsetConverter.decode(s, from: charset)
        if engine.load(word: uni) {
            screen = s
        } else {
            reset()
        }
        return .pass
    }

    public static func diff(_ old: String, _ new: String) -> TextEdit {
        let o = Array(old), n = Array(new)
        var p = 0
        while p < o.count && p < n.count && o[p] == n[p] && o[p].unicodeScalars.elementsEqual(n[p].unicodeScalars) {
            p += 1
        }
        return TextEdit(backspaces: o.count - p, text: String(n[p...]))
    }
}
