import AppKit
import VietEngine

extension AppSettings {
    var convertOptions: CharsetConverter.ConvertOptions {
        .init(toLower: convLower, toUpper: convUpper, removeTones: convRemoveTones)
    }
}

enum ClipboardConverter {
    /// Chuyển mã nội dung clipboard (giữ định dạng RTF nếu có). Trả về false nếu không có văn bản.
    @discardableResult
    static func convert(from: Charset, to: Charset, options: CharsetConverter.ConvertOptions) -> Bool {
        let pb = NSPasteboard.general
        if let data = pb.data(forType: .rtf),
           let attr = NSAttributedString(rtf: data, documentAttributes: nil) {
            let out = convertAttributed(attr, from: from, to: to, options: options)
            let plain = out.string
            pb.clearContents()
            if let rtf = out.rtf(from: NSRange(location: 0, length: out.length), documentAttributes: [:]) {
                pb.setData(rtf, forType: .rtf)
            }
            pb.setString(plain, forType: .string)
            return true
        }
        guard let s = pb.string(forType: .string) else { return false }
        let out = CharsetConverter.convert(s, from: from, to: to, options: options)
        pb.clearContents()
        pb.setString(out, forType: .string)
        return true
    }

    static func convertAttributed(_ a: NSAttributedString, from: Charset, to: Charset,
                                  options: CharsetConverter.ConvertOptions) -> NSAttributedString {
        let out = NSMutableAttributedString()
        a.enumerateAttributes(in: NSRange(location: 0, length: a.length)) { attrs, range, _ in
            let sub = (a.string as NSString).substring(with: range)
            out.append(NSAttributedString(string: CharsetConverter.convert(sub, from: from, to: to, options: options),
                                          attributes: attrs))
        }
        return out
    }
}
