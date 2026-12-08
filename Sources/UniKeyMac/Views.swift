import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers
import VietEngine

// MARK: - Bảng điều khiển

struct SettingsView: View {
    @EnvironmentObject var s: AppSettings
    var openAccessibility: () -> Void
    var openMacros: () -> Void
    var openKeymap: () -> Void
    var openConverter: () -> Void
    @StateObject private var st = SettingsViewState()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !st.trusted || !st.hookRunning {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange).font(.title2)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("Cần cấp quyền Trợ năng (Accessibility)", "Accessibility permission required")).bold()
                        Text(L("Vào Cài đặt hệ thống › Quyền riêng tư & Bảo mật › Trợ năng, bật UniKeyMac. Bộ gõ sẽ tự hoạt động ngay khi được cấp quyền.",
                               "Open System Settings › Privacy & Security › Accessibility and enable UniKeyMac. Typing starts automatically once allowed."))
                            .font(.callout).fixedSize(horizontal: false, vertical: true)
                        Button(L("Mở cài đặt Trợ năng…", "Open Accessibility settings…"), action: openAccessibility)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.12)))
            }

            GroupBox(label: Text(L("Điều khiển", "Control")).bold()) {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                    GridRow {
                        Text(L("Bảng mã:", "Character set:"))
                        Picker("", selection: $s.charset) {
                            ForEach(Charset.typingCharsets, id: \.self) { Text($0.displayName).tag($0) }
                        }.labelsHidden().frame(width: 200)
                    }
                    GridRow {
                        Text(L("Kiểu gõ:", "Input method:"))
                        HStack {
                            Picker("", selection: $s.inputMethod) {
                                ForEach(InputMethodKind.allCases, id: \.self) {
                                    Text($0 == .custom ? L("Tự định nghĩa", "User-defined") : $0.displayName).tag($0)
                                }
                            }.labelsHidden().frame(width: 200)
                            Button("…", action: openKeymap).help(L("Định nghĩa kiểu gõ", "Define input method"))
                        }
                    }
                    GridRow {
                        Text(L("Phím chuyển:", "Switch key:"))
                        Picker("", selection: $s.switchKey) {
                            ForEach(SwitchKey.allCases, id: \.self) { Text($0.displayName).tag($0) }
                        }.labelsHidden().frame(width: 200)
                    }
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(alignment: .top, spacing: 14) {
                GroupBox(label: Text(L("Tuỳ chọn gõ", "Typing options")).bold()) {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(L("Bật kiểm tra chính tả", "Enable spell check"), isOn: $s.spellCheck)
                        Toggle(L("Tự động khôi phục phím với từ sai", "Auto restore keys for invalid words"), isOn: $s.autoRestore)
                        Toggle(L("Đặt dấu oà, uý (thay vì òa, úy)", "Use oà, uý (instead of òa, úy)"), isOn: $s.modernStyle)
                        Toggle(L("Cho phép gõ tự do", "Allow typing with more freedom"), isOn: $s.freeMarking)
                        Divider()
                        Toggle(L("Bật gõ tắt", "Enable macro"), isOn: $s.macroEnabled)
                        Toggle(L("Cho phép gõ tắt cả khi tắt tiếng Việt", "Allow macro even in English mode"), isOn: $s.macroInEnglish)
                            .disabled(!s.macroEnabled)
                        Toggle(L("Tự viết hoa theo khoá gõ tắt", "Auto upcase according to macro key"), isOn: $s.autoUpcaseMacro)
                            .disabled(!s.macroEnabled)
                        Button(L("Bảng gõ tắt…", "Macro table…"), action: openMacros)
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                GroupBox(label: Text(L("Hệ thống", "System")).bold()) {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(L("Bật/tắt tiếng Việt theo từng ứng dụng", "Per-app on/off mode"), isOn: $s.perAppMode)
                        Toggle(L("Kêu khi chuyển chế độ", "Beep on language switching"), isOn: $s.beepOnSwitch)
                        Toggle(L("Sửa lỗi trên trình duyệt, Excel, app Electron (Zalo…)", "Fix browsers, Excel, Electron apps"), isOn: $s.fixAutocomplete)
                        Toggle(L("Ctrl+Shift+F9: chuyển mã clipboard", "Ctrl+Shift+F9: convert clipboard"), isOn: $s.clipboardHotkey)
                        Toggle(L("Khởi động cùng macOS", "Launch at login"), isOn: Binding(
                            get: { s.launchAtLogin }, set: { s.launchAtLogin = $0 }))
                        Toggle(L("Hiện cửa sổ này khi khởi động", "Show this window at startup"), isOn: $s.showDialogAtStartup)
                        Toggle(L("Tự động kiểm tra cập nhật", "Automatically check for updates"), isOn: $s.autoCheckUpdates)
                        Toggle(L("Giao diện tiếng Việt", "Vietnamese interface"), isOn: $s.vietUI)
                        Button(L("Công cụ chuyển mã…", "Converter…"), action: openConverter)
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            GroupBox(label: Text(L("Ứng dụng luôn tắt tiếng Việt", "Apps always in English mode")).bold()) {
                AppListEditor(list: $s.excludedApps)
                    .frame(height: 90)
                    .padding(4)
            }

            HStack {
                Text(L("Bấm \(s.switchKey.displayName) để bật/tắt tiếng Việt.", "Press \(s.switchKey.displayName) to switch."))
                    .font(.callout).foregroundColor(.secondary)
                Spacer()
                Button(L("Mặc định", "Default")) { resetDefaults() }
                Button(L("Đóng", "Close")) { NSApp.keyWindow?.close() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 660)
        .onReceive(timer) { _ in
            // Chỉ gán khi thay đổi để không bắt SwiftUI vẽ lại cả cửa sổ mỗi giây
            let trusted = KeyboardHook.hasAccessibility(prompt: false)
            let running = KeyboardHook.shared.isRunning
            if st.trusted != trusted { st.trusted = trusted }
            if st.hookRunning != running { st.hookRunning = running }
        }
    }

    private func resetDefaults() {
        s.charset = .unicode
        s.inputMethod = .telex
        s.switchKey = .ctrlShift
        s.spellCheck = true
        s.autoRestore = true
        s.modernStyle = true
        s.freeMarking = true
        s.macroEnabled = false
        s.macroInEnglish = false
        s.autoUpcaseMacro = true
        s.perAppMode = false
        s.beepOnSwitch = false
        s.fixAutocomplete = true
        s.fixApps = AppSettings.defaultFixApps
        s.clipboardHotkey = true
    }
}

/// Danh sách bundle id ứng dụng, thêm bằng cách chọn file .app.
struct AppListEditor: View {
    @Binding var list: [String]
    @StateObject private var st = SelectionState()

    var body: some View {
        HStack(alignment: .top) {
            List(list, id: \.self, selection: $st.selection) { id in
                Text(appName(id)).help(id)
            }
            .border(Color.secondary.opacity(0.3))
            VStack {
                Button(L("Thêm…", "Add…")) { addApp() }
                Button(L("Xoá", "Remove")) {
                    if let sel = st.selection { list.removeAll { $0 == sel } }
                }.disabled(st.selection == nil)
            }
        }
    }

    private func appName(_ id: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return FileManager.default.displayName(atPath: url.path) + "  (\(id))"
        }
        return id
    }

    private func addApp() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.allowsMultipleSelection = true
        if p.runModal() == .OK {
            for url in p.urls {
                if let id = Bundle(url: url)?.bundleIdentifier, !list.contains(id) { list.append(id) }
            }
        }
    }
}

// MARK: - Bảng gõ tắt

struct MacroRow: Identifiable, Hashable {
    var id: String { key }
    var key: String
    var value: String
}

struct MacroEditorView: View {
    @EnvironmentObject var s: AppSettings
    @StateObject private var st = MacroViewState()

    var rows: [MacroRow] {
        s.macros.items.map { MacroRow(key: $0.key, value: $0.value) }
            .filter { st.filter.isEmpty || $0.key.localizedCaseInsensitiveContains(st.filter) || $0.value.localizedCaseInsensitiveContains(st.filter) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    Text(L("Thay thế:", "Replace:"))
                    TextField("vn", text: $st.key).frame(width: 140)
                }
                GridRow {
                    Text(L("Bởi:", "With:"))
                    TextField("Việt Nam", text: $st.value)
                }
            }
            HStack {
                Button(L("Thêm / Sửa", "Add / Change")) {
                    s.macros.set(st.key, st.value)
                    st.key = ""; st.value = ""
                }.disabled(st.key.trimmingCharacters(in: .whitespaces).isEmpty).keyboardShortcut(.defaultAction)
                Button(L("Xoá", "Delete")) {
                    if let k = st.selection { s.macros.remove(k); st.selection = nil }
                }.disabled(st.selection == nil)
                Spacer()
                TextField(L("Tìm…", "Search…"), text: $st.filter).frame(width: 160)
            }
            Table(rows, selection: $st.selection) {
                TableColumn(L("Gõ tắt", "Macro")) { r in Text(r.key) }.width(min: 80, ideal: 120)
                TableColumn(L("Thay bằng", "Replacement")) { r in Text(r.value) }
            }
            .frame(height: 260)
            .onChange(of: st.selection) { sel in
                if let sel, let r = s.macros.items.first(where: { $0.key == sel }) {
                    st.key = r.key; st.value = r.value
                }
            }
            HStack {
                Text(L("\(s.macros.items.count) mục", "\(s.macros.items.count) items")).foregroundColor(.secondary)
                Spacer()
                Button(L("Nhập từ file…", "Import…")) { importFile() }
                Button(L("Xuất ra file…", "Export…")) { exportFile() }
                Button(L("Đóng", "Close")) { NSApp.keyWindow?.close() }
            }
            if !s.macroEnabled {
                Toggle(L("Bật gõ tắt", "Enable macro"), isOn: $s.macroEnabled)
            }
        }
        .padding(16)
        .frame(width: 520)
    }

    private func importFile() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.plainText, .text]
        if p.runModal() == .OK, let url = p.url {
            var data = (try? String(contentsOf: url, encoding: .utf8))
            if data == nil { data = try? String(contentsOf: url, encoding: .utf16) }
            guard let text = data else { return }
            let t = MacroTable.parse(text)
            var m = s.macros
            for (k, v) in t.items { m.set(k, v) }
            s.macros = m
        }
    }

    private func exportFile() {
        let p = NSSavePanel()
        p.nameFieldStringValue = "ukmacro.txt"
        if p.runModal() == .OK, let url = p.url {
            try? s.macros.serialize().write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

// MARK: - Định nghĩa kiểu gõ

struct KeyRow: Identifiable, Hashable {
    var id: String { key }
    var key: String
    var action: KeyAction
}

struct KeymapEditorView: View {
    @EnvironmentObject var s: AppSettings
    @StateObject private var st = KeymapViewState()

    private var map: [Character: KeyAction] { InputMethod.parseKeymap(s.customKeymap) }

    private var rows: [KeyRow] {
        let order = KeyAction.allCases
        return map.map { KeyRow(key: String($0.key).uppercased(), action: $0.value) }
            .sorted { (order.firstIndex(of: $0.action)!, $0.key) < (order.firstIndex(of: $1.action)!, $1.key) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("Kiểu gõ có sẵn:", "Built-in input methods:"))
                Picker("", selection: $st.builtin) {
                    ForEach([InputMethodKind.telex, .simpleTelex, .vni, .viqr], id: \.self) { Text($0.displayName).tag($0) }
                }.labelsHidden().frame(width: 140)
                Button(L("Nạp", "Load")) {
                    s.customKeymap = InputMethod.serializeKeymap(InputMethod(kind: st.builtin).map)
                }
            }
            HStack {
                Text(L("Phím:", "Key:"))
                TextField("", text: $st.key).frame(width: 40)
                    .onChange(of: st.key) { v in if v.count > 1 { st.key = String(v.suffix(1)) } }
                Picker("", selection: $st.action) {
                    ForEach(KeyAction.allCases, id: \.self) { Text("\($0.rawValue) – \($0.displayName)").tag($0) }
                }.labelsHidden().frame(width: 260)
                Button(L("Thêm / Sửa", "Add / Change")) {
                    guard let c = st.key.lowercased().first else { return }
                    var m = map
                    m[c] = st.action
                    s.customKeymap = InputMethod.serializeKeymap(m)
                    st.key = ""
                }.disabled(st.key.isEmpty)
                Button(L("Xoá", "Delete")) {
                    guard let sel = st.selection, let c = sel.lowercased().first else { return }
                    var m = map
                    m[c] = nil
                    s.customKeymap = InputMethod.serializeKeymap(m)
                    st.selection = nil
                }.disabled(st.selection == nil)
            }
            Table(rows, selection: $st.selection) {
                TableColumn(L("Phím", "Key")) { r in Text(r.key).font(.system(.body, design: .monospaced)) }.width(60)
                TableColumn(L("Tác dụng", "Action")) { r in Text("\(r.action.rawValue) – \(r.action.displayName)") }
            }
            .frame(height: 280)
            HStack {
                Button(L("Mở file…", "Load file…")) { load() }
                Button(L("Lưu file…", "Save as…")) { save() }
                Spacer()
                Button(L("Dùng kiểu gõ này", "Use this method")) { s.inputMethod = .custom }
                    .disabled(s.inputMethod == .custom)
                Button(L("Đóng", "Close")) { NSApp.keyWindow?.close() }
            }
        }
        .padding(16)
        .frame(width: 560)
    }

    private func load() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.plainText, .text]
        if p.runModal() == .OK, let url = p.url, let t = (try? String(contentsOf: url, encoding: .utf8))
            ?? (try? String(contentsOf: url, encoding: .isoLatin1)) {
            let m = InputMethod.parseKeymap(t)
            if !m.isEmpty { s.customKeymap = InputMethod.serializeKeymap(m) }
        }
    }

    private func save() {
        let p = NSSavePanel()
        p.nameFieldStringValue = "keymap.txt"
        if p.runModal() == .OK, let url = p.url {
            try? s.customKeymap.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

// MARK: - Công cụ chuyển mã

struct ConverterView: View {
    @EnvironmentObject var s: AppSettings
    @StateObject private var st = ConverterViewState()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GroupBox(label: Text(L("Bảng mã", "Character set")).bold()) {
                HStack {
                    Text(L("Nguồn:", "Source:"))
                    Picker("", selection: $s.convFrom) {
                        ForEach(Charset.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }.labelsHidden().frame(width: 190)
                    Button {
                        let t = s.convFrom; s.convFrom = s.convTo; s.convTo = t
                    } label: { Image(systemName: "arrow.left.arrow.right") }
                        .help(L("Đảo bảng mã", "Swap charset"))
                    Text(L("Đích:", "Destination:"))
                    Picker("", selection: $s.convTo) {
                        ForEach(Charset.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }.labelsHidden().frame(width: 190)
                }.padding(4)
            }
            GroupBox(label: Text(L("Lựa chọn", "Options")).bold()) {
                HStack(spacing: 18) {
                    Toggle(L("Sang chữ thường", "To lower case"), isOn: $s.convLower)
                        .onChange(of: s.convLower) { v in if v { s.convUpper = false } }
                    Toggle(L("Sang chữ hoa", "To upper case"), isOn: $s.convUpper)
                        .onChange(of: s.convUpper) { v in if v { s.convLower = false } }
                    Toggle(L("Loại bỏ dấu", "Remove tone marks"), isOn: $s.convRemoveTones)
                }.padding(4).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 10) {
                VStack(alignment: .leading) {
                    Text(L("Văn bản nguồn", "Input text")).font(.caption).foregroundColor(.secondary)
                    TextEditor(text: $st.input).font(.system(size: 13)).border(Color.secondary.opacity(0.3))
                }
                VStack(alignment: .leading) {
                    Text(L("Kết quả", "Result")).font(.caption).foregroundColor(.secondary)
                    TextEditor(text: .constant(st.output)).font(.system(size: 13)).border(Color.secondary.opacity(0.3))
                }
            }
            .frame(height: 180)
            HStack {
                Button(L("Chuyển mã văn bản", "Convert text")) {
                    st.output = CharsetConverter.convert(st.input, from: s.convFrom, to: s.convTo, options: s.convertOptions)
                }
                Button(L("Chép kết quả", "Copy result")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(st.output, forType: .string)
                }.disabled(st.output.isEmpty)
                Button(L("Chuyển mã clipboard", "Convert clipboard")) {
                    let ok = ClipboardConverter.convert(from: s.convFrom, to: s.convTo, options: s.convertOptions)
                    st.status = ok ? L("Đã chuyển mã clipboard.", "Clipboard converted.")
                        : L("Clipboard không có văn bản.", "No text in clipboard.")
                }
                Button(L("Chuyển mã file…", "Convert file…")) { convertFile() }
                Spacer()
                Button(L("Đóng", "Close")) { NSApp.keyWindow?.close() }
            }
            Text(st.status).font(.callout).foregroundColor(.secondary)
        }
        .padding(16)
        .frame(width: 640)
    }

    private func convertFile() {
        let open = NSOpenPanel()
        open.allowedContentTypes = [.plainText, .rtf, .text]
        open.message = L("Chọn file nguồn (văn bản thường hoặc RTF)", "Select input file (plain text or RTF)")
        guard open.runModal() == .OK, let src = open.url else { return }
        let save = NSSavePanel()
        save.nameFieldStringValue = src.deletingPathExtension().lastPathComponent + "-converted." + src.pathExtension
        guard save.runModal() == .OK, let dst = save.url else { return }
        do {
            if src.pathExtension.lowercased() == "rtf" {
                let attr = try NSAttributedString(url: src, options: [:], documentAttributes: nil)
                let out = ClipboardConverter.convertAttributed(attr, from: s.convFrom, to: s.convTo, options: s.convertOptions)
                let data = try out.data(from: NSRange(location: 0, length: out.length),
                                        documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
                try data.write(to: dst)
            } else {
                let raw = try Data(contentsOf: src)
                let legacy: Set<Charset> = [.tcvn3, .vniWindows, .viscii, .utf8Literal]
                var text: String?
                if legacy.contains(s.convFrom) {
                    // file mã cũ: mỗi byte là một ký tự
                    text = String(raw.map { Character(UnicodeScalar($0)) })
                } else {
                    text = String(data: raw, encoding: .utf8) ?? String(data: raw, encoding: .utf16)
                }
                guard let t = text else { throw CocoaError(.fileReadInapplicableStringEncoding) }
                let out = CharsetConverter.convert(t, from: s.convFrom, to: s.convTo, options: s.convertOptions)
                if legacy.contains(s.convTo) {
                    let bytes = out.unicodeScalars.map { $0.value < 0x100 ? UInt8($0.value) : UInt8(ascii: "?") }
                    try Data(bytes).write(to: dst)
                } else {
                    try out.write(to: dst, atomically: true, encoding: .utf8)
                }
            }
            st.status = L("Đã chuyển mã thành công: \(dst.lastPathComponent)", "Successfully converted: \(dst.lastPathComponent)")
        } catch {
            st.status = L("Lỗi: \(error.localizedDescription)", "Error: \(error.localizedDescription)")
        }
    }
}

// MARK: - Giới thiệu

struct AboutView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
            Text("UniKeyMac").font(.title).bold()
            Text(L("Phiên bản", "Version") + " " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"))
                .foregroundColor(.secondary)
            Text(L("Bộ gõ tiếng Việt cho macOS, phát triển dựa trên tính năng của UniKey 4.6 (Windows).\nUniKey là phần mềm của tác giả Phạm Kim Long. UniKeyMac là dự án độc lập, mã nguồn viết mới.",
                   "Vietnamese input method for macOS, built on the features of UniKey 4.6 (Windows).\nUniKey is by Pham Kim Long. UniKeyMac is an independent project, written from scratch."))
                .multilineTextAlignment(.center).font(.callout)
            Text(L("Kiểu gõ: Telex, VNI, VIQR, Simple Telex, tự định nghĩa\nBảng mã: Unicode, TCVN3, VNI Windows, VIQR, Unicode tổ hợp…",
                   "Input methods: Telex, VNI, VIQR, Simple Telex, user-defined\nCharsets: Unicode, TCVN3, VNI Windows, VIQR, composite Unicode…"))
                .multilineTextAlignment(.center).font(.caption).foregroundColor(.secondary)
            Button(Updater.projectURL.absoluteString.replacingOccurrences(of: "https://", with: "")) {
                Updater.openProjectPage()
            }
            .buttonStyle(.link)
            HStack {
                Button(L("Trang dự án UniKeyMac", "UniKeyMac Project Page")) { Updater.openProjectPage() }
                Button(L("Kiểm tra cập nhật", "Check for Updates")) { Updater.shared.check(userInitiated: true) }
                Button(L("Đóng", "Close")) { NSApp.keyWindow?.close() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 440)
    }
}


// MARK: - Trạng thái view (dùng ObservableObject thay cho @State)

final class SettingsViewState: ObservableObject {
    @Published var trusted = KeyboardHook.hasAccessibility(prompt: false)
    @Published var hookRunning = KeyboardHook.shared.isRunning
}

final class SelectionState: ObservableObject {
    @Published var selection: String?
}

final class MacroViewState: ObservableObject {
    @Published var key = ""
    @Published var value = ""
    @Published var selection: String?
    @Published var filter = ""
}

final class KeymapViewState: ObservableObject {
    @Published var key = ""
    @Published var action: KeyAction = .tone1
    @Published var selection: String?
    @Published var builtin: InputMethodKind = .telex
}

final class ConverterViewState: ObservableObject {
    @Published var input = ""
    @Published var output = ""
    @Published var status = ""
}
