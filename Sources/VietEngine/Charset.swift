import Foundation

/// Bảng mã tiếng Việt.
public enum Charset: String, CaseIterable, Sendable {
    case unicode, unicodeComposite, tcvn3, vniWindows, viqr, viscii, cp1258, utf8Literal, ncrDecimal, ncrHex, cString

    public var displayName: String {
        switch self {
        case .unicode: return "Unicode"
        case .unicodeComposite: return "Unicode tổ hợp"
        case .tcvn3: return "TCVN3 (ABC)"
        case .vniWindows: return "VNI Windows"
        case .viqr: return "VIQR"
        case .viscii: return "VISCII"
        case .cp1258: return "Vietnamese locale CP 1258"
        case .utf8Literal: return "UTF-8 Literal"
        case .ncrDecimal: return "NCR Decimal"
        case .ncrHex: return "NCR Hex"
        case .cString: return "Unicode C String"
        }
    }

    /// Các bảng mã dùng được khi gõ.
    public static let typingCharsets: [Charset] = [.unicode, .tcvn3, .vniWindows, .viqr, .unicodeComposite]
}

public enum CharsetConverter {
    // MARK: Bảng TCVN3 (ABC) – chữ thường
    static let tcvn3Lower: [(Character, UInt8)] = [
        ("à", 0xB5), ("ả", 0xB6), ("ã", 0xB7), ("á", 0xB8), ("ạ", 0xB9),
        ("ă", 0xA8), ("ằ", 0xBB), ("ẳ", 0xBC), ("ẵ", 0xBD), ("ắ", 0xBE), ("ặ", 0xC6),
        ("â", 0xA9), ("ầ", 0xC7), ("ẩ", 0xC8), ("ẫ", 0xC9), ("ấ", 0xCA), ("ậ", 0xCB),
        ("đ", 0xAE),
        ("è", 0xCC), ("ẻ", 0xCE), ("ẽ", 0xCF), ("é", 0xD0), ("ẹ", 0xD1),
        ("ê", 0xAA), ("ề", 0xD2), ("ể", 0xD3), ("ễ", 0xD4), ("ế", 0xD5), ("ệ", 0xD6),
        ("ì", 0xD7), ("ỉ", 0xD8), ("ĩ", 0xDC), ("í", 0xDD), ("ị", 0xDE),
        ("ò", 0xDF), ("ỏ", 0xE1), ("õ", 0xE2), ("ó", 0xE3), ("ọ", 0xE4),
        ("ô", 0xAB), ("ồ", 0xE5), ("ổ", 0xE6), ("ỗ", 0xE7), ("ố", 0xE8), ("ộ", 0xE9),
        ("ơ", 0xAC), ("ờ", 0xEA), ("ở", 0xEB), ("ỡ", 0xEC), ("ớ", 0xED), ("ợ", 0xEE),
        ("ù", 0xEF), ("ủ", 0xF1), ("ũ", 0xF2), ("ú", 0xF3), ("ụ", 0xF4),
        ("ư", 0xAD), ("ừ", 0xF5), ("ử", 0xF6), ("ữ", 0xF7), ("ứ", 0xF8), ("ự", 0xF9),
        ("ỳ", 0xFA), ("ỷ", 0xFB), ("ỹ", 0xFC), ("ý", 0xFD), ("ỵ", 0xFE),
    ]
    static let tcvn3Upper: [(Character, UInt8)] = [
        ("Ă", 0xA1), ("Â", 0xA2), ("Ê", 0xA3), ("Ô", 0xA4), ("Ơ", 0xA5), ("Ư", 0xA6), ("Đ", 0xA7),
    ]

    // MARK: Bảng VISCII
    static let visciiTable: [(Character, UInt8)] = [
        ("Ẳ", 0x02), ("Ẵ", 0x05), ("Ẫ", 0x06), ("Ỷ", 0x14), ("Ỹ", 0x19), ("Ỵ", 0x1E),
        ("Ạ", 0x80), ("Ắ", 0x81), ("Ằ", 0x82), ("Ặ", 0x83), ("Ấ", 0x84), ("Ầ", 0x85), ("Ẩ", 0x86), ("Ậ", 0x87),
        ("Ẽ", 0x88), ("Ẹ", 0x89), ("Ế", 0x8A), ("Ề", 0x8B), ("Ể", 0x8C), ("Ễ", 0x8D), ("Ệ", 0x8E), ("Ố", 0x8F),
        ("Ồ", 0x90), ("Ổ", 0x91), ("Ỗ", 0x92), ("Ộ", 0x93), ("Ợ", 0x94), ("Ớ", 0x95), ("Ờ", 0x96), ("Ở", 0x97),
        ("Ị", 0x98), ("Ỏ", 0x99), ("Ọ", 0x9A), ("Ỉ", 0x9B), ("Ủ", 0x9C), ("Ũ", 0x9D), ("Ụ", 0x9E), ("Ỳ", 0x9F),
        ("Õ", 0xA0), ("ắ", 0xA1), ("ằ", 0xA2), ("ặ", 0xA3), ("ấ", 0xA4), ("ầ", 0xA5), ("ẩ", 0xA6), ("ậ", 0xA7),
        ("ẽ", 0xA8), ("ẹ", 0xA9), ("ế", 0xAA), ("ề", 0xAB), ("ể", 0xAC), ("ễ", 0xAD), ("ệ", 0xAE), ("ố", 0xAF),
        ("ồ", 0xB0), ("ổ", 0xB1), ("ỗ", 0xB2), ("Ỡ", 0xB3), ("Ơ", 0xB4), ("ộ", 0xB5), ("ờ", 0xB6), ("ở", 0xB7),
        ("ị", 0xB8), ("Ự", 0xB9), ("Ứ", 0xBA), ("Ừ", 0xBB), ("Ử", 0xBC), ("ơ", 0xBD), ("ớ", 0xBE), ("Ư", 0xBF),
        ("À", 0xC0), ("Á", 0xC1), ("Â", 0xC2), ("Ã", 0xC3), ("Ả", 0xC4), ("Ă", 0xC5), ("ẳ", 0xC6), ("ẵ", 0xC7),
        ("È", 0xC8), ("É", 0xC9), ("Ê", 0xCA), ("Ẻ", 0xCB), ("Ì", 0xCC), ("Í", 0xCD), ("Ĩ", 0xCE), ("ỳ", 0xCF),
        ("Đ", 0xD0), ("ứ", 0xD1), ("Ò", 0xD2), ("Ó", 0xD3), ("Ô", 0xD4), ("ạ", 0xD5), ("ỷ", 0xD6), ("ừ", 0xD7),
        ("ử", 0xD8), ("Ù", 0xD9), ("Ú", 0xDA), ("ỹ", 0xDB), ("ỵ", 0xDC), ("Ý", 0xDD), ("ỡ", 0xDE), ("ư", 0xDF),
        ("à", 0xE0), ("á", 0xE1), ("â", 0xE2), ("ã", 0xE3), ("ả", 0xE4), ("ă", 0xE5), ("ữ", 0xE6), ("ẫ", 0xE7),
        ("è", 0xE8), ("é", 0xE9), ("ê", 0xEA), ("ẻ", 0xEB), ("ì", 0xEC), ("í", 0xED), ("ĩ", 0xEE), ("ỉ", 0xEF),
        ("đ", 0xF0), ("ự", 0xF1), ("ò", 0xF2), ("ó", 0xF3), ("ô", 0xF4), ("õ", 0xF5), ("ỏ", 0xF6), ("ọ", 0xF7),
        ("ụ", 0xF8), ("ù", 0xF9), ("ú", 0xFA), ("ũ", 0xFB), ("ủ", 0xFC), ("ý", 0xFD), ("ợ", 0xFE), ("Ữ", 0xFF),
    ]

    // MARK: VNI Windows: chữ cơ sở + mã dấu
    /// mã dấu (thường, hoa) theo (dấu phụ, thanh)
    static func vniMark(mod: Mod, tone: Tone, upper: Bool) -> String {
        func b(_ lo: UInt8, _ up: UInt8) -> String { String(UnicodeScalar(upper ? up : lo)) }
        switch mod {
        case .none:
            switch tone {
            case .none: return ""
            case .sac: return b(0xF9, 0xD9)
            case .huyen: return b(0xF8, 0xD8)
            case .hoi: return b(0xFB, 0xDB)
            case .nga: return b(0xF5, 0xD5)
            case .nang: return b(0xEF, 0xCF)
            }
        case .hat:
            switch tone {
            case .none: return b(0xE2, 0xC2)
            case .sac: return b(0xE1, 0xC1)
            case .huyen: return b(0xE0, 0xC0)
            case .hoi: return b(0xE5, 0xC5)
            case .nga: return b(0xE3, 0xC3)
            case .nang: return b(0xE4, 0xC4)
            }
        case .breve:
            switch tone {
            case .none: return b(0xEA, 0xCA)
            case .sac: return b(0xE9, 0xC9)
            case .huyen: return b(0xE8, 0xC8)
            case .hoi: return b(0xFA, 0xDA)
            case .nga: return b(0xFC, 0xDC)
            case .nang: return b(0xEB, 0xCB)
            }
        case .horn:
            return vniMark(mod: .none, tone: tone, upper: upper)
        }
    }

    static func vniEncode(_ d: VietChars.Decomposed) -> String {
        let l = d.letter
        let up = l.upper
        func ch(_ lo: UInt8, _ hi: UInt8) -> String { String(UnicodeScalar(up ? hi : lo)) }
        if l.base == "d" && l.stroke { return ch(0xF1, 0xD1) }
        let baseStr = up ? String(l.base).uppercased() : String(l.base)
        // các ký tự đơn mã
        if l.base == "i" {
            switch d.tone {
            case .none: return baseStr
            case .sac: return ch(0xED, 0xCD)
            case .huyen: return ch(0xEC, 0xCC)
            case .hoi: return ch(0xE6, 0xC6)
            case .nga: return ch(0xF3, 0xD3)
            case .nang: return ch(0xF2, 0xD2)
            }
        }
        if l.base == "y" && d.tone == .nang { return ch(0xEE, 0xCE) }
        if l.mod == .horn {
            let b = l.base == "o" ? ch(0xF4, 0xD4) : ch(0xF6, 0xD6)
            return b + vniMark(mod: .none, tone: d.tone, upper: up)
        }
        return baseStr + vniMark(mod: l.mod, tone: d.tone, upper: up)
    }

    // MARK: Bảng tra
    struct Tables {
        var encode: [Character: String] = [:]
        var decode: [String: Character] = [:]
        var maxLen = 1
        mutating func add(_ c: Character, _ s: String, decodeOnly: Bool = false) {
            if !decodeOnly { encode[c] = s }
            if decode[s] == nil { decode[s] = c }
            maxLen = max(maxLen, s.unicodeScalars.count)
        }
    }

    static let allVietChars: [Character] = Array(VietChars.decomposeTable.keys)

    static let tcvn3Tables: Tables = {
        var t = Tables()
        for (c, b) in tcvn3Lower {
            t.add(c, String(UnicodeScalar(b)))
        }
        for (c, b) in tcvn3Upper { t.add(c, String(UnicodeScalar(b))) }
        // chữ hoa có thanh: TCVN3 không có, dùng mã chữ thường (font .VnTimeH hiển thị chữ hoa)
        for c in allVietChars where c.isUppercase && t.encode[c] == nil {
            let lower = Character(c.lowercased())
            if let s = t.encode[lower] { t.encode[c] = s }
        }
        return t
    }()

    static let visciiTables: Tables = {
        var t = Tables()
        for (c, b) in visciiTable { t.add(c, String(UnicodeScalar(b))) }
        return t
    }()

    static let vniTables: Tables = {
        var t = Tables()
        for c in allVietChars {
            let d = VietChars.decompose(c)!
            if d.letter.mod == .none && d.tone == .none && !d.letter.stroke { continue }
            t.add(c, vniEncode(d))
        }
        return t
    }()

    static let toneCombining: [Tone: Character] = [
        .sac: "\u{0301}", .huyen: "\u{0300}", .hoi: "\u{0309}", .nga: "\u{0303}", .nang: "\u{0323}",
    ]
    static let viqrTone: [Tone: Character] = [.sac: "'", .huyen: "`", .hoi: "?", .nga: "~", .nang: "."]
    static let viqrMod: [Mod: Character] = [.hat: "^", .breve: "(", .horn: "+"]

    // MARK: - Encode

    public static func encode(_ s: String, to cs: Charset) -> String {
        switch cs {
        case .unicode:
            return s.precomposedStringWithCanonicalMapping
        case .unicodeComposite:
            return compositeEncode(s, cp1258: false)
        case .cp1258:
            return compositeEncode(s, cp1258: true)
        case .tcvn3:
            return tableEncode(s, tcvn3Tables)
        case .vniWindows:
            return tableEncode(s, vniTables)
        case .viscii:
            return tableEncode(s, visciiTables)
        case .viqr:
            return viqrEncode(s)
        case .utf8Literal:
            return String(s.precomposedStringWithCanonicalMapping.utf8.map { cp1252Char($0) })
        case .ncrDecimal:
            return s.precomposedStringWithCanonicalMapping.unicodeScalars.map {
                $0.isASCII ? String($0) : "&#\($0.value);"
            }.joined()
        case .ncrHex:
            return s.precomposedStringWithCanonicalMapping.unicodeScalars.map {
                $0.isASCII ? String($0) : String(format: "&#x%X;", $0.value)
            }.joined()
        case .cString:
            return s.precomposedStringWithCanonicalMapping.unicodeScalars.map {
                $0.isASCII ? String($0) : String(format: "\\x%04X", $0.value)
            }.joined()
        }
    }

    static func tableEncode(_ s: String, _ t: Tables) -> String {
        var out = ""
        for c in s.precomposedStringWithCanonicalMapping {
            if let e = t.encode[c] { out += e } else { out.append(c) }
        }
        return out
    }

    static func compositeEncode(_ s: String, cp1258: Bool) -> String {
        var out = ""
        for c in s.precomposedStringWithCanonicalMapping {
            if let d = VietChars.decomposeTable[c], d.tone != .none {
                out.append(VietChars.compose(d.letter))
                out.unicodeScalars.append(contentsOf: toneCombining[d.tone]!.unicodeScalars)
            } else {
                out.append(c)
            }
        }
        _ = cp1258 // CP1258 trên Unicode tương đương dạng tổ hợp (chữ có mũ/móc dựng sẵn + dấu thanh tổ hợp)
        return out
    }

    static let viqrSpecial: Set<Character> = ["'", "`", "?", "~", ".", "^", "(", "+", "\\"]

    static func viqrEncode(_ s: String) -> String {
        var out = ""
        var afterVowel = false
        for c in s.precomposedStringWithCanonicalMapping {
            guard let d = VietChars.decomposeTable[c] else {
                // Thoát ký tự dấu câu đứng sau nguyên âm để không bị hiểu là dấu thanh
                if afterVowel && viqrSpecial.contains(c) { out.append("\\") }
                out.append(c)
                afterVowel = false
                continue
            }
            afterVowel = d.letter.isVowel
            let l = d.letter
            if l.stroke {
                out += l.upper ? "DD" : "dd"
                continue
            }
            out += l.upper ? String(l.base).uppercased() : String(l.base)
            if let m = viqrMod[l.mod] { out.append(m) }
            if let t = viqrTone[d.tone] { out.append(t) }
        }
        return out
    }

    // MARK: - Decode

    public static func decode(_ s: String, from cs: Charset) -> String {
        switch cs {
        case .unicode, .unicodeComposite, .cp1258:
            return s.precomposedStringWithCanonicalMapping
        case .tcvn3:
            return tableDecode(s, tcvn3Tables)
        case .vniWindows:
            return tableDecode(s, vniTables)
        case .viscii:
            return tableDecode(s, visciiTables)
        case .viqr:
            return viqrDecode(s)
        case .utf8Literal:
            var bytes: [UInt8] = []
            for sc in s.unicodeScalars {
                if let b = cp1252Byte(sc) { bytes.append(b) } else {
                    bytes.append(contentsOf: Array(String(sc).utf8))
                }
            }
            return String(decoding: bytes, as: UTF8.self)
        case .ncrDecimal, .ncrHex:
            return ncrDecode(s)
        case .cString:
            return cStringDecode(s)
        }
    }

    static func tableDecode(_ s: String, _ t: Tables) -> String {
        let scalars = Array(s.unicodeScalars)
        var out = ""
        var i = 0
        while i < scalars.count {
            var matched = false
            var len = min(t.maxLen, scalars.count - i)
            while len >= 1 {
                var key = ""
                key.unicodeScalars.append(contentsOf: scalars[i..<(i + len)])
                if let c = t.decode[key] {
                    out.append(c)
                    i += len
                    matched = true
                    break
                }
                len -= 1
            }
            if !matched {
                out.unicodeScalars.append(scalars[i])
                i += 1
            }
        }
        return out
    }

    static func viqrDecode(_ s: String) -> String {
        let chars = Array(s)
        var out = ""
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\" && i + 1 < chars.count {
                out.append(chars[i + 1])
                i += 2
                continue
            }
            let lower = Character(c.lowercased())
            if lower == "d" && i + 1 < chars.count && chars[i + 1].lowercased() == "d" {
                out.append(c.isUppercase ? "Đ" : "đ")
                i += 2
                continue
            }
            if VietChars.vowelBases.contains(lower) {
                var l = VLetter(base: lower, upper: c.isUppercase)
                var tone = Tone.none
                var j = i + 1
                if j < chars.count, let m = viqrMod.first(where: { $0.value == chars[j] })?.key {
                    let ok = (m == .hat && "aeo".contains(lower)) || (m == .breve && lower == "a")
                        || (m == .horn && "ou".contains(lower))
                    if ok { l.mod = m; j += 1 }
                }
                if j < chars.count, let t = viqrTone.first(where: { $0.value == chars[j] })?.key {
                    // tránh nuốt dấu câu cuối câu: '.' hoặc '?' theo sau là khoảng trắng/cuối chuỗi vẫn coi là thanh
                    tone = t
                    j += 1
                }
                out.append(VietChars.compose(l, tone: tone))
                i = j
                continue
            }
            out.append(c)
            i += 1
        }
        return out
    }

    static func ncrDecode(_ s: String) -> String {
        var out = ""
        var rest = Substring(s)
        while let r = rest.range(of: "&#") {
            out += rest[..<r.lowerBound]
            let after = rest[r.upperBound...]
            if let semi = after.firstIndex(of: ";") {
                let body = after[..<semi]
                var value: UInt32?
                if body.hasPrefix("x") || body.hasPrefix("X") {
                    value = UInt32(body.dropFirst(), radix: 16)
                } else {
                    value = UInt32(body, radix: 10)
                }
                if let v = value, let sc = UnicodeScalar(v), body.count <= 8 {
                    out.unicodeScalars.append(sc)
                    rest = after[after.index(after: semi)...]
                    continue
                }
            }
            out += "&#"
            rest = after
        }
        out += rest
        return out
    }

    static func cStringDecode(_ s: String) -> String {
        var out = ""
        let chars = Array(s.unicodeScalars)
        var i = 0
        while i < chars.count {
            if chars[i] == "\\", i + 5 < chars.count + 0, i + 1 < chars.count, chars[i + 1] == "x" || chars[i + 1] == "u" {
                let end = min(i + 6, chars.count)
                var hex = ""
                hex.unicodeScalars.append(contentsOf: chars[(i + 2)..<end])
                if hex.count == 4, let v = UInt32(hex, radix: 16), let sc = UnicodeScalar(v) {
                    out.unicodeScalars.append(sc)
                    i += 6
                    continue
                }
            }
            out.unicodeScalars.append(chars[i])
            i += 1
        }
        return out
    }

    // MARK: - CP1252 helpers (cho UTF-8 Literal)
    static let cp1252High: [UInt8: UInt32] = [
        0x80: 0x20AC, 0x82: 0x201A, 0x83: 0x0192, 0x84: 0x201E, 0x85: 0x2026, 0x86: 0x2020, 0x87: 0x2021,
        0x88: 0x02C6, 0x89: 0x2030, 0x8A: 0x0160, 0x8B: 0x2039, 0x8C: 0x0152, 0x8E: 0x017D,
        0x91: 0x2018, 0x92: 0x2019, 0x93: 0x201C, 0x94: 0x201D, 0x95: 0x2022, 0x96: 0x2013, 0x97: 0x2014,
        0x98: 0x02DC, 0x99: 0x2122, 0x9A: 0x0161, 0x9B: 0x203A, 0x9C: 0x0153, 0x9E: 0x017E, 0x9F: 0x0178,
    ]
    static let cp1252Reverse: [UInt32: UInt8] = Dictionary(uniqueKeysWithValues: cp1252High.map { ($1, $0) })

    static func cp1252Char(_ b: UInt8) -> Character {
        if let v = cp1252High[b] { return Character(UnicodeScalar(v)!) }
        return Character(UnicodeScalar(b))
    }

    static func cp1252Byte(_ sc: UnicodeScalar) -> UInt8? {
        if let b = cp1252Reverse[sc.value] { return b }
        if sc.value < 0x100 { return UInt8(sc.value) }
        return nil
    }

    // MARK: - Chuyển mã

    public struct ConvertOptions: Sendable {
        public var toLower = false
        public var toUpper = false
        public var removeTones = false
        public init(toLower: Bool = false, toUpper: Bool = false, removeTones: Bool = false) {
            self.toLower = toLower
            self.toUpper = toUpper
            self.removeTones = removeTones
        }
    }

    public static func convert(_ s: String, from: Charset, to: Charset, options: ConvertOptions = ConvertOptions()) -> String {
        var u = decode(s, from: from)
        if options.removeTones { u = VietChars.stripAll(u) }
        if options.toLower { u = u.lowercased() }
        if options.toUpper { u = u.uppercased() }
        return encode(u, to: to)
    }
}
