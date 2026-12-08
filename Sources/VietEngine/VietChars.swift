import Foundation

/// Dấu phụ của nguyên âm (mũ, trăng, móc).
public enum Mod: UInt8, Sendable {
    case none, hat, breve, horn
}

/// Thanh điệu. Thứ tự giống UniKey: Tone0..Tone5.
public enum Tone: Int, Sendable, CaseIterable {
    case none = 0, sac = 1, huyen = 2, hoi = 3, nga = 4, nang = 5
}

/// Một chữ cái trong từ đang gõ.
public struct VLetter: Equatable, Sendable {
    /// Chữ cơ sở viết thường ('a'...'z') hoặc ký tự bất kỳ khác (không phải chữ tiếng Việt).
    public var base: Character
    public var mod: Mod = .none
    public var stroke: Bool = false // đ
    public var upper: Bool = false

    public init(base: Character, mod: Mod = .none, stroke: Bool = false, upper: Bool = false) {
        self.base = base
        self.mod = mod
        self.stroke = stroke
        self.upper = upper
    }

    public var isVowel: Bool { VietChars.vowelBases.contains(base) }
    public var isAsciiLetter: Bool { base.isASCII && base.isLetter }
}

public enum VietChars {
    public static let vowelBases: Set<Character> = ["a", "e", "i", "o", "u", "y"]

    /// Bảng nguyên âm: khoá "base+mod" -> chuỗi 6 ký tự theo thứ tự Tone0..Tone5.
    static let vowelTable: [String: [Character]] = {
        let rows: [(String, String)] = [
            ("a0", "aáàảãạ"), ("a2", "ăắằẳẵặ"), ("a1", "âấầẩẫậ"),
            ("e0", "eéèẻẽẹ"), ("e1", "êếềểễệ"),
            ("i0", "iíìỉĩị"),
            ("o0", "oóòỏõọ"), ("o1", "ôốồổỗộ"), ("o3", "ơớờởỡợ"),
            ("u0", "uúùủũụ"), ("u3", "ưứừửữự"),
            ("y0", "yýỳỷỹỵ"),
        ]
        var d: [String: [Character]] = [:]
        for (k, v) in rows { d[k] = Array(v) }
        return d
    }()

    static func key(_ base: Character, _ mod: Mod) -> String { "\(base)\(mod.rawValue)" }

    public struct Decomposed: Equatable, Sendable {
        public var letter: VLetter
        public var tone: Tone
    }

    /// Ký tự Unicode dựng sẵn -> (chữ, thanh).
    static let decomposeTable: [Character: Decomposed] = {
        var d: [Character: Decomposed] = [:]
        for (k, chars) in vowelTable {
            let base = k.first!
            let mod = Mod(rawValue: UInt8(String(k.last!))!)!
            for (i, c) in chars.enumerated() {
                let tone = Tone(rawValue: i)!
                d[c] = Decomposed(letter: VLetter(base: base, mod: mod), tone: tone)
                let up = Character(String(c).uppercased())
                d[up] = Decomposed(letter: VLetter(base: base, mod: mod, upper: true), tone: tone)
            }
        }
        d["đ"] = Decomposed(letter: VLetter(base: "d", stroke: true), tone: .none)
        d["Đ"] = Decomposed(letter: VLetter(base: "d", stroke: true, upper: true), tone: .none)
        return d
    }()

    /// Ghép chữ + thanh thành ký tự Unicode dựng sẵn.
    public static func compose(_ l: VLetter, tone: Tone = .none) -> Character {
        var c: Character
        if l.base == "d" && l.stroke {
            c = "đ"
        } else if let row = vowelTable[key(l.base, l.mod)] {
            c = row[tone.rawValue]
        } else if let row = vowelTable[key(l.base, .none)] {
            c = row[tone.rawValue]
        } else {
            c = l.base
        }
        if l.upper { c = Character(String(c).uppercased()) }
        return c
    }

    /// Phân tích ký tự thành chữ + thanh. Ký tự ASCII trả về chữ thường/hoa tương ứng.
    public static func decompose(_ c: Character) -> Decomposed? {
        if let d = decomposeTable[c] { return d }
        // Chuẩn hoá các dạng tổ hợp về dựng sẵn.
        let pre = Character(String(c).precomposedStringWithCanonicalMapping)
        if pre != c, let d = decomposeTable[pre] { return d }
        if c.isASCII && c.isLetter {
            let lower = Character(c.lowercased())
            return Decomposed(letter: VLetter(base: lower, upper: c.isUppercase), tone: .none)
        }
        return nil
    }

    /// Có phải ký tự tiếng Việt (chữ cái Latin cơ bản hoặc chữ có dấu tiếng Việt)?
    public static func isVietLetter(_ c: Character) -> Bool {
        decompose(c) != nil
    }

    /// Bỏ toàn bộ dấu (kể cả mũ/móc/trăng, đ -> d).
    public static func stripAll(_ s: String) -> String {
        var out = ""
        for c in s {
            if let d = decomposeTable[c] {
                out.append(d.letter.upper ? Character(String(d.letter.base).uppercased()) : d.letter.base)
            } else {
                out.append(c)
            }
        }
        return out
    }
}
