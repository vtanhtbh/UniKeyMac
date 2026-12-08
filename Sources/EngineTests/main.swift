import Foundation
import VietEngine

var failures = 0
var total = 0

func check(_ cond: Bool, _ msg: @autoclosure () -> String) {
    total += 1
    if !cond {
        failures += 1
        print("FAIL: \(msg())")
    }
}

/// Mô phỏng ứng dụng nhận phím: áp dụng thao tác lên "màn hình".
final class FakeApp {
    var text = ""
    let ctl = TypingController()

    func apply(_ e: TextEdit) {
        for _ in 0..<e.backspaces where !text.isEmpty { text.removeLast() }
        text += e.text
    }

    func type(_ s: String) {
        for c in s {
            if c == "\u{8}" {
                _ = ctl.backspace()
                if !text.isEmpty { text.removeLast() }
                continue
            }
            switch ctl.keyTyped(c) {
            case .pass: text.append(c)
            case .replace(let e): apply(e)
            case .passAfter(let e): apply(e); text.append(c)
            }
        }
    }
}

func typed(_ keys: String, _ method: InputMethodKind = .telex, spell: Bool = true, modern: Bool = true,
           free: Bool = true, restore: Bool = true, charset: Charset = .unicode,
           macros: MacroTable? = nil, macroEnglish: Bool = false, viet: Bool = true) -> String {
    let app = FakeApp()
    app.ctl.engine.options.inputMethod = InputMethod(kind: method)
    app.ctl.engine.options.spellCheck = spell
    app.ctl.engine.options.modernStyle = modern
    app.ctl.engine.options.freeMarking = free
    app.ctl.autoRestore = restore
    app.ctl.charset = charset
    if let m = macros { app.ctl.macros = m; app.ctl.macroEnabled = true; app.ctl.macroInEnglish = macroEnglish }
    app.ctl.vietnamese = viet
    app.type(keys)
    return app.text
}

func expect(_ keys: String, _ want: String, _ method: InputMethodKind = .telex, spell: Bool = true, modern: Bool = true,
            free: Bool = true, restore: Bool = true, charset: Charset = .unicode) {
    let got = typed(keys, method, spell: spell, modern: modern, free: free, restore: restore, charset: charset)
    check(got == want, "[\(method.rawValue)] \(keys.debugDescription) -> \(got.debugDescription), want \(want.debugDescription)")
}

// MARK: Telex
let telex: [(String, String)] = [
    ("tieengs vieetj ", "tiếng việt "),
    ("Tieesng Vieejt ", "Tiếng Việt "),
    ("TIEENGS VIEETJ ", "TIẾNG VIỆT "),
    ("dduwowngf ", "đường "),
    ("nguwowif ", "người "),
    ("hoaf ", "hoà "),
    ("hoaf", "hoà"),
    ("hoafn ", "hoàn "),
    ("thuyr ", "thuỷ "),
    ("quyeenf ", "quyền "),
    ("giaf ", "già "),
    ("gif ", "gì "),
    ("giuwowngf ", "giường "),
    ("khuyur ", "khuỷu "),
    ("ngoaif ", "ngoài "),
    ("muwa ", "mưa "),
    ("muaw ", "mưa "),
    ("hoawcj ", "hoặc "),
    ("ddi ", "đi "),
    ("aa ", "â "),
    ("aaa ", "aa "),
    ("ass ", "as "),
    ("w ", "ư "),
    ("ww ", "w "),
    ("tw ", "tư "),
    ("uw ", "ư "),
    ("uww ", "uw "),
    ("toans ", "toán "),
    ("tosan ", "toán "),
    ("vieetj nam ", "việt nam "),
    ("xin chaof ", "xin chào "),
    ("cuar ", "của "),
    ("thuowr ", "thuở "),
    ("chuyeenj ", "chuyện "),
    ("khoong ", "không "),
    ("ddeemf ", "đềm "),
    ("Ddaay ", "Đây "),
    ("DDAAY ", "ĐÂY "),
    ("text ", "text "),
    ("windows ", "windows "),
    ("class ", "class "),
    ("hello ", "hello "),
    ("google ", "google "),
    ("tesst ", "test "),
    ("baif hocj ", "bài học "),
    ("nuwowcs ", "nước "),
    ("cuwux ", "cữu "),
    ("huwux ", "hữu "),
    ("ruwowuj ", "rượu "),
    ("tuaanf ", "tuần "),
    ("quas ", "quá "),
    ("aa ", "â "),
    ("huowf ", "huờ ")
]
for (k, w) in telex { expect(k, w) }

for (k, w) in [("ddd ", "dd "), ("Dduwowngf ", "Đường "), ("ddaauf ", "đầu "), ("nghieeng ", "nghiêng "),
               ("keos ", "kéo "), ("caf phee ", "cà phê "), ("sao ", "sao "), ("mix ", "mĩ "), ("exit ", "exit "),
               ("user ", "user "), ("file ", "file "), ("[ ", "ơ "), ("Truwowngf ", "Trường "), ("oo ", "ô "),
               ("ngoanf ", "ngoàn "), ("uyeenr ", "uyển "), ("tooi ", "tôi "), ("yeeu ", "yêu ")] {
    expect(k, w)
}
// từ viết tắt "đc"
for (k, w) in [("ddc ", "đc "), ("DDC ", "ĐC "), ("Ddc, ", "Đc, "), ("ddc", "đc"), ("ddcd ", "dcd "),
               ("ddcs ", "đcs "), ("ddk ", "đk "), ("dc ", "dc "),
               // viết tắt chỉ có phụ âm, đ không đứng đầu (giống UniKey)
               ("vdd ", "vđ "), ("vdd", "vđ"), ("VDD ", "VĐ "), ("hdd ", "hđ "), ("ndd ", "nđ "), ("qdd ", "qđ "),
               ("tdd ", "tđ "), ("bdd ", "bđ "), ("ddt ", "đt "), ("vddd ", "vdd "), ("vdd\u{8}dd ", "vđ "),
               ("add ", "add "), ("odd ", "odd "), ("ddvd ", "dvd "), ("manf ", "màn "), ("maanf ", "mần "),
               // vần + phụ âm cuối không có trong tiếng Việt: không bỏ dấu
               ("owcs ", "owcs "), ("owngf ", "owngf "), ("eengf ", "eengf "), ("awchs ", "awchs "),
               ("uwps ", "uwps "), ("oecj ", "oecj "), ("uyngs ", "uyngs "),
               // vần hợp lệ, kể cả ngoại lệ gi/qu
               ("gieengs ", "giếng "), ("quyfnh ", "quỳnh "), ("quyts ", "quýt "), ("khueechs ", "khuếch "),
               ("huychs ", "huých "), ("tuyps ", "tuýp "), ("khoets ", "khoét "), ("hoawcs ", "hoắc "),
               ("khuaang ", "khuâng "), ("muwowps ", "mướp "), ("yeeng ", "yêng "), ("ownf ", "ờn ")] {
    expect(k, w)
}
expect("d9c ", "đc ", .vni)
// không gõ tự do
expect("toans ", "toans ", free: false)
expect("toasn ", "toán ", free: false)
// kiểu cũ
expect("hoaf ", "hòa ", modern: false)
expect("thuyr ", "thủy ", modern: false)
expect("hoafn ", "hoàn ", modern: false)

// thay đổi vị trí dấu khi gõ thêm
expect("hoasn ", "hoán ")
// gõ dấu z
expect("asz ", "a ")
// xoá lùi
expect("tieesng\u{8}\u{8}ng ", "tiếng ")
expect("vieejt\u{8}t ", "việt ")
expect("as\u{8}a ", "a ")

// Simple Telex: không có w đứng riêng, [ ] giữ nguyên
expect("w ", "w ", .simpleTelex)
expect("[a] ", "[a] ", .simpleTelex)
expect("duwowngf ", "dường ", .simpleTelex)

// MARK: VNI
let vni: [(String, String)] = [
    ("tie61ng vie65t ", "tiếng việt "),
    ("d9u7o7ng2 ", "đường "),
    ("nguoi72 ", "người "),
    ("hoa2 ", "hoà "),
    ("a66 ", "a6 "),
    ("a11 ", "a1 "),
    ("2023 ", "2023 "),
    ("thuo73 ", "thuở "),
    ("tuan62 ", "tuần "),
    ("hoa8c5 ", "hoặc "),
]
for (k, w) in vni { expect(k, w, .vni) }

// MARK: VIQR
expect("tie^'ng vie^.t ", "tiếng việt ", .viqr)
expect("ddu+o+`ng ", "đường ", .viqr)

// MARK: Không kiểm tra chính tả
expect("clas ", "clá ", spell: false, restore: false)
expect("class ", "clas ", spell: false, restore: false)

// MARK: Bảng mã khi gõ
expect("tieengs vieetj", CharsetConverter.encode("tiếng việt", to: .tcvn3), charset: .tcvn3)
expect("tieengs vieetj", CharsetConverter.encode("tiếng việt", to: .vniWindows), charset: .vniWindows)
expect("tieengs vieetj", "tie^'ng vie^.t", charset: .viqr)
expect("tieengs\u{8}\u{8}ng", CharsetConverter.encode("tiếng", to: .vniWindows), charset: .vniWindows)

// MARK: Gõ tắt
var m = MacroTable()
m.set("vn", "Việt Nam")
m.set("ko", "không")
check(typed("vn ", macros: m) == "Việt Nam ", "macro vn")
check(typed("Ko ", macros: m) == "Không ", "macro Ko")
check(typed("VN ", macros: m) == "VIỆT NAM ", "macro VN")
check(typed("vn ", macros: m, macroEnglish: true, viet: false) == "Việt Nam ", "macro english mode")
check(typed("vn ", macros: m, macroEnglish: false, viet: false) == "vn ", "macro off in english")

// MARK: Chuyển mã - đối chiếu với iconv
func iconv(_ s: String, _ to: String) -> [UInt8]? {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/iconv")
    p.arguments = ["-f", "UTF-8", "-t", to]
    let inP = Pipe(), outP = Pipe()
    p.standardInput = inP
    p.standardOutput = outP
    p.standardError = FileHandle.nullDevice
    try? p.run()
    inP.fileHandleForWriting.write(s.data(using: .utf8)!)
    inP.fileHandleForWriting.closeFile()
    let d = outP.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return p.terminationStatus == 0 ? Array(d) : nil
}

let allLower = "aáàảãạăắằẳẵặâấầẩẫậeéèẻẽẹêếềểễệiíìỉĩịoóòỏõọôốồổỗộơớờởỡợuúùủũụưứừửữựyýỳỷỹỵđ"
let allChars = allLower + allLower.uppercased()
func bytes(_ s: String) -> [UInt8] { s.unicodeScalars.map { UInt8($0.value & 0xFF) } }

if let v = iconv(allChars, "VISCII") {
    check(bytes(CharsetConverter.encode(allChars, to: .viscii)) == v, "VISCII table matches iconv")
}
if let v = iconv(allLower, "TCVN") {
    // iconv TCVN dùng tổ hợp cho một số chữ; so sánh từng ký tự đơn mã
    var ok = true
    for c in allLower {
        guard let b = iconv(String(c), "TCVN"), b.count == 1 else { continue }
        if bytes(CharsetConverter.encode(String(c), to: .tcvn3)) != b { ok = false; print("TCVN3 mismatch \(c)") }
    }
    check(ok && !v.isEmpty, "TCVN3 table matches iconv")
}

// Khứ hồi các bảng mã
let sample = "Tiếng Việt có dấu: Đường đời ĐẸP, quả ỔI, ngữ âm ƯỚC MƠ, thuở xưa, khuỷu tay."
for cs in Charset.allCases {
    let enc = CharsetConverter.encode(sample, to: cs)
    let dec = CharsetConverter.decode(enc, from: cs)
    if cs == .tcvn3 {
        check(dec.lowercased() == sample.lowercased(), "roundtrip \(cs): \(dec)")
    } else {
        check(dec == sample, "roundtrip \(cs): \(dec)")
    }
}
check(CharsetConverter.convert("Tiếng Việt", from: .unicode, to: .unicode, options: .init(removeTones: true)) == "Tieng Viet", "remove tones")
check(CharsetConverter.encode("ệ", to: .ncrDecimal) == "&#7879;", "ncr dec")
check(CharsetConverter.encode("ệ", to: .ncrHex) == "&#x1EC7;", "ncr hex")
check(CharsetConverter.encode("ệ", to: .vniWindows) == "eä", "vni ệ")
check(CharsetConverter.encode("Ơ", to: .vniWindows) == "Ô", "vni Ơ")

// Keymap file
let km = InputMethod.parseKeymap("; comment\nZ = Tone0\nS = Tone1\nW = Hook-Bowl\nA = Roof-A\nD = D-Mark\n")
check(km["s"] == .tone1 && km["w"] == .hookBowl && km.count == 5, "parse keymap")

print("\(total - failures)/\(total) passed")
exit(failures == 0 ? 0 : 1)
