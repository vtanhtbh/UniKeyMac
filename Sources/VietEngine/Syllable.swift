import Foundation

/// Phân tích cấu trúc âm tiết: phụ âm đầu + vần (nguyên âm) + phụ âm cuối.
public struct SyllableParts {
    public var initial: Range<Int>
    public var vowels: Range<Int>
    public var final: Range<Int>
    /// true nếu sau phụ âm cuối lại xuất hiện nguyên âm (không phải 1 âm tiết).
    public var broken: Bool
}

public enum Syllable {
    static let validInitials: Set<String> = [
        "", "b", "c", "ch", "d", "đ", "g", "gh", "gi", "h", "k", "kh", "l", "m", "n", "ng", "ngh",
        "nh", "p", "ph", "qu", "r", "s", "t", "th", "tr", "v", "x",
    ]
    /// Từ viết tắt không có nguyên âm, giữ nguyên khi kết thúc từ (đc = được).
    static let abbreviations: Set<String> = ["đc"]
    static let validFinals: Set<String> = ["", "c", "ch", "m", "n", "ng", "nh", "p", "t"]

    /// Phụ âm cuối được phép đi sau từng vần (vd "ơ" không đi với "c", "ng": không có "ơc", "ơng").
    static let finalsByVowel: [String: Set<String>] = {
        let all: Set<String> = ["c", "ch", "m", "n", "ng", "nh", "p", "t"]
        let noCh: Set<String> = ["c", "m", "n", "ng", "p", "t"]
        return [
            "a": all, "e": all, "oa": all,
            "ă": noCh, "â": noCh, "o": noCh, "ô": noCh, "u": noCh, "iê": noCh, "ươ": noCh,
            "ê": ["c", "ch", "m", "n", "nh", "p", "t"],
            "i": ["c", "ch", "m", "n", "nh", "p", "t"],
            "ơ": ["m", "n", "p", "t"],
            "ư": ["c", "m", "n", "ng", "t"],
            "y": ["t"],
            "yê": ["m", "n", "ng", "p", "t"],
            "oă": ["c", "m", "n", "ng", "t"],
            "oe": ["n", "t"],
            "uâ": ["n", "ng", "t"],
            "uê": ["c", "ch", "n", "nh"],
            "uô": ["c", "m", "n", "ng", "t"],
            "uy": ["c", "ch", "n", "nh", "p", "t"],
            "uyê": ["n", "t"],
            "oo": ["c", "ng"],
        ]
    }()

    /// Vần + phụ âm cuối có hợp lệ không. Với phụ âm đầu "gi"/"qu", chữ i/u của phụ âm đầu
    /// cũng được tính vào vần (giếng = gi + iêng, quýnh = qu + uynh).
    static func finalAllowed(ini: String, vowel: String, final fin: String, prefix: Bool = false) -> Bool {
        var candidates = [vowel]
        if ini == "gi" { candidates.append("i" + vowel) }
        if ini == "qu" { candidates.append("u" + vowel) }
        return candidates.contains { v in
            guard let set = finalsByVowel[v] else { return false }
            return prefix ? set.contains { $0.hasPrefix(fin) } : set.contains(fin)
        }
    }

    /// Vần có thể đứng một mình hoặc có phụ âm cuối.
    static let vowelsBoth: Set<String> = [
        "a", "e", "ê", "i", "o", "ô", "ơ", "u", "ư", "y", "oa", "oe", "uy", "uê",
    ]
    /// Vần bắt buộc có phụ âm cuối.
    static let vowelsFinalOnly: Set<String> = [
        "ă", "â", "oă", "uâ", "iê", "yê", "uô", "ươ", "uyê", "oo",
    ]
    /// Vần không có phụ âm cuối.
    static let vowelsNoFinal: Set<String> = [
        "ai", "ao", "au", "ay", "âu", "ây", "eo", "êu", "ia", "iu", "oi", "ôi", "ơi", "ua", "ui", "ưa",
        "ưi", "ưu", "iêu", "yêu", "oai", "oay", "oeo", "uây", "uôi", "uya", "uyu", "ươi", "ươu", "uơ",
    ]
    static let allVowelClusters: [[VLetter]] = {
        (vowelsBoth.union(vowelsFinalOnly).union(vowelsNoFinal)).map { s in
            s.map { VietChars.decompose($0)!.letter }
        }
    }()

    /// Chuỗi đại diện (thường, không thanh) của một dãy chữ.
    static func plain(_ letters: ArraySlice<VLetter>) -> String {
        var s = ""
        for var l in letters {
            l.upper = false
            s.append(VietChars.compose(l))
        }
        return s
    }

    public static func parts(_ w: [VLetter]) -> SyllableParts {
        let n = w.count
        var i = 0
        while i < n && !w[i].isVowel { i += 1 }
        // "qu": u thuộc phụ âm đầu
        if i == 1 && w[0].base == "q" && i < n && w[i].base == "u" && w[i].mod == .none {
            if i + 1 < n && w[i + 1].isVowel { i += 1 }
        }
        // "gi": i thuộc phụ âm đầu khi theo sau là nguyên âm
        if i == 1 && w[0].base == "g" && !w[0].stroke && i < n && w[i].base == "i" && i + 1 < n && w[i + 1].isVowel {
            i += 1
        }
        let vStart = i
        while i < n && w[i].isVowel { i += 1 }
        let vEnd = i
        var broken = false
        var j = i
        while j < n {
            if w[j].isVowel { broken = true; break }
            j += 1
        }
        return SyllableParts(initial: 0..<vStart, vowels: vStart..<vEnd, final: vEnd..<n, broken: broken)
    }

    /// Vị trí đặt thanh điệu. nil nếu không có nguyên âm.
    public static func tonePosition(_ w: [VLetter], modern: Bool) -> Int? {
        var p = parts(w)
        if p.broken {
            // Không phải âm tiết hợp lệ: đặt dấu trên cụm nguyên âm cuối cùng.
            var end = w.count
            while end > 0 && !w[end - 1].isVowel { end -= 1 }
            var start = end
            while start > 0 && w[start - 1].isVowel { start -= 1 }
            if start == end { return nil }
            p = SyllableParts(initial: 0..<start, vowels: start..<end, final: end..<w.count, broken: false)
        }
        if p.vowels.isEmpty {
            // "gi" không có nguyên âm khác (gì) – đã được xử lý trong parts(); trường hợp còn lại: không có nguyên âm.
            return nil
        }
        let v = Array(p.vowels)
        let modded = v.filter { w[$0].mod != .none }
        if let last = modded.last { return last }
        if v.count == 1 { return v[0] }
        if v.count >= 3 { return v[1] }
        // 2 nguyên âm
        if !p.final.isEmpty { return v[1] }
        let pair = String([w[v[0]].base, w[v[1]].base])
        if pair == "oa" || pair == "oe" || pair == "uy" {
            return modern ? v[1] : v[0]
        }
        return v[0]
    }

    static func allAsciiLetters(_ w: [VLetter]) -> Bool {
        w.allSatisfy { $0.isAsciiLetter }
    }

    static func initialOK(_ ini: String, firstVowel: VLetter?) -> Bool {
        guard validInitials.contains(ini) else { return false }
        if let fv = firstVowel {
            let front = fv.base == "e" || fv.base == "i" || fv.base == "y"
            if ini == "k" || ini == "gh" || ini == "ngh" { return front }
            if ini == "c" || ini == "ng" { return !front }
        }
        return true
    }

    /// Kiểm tra âm tiết hoàn chỉnh có hợp lệ không.
    public static func isValid(_ w: [VLetter], tone: Tone) -> Bool {
        if w.isEmpty { return true }
        guard allAsciiLetters(w) else { return false }
        let p = parts(w)
        if p.broken { return false }
        let ini = plain(w[p.initial])
        let vow = plain(w[p.vowels])
        let fin = plain(w[p.final])
        if vow.isEmpty {
            // chỉ có phụ âm, không thanh (hoặc từ viết tắt thông dụng)
            // Từ viết tắt chỉ gồm phụ âm có chữ đ (vđ, hđ, đk, nđ…) cũng giữ nguyên như UniKey.
            return tone == .none && fin.isEmpty
                && (validInitials.contains(ini) || abbreviations.contains(ini) || w.contains { $0.stroke })
        }
        guard initialOK(ini, firstVowel: w[p.vowels.lowerBound]) else { return false }
        guard validFinals.contains(fin) else { return false }
        if fin.isEmpty {
            // "ă", "â" đứng một mình (tên chữ cái)
            if ini.isEmpty && tone == .none && (vow == "ă" || vow == "â") { return true }
            guard vowelsBoth.contains(vow) || vowelsNoFinal.contains(vow) else { return false }
        } else {
            guard vowelsBoth.contains(vow) || vowelsFinalOnly.contains(vow) else { return false }
            guard finalAllowed(ini: ini, vowel: vow, final: fin) else { return false }
            if ["c", "ch", "p", "t"].contains(fin) && !(tone == .none || tone == .sac || tone == .nang) {
                return false
            }
        }
        return true
    }

    /// Kiểm tra dãy chữ có thể là phần đầu của một âm tiết hợp lệ (đang gõ dở).
    public static func isValidPrefix(_ w: [VLetter], tone: Tone) -> Bool {
        if w.isEmpty { return true }
        guard allAsciiLetters(w) else { return false }
        let p = parts(w)
        if p.broken { return false }
        let ini = plain(w[p.initial])
        if p.vowels.isEmpty {
            if tone != .none { return false }
            if w.contains(where: { $0.stroke }) { return true }
            return validInitials.contains(ini) || validInitials.contains { $0.hasPrefix(ini) }
        }
        guard initialOK(ini, firstVowel: w[p.vowels.lowerBound]) else { return false }
        let fin = plain(w[p.final])
        guard validFinals.contains(fin) else { return false }
        let vl = Array(w[p.vowels]).map { VLetter(base: $0.base, mod: $0.mod) }
        if !fin.isEmpty {
            // Vần (kể cả khi còn có thể thêm dấu, vd "uo" -> "uô"/"ươ") phải đi được với phụ âm cuối
            // đang gõ, hoặc phụ âm cuối dài hơn bắt đầu bằng nó ("n" -> "ng", "nh").
            let canEnd = finalClusters(matching: vl).contains {
                finalAllowed(ini: ini, vowel: $0, final: fin, prefix: true)
            }
            guard canEnd else { return false }
            if ["c", "ch", "p", "t"].contains(fin) && !(tone == .none || tone == .sac || tone == .nang) {
                return false
            }
            return true
        }
        // Không có phụ âm cuối: cụm nguyên âm phải là tiền tố (có thể thêm dấu sau) của một vần hợp lệ.
        return allVowelClusters.contains { c in
            guard c.count >= vl.count else { return false }
            for k in 0..<vl.count {
                if c[k].base != vl[k].base { return false }
                if vl[k].mod != .none && vl[k].mod != c[k].mod { return false }
            }
            return true
        }
    }

    static let finalClusterLetters: [(name: String, letters: [VLetter])] =
        vowelsBoth.union(vowelsFinalOnly).map { s in (s, s.map { VietChars.decompose($0)!.letter }) }

    /// Các vần có phụ âm cuối mà cụm nguyên âm đang gõ có thể trở thành khi thêm dấu
    /// (vd "uo" -> "uô", "ươ"; "o" -> "o", "ô", "ơ").
    static func finalClusters(matching vl: [VLetter]) -> [String] {
        finalClusterLetters.compactMap { c in
            guard c.letters.count == vl.count else { return nil }
            for k in 0..<vl.count {
                if c.letters[k].base != vl[k].base { return nil }
                if vl[k].mod != .none && vl[k].mod != c.letters[k].mod { return nil }
            }
            return c.name
        }
    }
}
