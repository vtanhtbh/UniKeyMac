import Foundation

public struct EngineOptions: Sendable {
    public var inputMethod: InputMethod = InputMethod(kind: .telex)
    /// Kiểm tra chính tả: chỉ bỏ dấu khi tạo thành âm tiết tiếng Việt hợp lệ.
    public var spellCheck: Bool = true
    /// Bỏ dấu kiểu mới: oà, uý (thay vì òa, úy).
    public var modernStyle: Bool = true
    /// Gõ tự do: cho phép gõ dấu sau phụ âm cuối / không liền kề.
    public var freeMarking: Bool = true
    public init() {}
}

/// Bộ xử lý một từ đang gõ.
public final class Engine {
    public var options = EngineOptions()
    /// false = chế độ tiếng Anh (chỉ ghi nhận ký tự, dùng cho gõ tắt).
    public var vietnameseMode = true

    public private(set) var letters: [VLetter] = []
    public private(set) var tone: Tone = .none
    /// Các phím đã gõ (để khôi phục khi từ không hợp lệ).
    public private(set) var rawKeys = ""
    /// Đã có biến đổi dấu trong từ.
    public private(set) var transformed = false
    /// Không khôi phục (người dùng đã gõ lặp phím để huỷ dấu, hoặc đã xoá lùi).
    public private(set) var restoreDisabled = false
    private var standaloneWAt: Int?
    private var charInsertAt: Int?

    public init() {}

    public var isEmpty: Bool { letters.isEmpty }

    public func reset() {
        letters.removeAll(keepingCapacity: true)
        tone = .none
        rawKeys = ""
        transformed = false
        restoreDisabled = false
        standaloneWAt = nil
        charInsertAt = nil
    }

    /// Phím có thuộc về từ hay không (ngược lại là phím ngắt từ).
    public func isWordKey(_ c: Character) -> Bool {
        if c.isASCII && (c.isLetter || c.isNumber) { return true }
        if vietnameseMode, options.inputMethod.action(for: c) != nil {
            // Ký tự không phải chữ (vd '[' của Telex, dấu của VIQR) chỉ thuộc từ khi
            // nó thực sự biến đổi được từ, hoặc là phím chèn ký tự (ư/ơ).
            if c.isLetter { return true }
            return wouldTransform(c)
        }
        return false
    }

    /// Thử xem phím (không phải chữ cái) có tạo biến đổi không mà không thay đổi trạng thái.
    private func wouldTransform(_ c: Character) -> Bool {
        let saved = (letters, tone, rawKeys, transformed, restoreDisabled, standaloneWAt, charInsertAt)
        defer {
            (letters, tone, rawKeys, transformed, restoreDisabled, standaloneWAt, charInsertAt) = saved
        }
        guard let act = options.inputMethod.action(for: c) else { return false }
        return apply(act, key: c)
    }

    public func process(_ c: Character) {
        rawKeys.append(c)
        if vietnameseMode, let act = options.inputMethod.action(for: c), apply(act, key: c) {
            transformed = true
            return
        }
        appendLiteral(c)
    }

    /// Chuỗi Unicode (dựng sẵn) của từ hiện tại.
    public func render() -> String {
        let pos = tone == .none ? nil : Syllable.tonePosition(letters, modern: options.modernStyle)
        var s = ""
        for (i, l) in letters.enumerated() {
            s.append(VietChars.compose(l, tone: i == pos ? tone : .none))
        }
        return s
    }

    /// Có cần khôi phục phím gốc khi kết thúc từ không.
    public var shouldRestore: Bool {
        guard transformed, !restoreDisabled, !rawKeys.isEmpty else { return false }
        return !Syllable.isValid(letters, tone: tone)
    }

    /// Chuẩn hoá khi kết thúc từ: "ươ" không có phụ âm cuối -> "uơ" (thuở, huơ). Trả về true nếu có thay đổi.
    @discardableResult
    public func finalizeWord() -> Bool {
        guard vietnameseMode, letters.count >= 2 else { return false }
        let p = Syllable.parts(letters)
        guard !p.broken, p.final.isEmpty, p.vowels.count == 2 else { return false }
        let iu = p.vowels.lowerBound, io = iu + 1
        guard letters[iu].base == "u", letters[iu].mod == .horn, letters[io].base == "o", letters[io].mod == .horn
        else { return false }
        var c = letters
        c[iu].mod = .none
        guard Syllable.isValid(c, tone: tone) else { return false }
        letters = c
        return true
    }

    /// Nạp lại trạng thái từ chuỗi đang hiển thị (sau khi xoá lùi). Trả về false nếu không phân tích được.
    @discardableResult
    public func load(word: String) -> Bool {
        reset()
        for c in word {
            guard let d = VietChars.decompose(c) else {
                if c.isASCII && c.isNumber {
                    letters.append(VLetter(base: c))
                    continue
                }
                reset()
                return false
            }
            letters.append(d.letter)
            if d.tone != .none { tone = d.tone }
        }
        rawKeys = word
        restoreDisabled = true
        return true
    }

    // MARK: - Private

    private func appendLiteral(_ c: Character) {
        let lower = Character(c.lowercased())
        if c.isLetter && lower.isASCII {
            letters.append(VLetter(base: lower, upper: c.isUppercase))
        } else {
            letters.append(VLetter(base: c))
        }
    }

    private func acceptable(_ ls: [VLetter], _ t: Tone) -> Bool {
        !options.spellCheck || Syllable.isValidPrefix(ls, tone: t)
    }

    private func undo(appending key: Character) {
        appendLiteral(key)
        restoreDisabled = true
    }

    /// Áp dụng hành động. Trả về false nếu không áp dụng được (khi đó phím được chèn như ký tự thường).
    private func apply(_ act: KeyAction, key: Character) -> Bool {
        switch act {
        case .tone0:
            if tone != .none { tone = .none; return true }
            return false
        case .tone1: return applyTone(.sac, key)
        case .tone2: return applyTone(.huyen, key)
        case .tone3: return applyTone(.hoi, key)
        case .tone4: return applyTone(.nga, key)
        case .tone5: return applyTone(.nang, key)
        case .roofA: return applyHat(only: "a", key)
        case .roofE: return applyHat(only: "e", key)
        case .roofO: return applyHat(only: "o", key)
        case .roofAll: return applyHat(only: nil, key)
        case .hookBowl: return applyHookBowl(horn: true, breve: true, key)
        case .hook: return applyHookBowl(horn: true, breve: false, key)
        case .bowl: return applyHookBowl(horn: false, breve: true, key)
        case .dMark: return applyD(key)
        case .charUHorn: return insertChar(base: "u", key)
        case .charOHorn: return insertChar(base: "o", key)
        }
    }

    private func vowelRange() -> Range<Int>? {
        let p = Syllable.parts(letters)
        if p.broken || p.vowels.isEmpty { return nil }
        if !options.freeMarking && !p.final.isEmpty { return nil }
        return p.vowels
    }

    private func applyTone(_ t: Tone, _ key: Character) -> Bool {
        guard letters.contains(where: { $0.isVowel }) else { return false }
        if !options.freeMarking, let last = letters.last, !last.isVowel { return false }
        if tone == t {
            tone = .none
            undo(appending: key)
            return true
        }
        guard Syllable.tonePosition(letters, modern: options.modernStyle) != nil else { return false }
        guard acceptable(letters, t) else { return false }
        tone = t
        return true
    }

    private func applyHat(only: Character?, _ key: Character) -> Bool {
        guard let v = vowelRange() else { return false }
        let bases: Set<Character> = only.map { [$0] } ?? ["a", "e", "o"]
        guard let idx = v.reversed().first(where: { bases.contains(letters[$0].base) }) else { return false }
        if !options.freeMarking && idx != letters.count - 1 && only != nil { return false }
        if letters[idx].mod == .hat {
            letters[idx].mod = .none
            undo(appending: key)
            return true
        }
        var c = letters
        c[idx].mod = .hat
        guard acceptable(c, tone) else { return false }
        letters = c
        return true
    }

    private func applyHookBowl(horn: Bool, breve: Bool, _ key: Character) -> Bool {
        // Telex: "w" lặp lại sau ư đứng riêng -> trả lại chữ w
        if horn && breve, let at = standaloneWAt, at == letters.count - 1, options.inputMethod.standaloneW {
            letters.removeLast()
            standaloneWAt = nil
            undo(appending: key)
            return true
        }
        if let v = vowelRange() {
            let idxs = Array(v)
            // cặp u-o
            var pair: (Int, Int)?
            for k in 0..<(idxs.count - 1) where letters[idxs[k]].base == "u" && letters[idxs[k + 1]].base == "o" {
                pair = (idxs[k], idxs[k + 1])
            }
            if horn, let (iu, io) = pair {
                let hu = letters[iu].mod == .horn, ho = letters[io].mod == .horn
                if hu && ho {
                    letters[iu].mod = .none
                    letters[io].mod = .none
                    undo(appending: key)
                    return true
                }
                if hu || ho {
                    var c = letters
                    c[iu].mod = .horn
                    c[io].mod = .horn
                    if acceptable(c, tone) { letters = c; return true }
                }
            }
            // huỷ dấu đã có
            let marked = idxs.filter { (horn && letters[$0].mod == .horn) || (breve && letters[$0].mod == .breve) }
            if !marked.isEmpty {
                for i in marked { letters[i].mod = .none }
                undo(appending: key)
                return true
            }
            var candidates: [[VLetter]] = []
            if horn, let (iu, io) = pair {
                var c = letters; c[iu].mod = .horn; c[io].mod = .horn; candidates.append(c)
            }
            if horn {
                if let iu = idxs.first(where: { letters[$0].base == "u" && letters[$0].mod == .none }) {
                    var c = letters; c[iu].mod = .horn; candidates.append(c)
                }
                if let io = idxs.last(where: { letters[$0].base == "o" }) {
                    var c = letters; c[io].mod = .horn; candidates.append(c)
                }
            }
            if breve, let ia = idxs.last(where: { letters[$0].base == "a" }) {
                var c = letters; c[ia].mod = .breve; candidates.append(c)
            }
            if let best = candidates.first(where: { Syllable.isValidPrefix($0, tone: tone) }) {
                letters = best
                return true
            }
            if !options.spellCheck, let first = candidates.first {
                letters = first
                return true
            }
        }
        // Telex: w đứng riêng -> ư
        if horn && breve && options.inputMethod.standaloneW && key.lowercased() == "w" {
            var c = letters
            c.append(VLetter(base: "u", mod: .horn, upper: key.isUppercase))
            guard acceptable(c, tone) else { return false }
            letters = c
            standaloneWAt = letters.count - 1
            return true
        }
        return false
    }

    private func applyD(_ key: Character) -> Bool {
        // Vị trí chữ d cần biến đổi: chữ đầu từ; hoặc, với từ viết tắt chỉ có phụ âm
        // (vđ, hđ, nđ, qđ…, giống UniKey), chữ d/đ gần nhất.
        var at: Int?
        if let first = letters.first, first.base == "d" {
            at = 0
        }
        if !letters.contains(where: { $0.isVowel }), tone == .none,
           let i = letters.lastIndex(where: { $0.base == "d" }) {
            // giữ ưu tiên cho chữ đ đã có (gõ lặp để huỷ)
            if let s = letters.firstIndex(where: { $0.base == "d" && $0.stroke }) { at = s } else { at = i }
        }
        guard let i = at else { return false }
        if !options.freeMarking && i != letters.count - 1 { return false }
        if letters[i].stroke {
            letters[i].stroke = false
            undo(appending: key)
            return true
        }
        var c = letters
        c[i].stroke = true
        guard acceptable(c, tone) else { return false }
        letters = c
        return true
    }

    private func insertChar(base: Character, _ key: Character) -> Bool {
        if let at = charInsertAt, at == letters.count - 1 {
            letters.removeLast()
            charInsertAt = nil
            undo(appending: key)
            return true
        }
        let upper = key.isUppercase || key == "{" || key == "}"
        var c = letters
        c.append(VLetter(base: base, mod: .horn, upper: upper))
        guard acceptable(c, tone) else { return false }
        letters = c
        charInsertAt = letters.count - 1
        return true
    }
}
