import AppKit
import Security

/// Thông tin một bản phát hành trên GitHub.
struct ReleaseInfo {
    let version: String
    let notes: String
    let zipURL: URL?
}

/// Kiểm tra và cài bản mới từ GitHub Releases.
///
/// Bản phát hành (Info.plist có `UKMReleaseBuild`) được ký bằng cùng một chứng chỉ, nên có thể tự thay
/// bằng bản mới mà macOS vẫn giữ quyền Trợ năng. Bản build từ mã nguồn chỉ được báo có bản mới,
/// kèm lệnh cập nhật. Mọi hàm của lớp này chạy trên main thread.
final class Updater {
    static let shared = Updater()

    static let repo = "vtanhtbh/UniKeyMac"
    /// Trang dự án UniKeyMac trên GitHub.
    static let projectURL = URL(string: "https://github.com/\(repo)")!

    static func openProjectPage() {
        NSWorkspace.shared.open(projectURL)
    }
    /// Lệnh cập nhật cho bản build từ mã nguồn: dùng đúng thư mục mã nguồn đã build ra bản này
    /// (script build ghi vào Info.plist). Nếu thư mục không còn thì tải lại mã nguồn về ~/UniKeyMac.
    static var sourceUpdateCommand: String {
        let fallback = "~/UniKeyMac"
        var dir = fallback
        if let d = Bundle.main.object(forInfoDictionaryKey: "UKMSourceDir") as? String,
           FileManager.default.fileExists(atPath: (d as NSString).appendingPathComponent("scripts/build_app.sh")) {
            dir = "'" + d.replacingOccurrences(of: "'", with: "'\\''") + "'"
        } else if !FileManager.default.fileExists(atPath: NSHomeDirectory() + "/UniKeyMac/scripts/build_app.sh") {
            return "git clone https://github.com/\(repo).git \(fallback) && cd \(fallback) && ./scripts/build_app.sh --install"
        }
        return "cd \(dir) && git pull && ./scripts/build_app.sh --install"
    }
    private static let checkInterval: TimeInterval = 24 * 3600

    private let settings = AppSettings.shared
    /// Bản mới hơn bản đang chạy (nếu đã tìm thấy).
    private(set) var available: ReleaseInfo?
    private var checking = false
    private var installing = false
    private var promptedVersion: String?
    private var timer: Timer?
    private var progressWindow: NSWindow?

    private init() {}

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    /// Có thể tự cài bản mới: là bản phát hành và có quyền ghi vào thư mục chứa ứng dụng.
    var canSelfUpdate: Bool {
        guard Bundle.main.object(forInfoDictionaryKey: "UKMReleaseBuild") as? Bool == true else { return false }
        let app = Bundle.main.bundlePath
        let fm = FileManager.default
        return fm.isWritableFile(atPath: (app as NSString).deletingLastPathComponent) && fm.isWritableFile(atPath: app)
    }

    // MARK: Kiểm tra

    /// Tự kiểm tra 15 giây sau khi mở, rồi mỗi giờ xem đã quá 24 giờ kể từ lần trước chưa.
    func start() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in self?.checkIfDue() }
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in self?.checkIfDue() }
    }

    private func checkIfDue() {
        guard settings.autoCheckUpdates else { return }
        if let last = settings.lastUpdateCheck, Date().timeIntervalSince(last) < Self.checkInterval { return }
        check(userInitiated: false)
    }

    func check(userInitiated: Bool) {
        guard !checking, !installing else { return }
        checking = true
        Self.fetchLatest { [weak self] result in
            guard let self else { return }
            self.checking = false
            switch result {
            case .failure(let error):
                if userInitiated {
                    self.showMessage(L("Không kiểm tra được bản mới", "Could not check for updates"), error.localizedDescription)
                }
            case .success(let release):
                self.settings.lastUpdateCheck = Date()
                guard let release, Self.isVersion(release.version, newerThan: self.currentVersion) else {
                    self.available = nil
                    if userInitiated {
                        self.showMessage(L("Bạn đang dùng bản mới nhất", "You're up to date"),
                                         L("UniKeyMac \(self.currentVersion) là phiên bản mới nhất.",
                                           "UniKeyMac \(self.currentVersion) is the latest version."))
                    }
                    return
                }
                self.available = release
                let skipped = release.version == self.settings.skippedVersion
                if userInitiated || (!skipped && self.promptedVersion != release.version) {
                    self.promptedVersion = release.version
                    self.prompt(release)
                }
            }
        }
    }

    /// Hỏi lại về bản mới đã tìm thấy (mục "Cập nhật lên…" trên menu).
    func promptAvailable() {
        if let r = available { prompt(r) }
    }

    enum UpdateError: LocalizedError {
        case message(String)
        var errorDescription: String? {
            switch self { case .message(let s): return s }
        }
    }

    /// Lấy bản phát hành mới nhất. nil nếu repo chưa có bản phát hành nào. Gọi lại trên main thread.
    private static func fetchLatest(_ done: @escaping (Result<ReleaseInfo?, Error>) -> Void) {
        let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("UniKeyMac/\(shared.currentVersion)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { data, response, error in
            let result: Result<ReleaseInfo?, Error>
            if let error {
                result = .failure(error)
            } else if let http = response as? HTTPURLResponse, http.statusCode == 404 {
                result = .success(nil)
            } else if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                result = .failure(UpdateError.message("GitHub: HTTP \(http.statusCode)"))
            } else if let data, let release = parse(data) {
                result = .success(release)
            } else {
                result = .failure(UpdateError.message(L("Dữ liệu từ GitHub không hợp lệ", "Invalid response from GitHub")))
            }
            DispatchQueue.main.async { done(result) }
        }.resume()
    }

    private static func parse(_ data: Data) -> ReleaseInfo? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else { return nil }
        let assets = json["assets"] as? [[String: Any]] ?? []
        let zip = assets.first { ($0["name"] as? String)?.lowercased().hasSuffix(".zip") == true }
        let zipURL = (zip?["browser_download_url"] as? String).flatMap(URL.init(string:))
        return ReleaseInfo(version: normalize(tag), notes: json["body"] as? String ?? "", zipURL: zipURL)
    }

    static func normalize(_ v: String) -> String {
        v.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
    }

    /// So sánh phiên bản dạng số (1.10.0 > 1.9.2).
    static func isVersion(_ a: String, newerThan b: String) -> Bool {
        let x = normalize(a).split(separator: ".").map { Int($0) ?? 0 }
        let y = normalize(b).split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    // MARK: Hộp thoại

    private func prompt(_ r: ReleaseInfo) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L("Có phiên bản mới: UniKeyMac \(r.version)", "A new version is available: UniKeyMac \(r.version)")
        var info = L("Bạn đang dùng bản \(currentVersion).", "You have version \(currentVersion).")
        let notes = r.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            info += "\n\n" + (notes.count > 800 ? String(notes.prefix(800)) + "…" : notes)
        }
        let oneClick = canSelfUpdate && r.zipURL != nil
        if oneClick {
            alert.informativeText = info
            alert.addButton(withTitle: L("Cập nhật ngay", "Update Now"))
            alert.addButton(withTitle: L("Để sau", "Later"))
            alert.addButton(withTitle: L("Bỏ qua bản này", "Skip This Version"))
            switch alert.runModal() {
            case .alertFirstButtonReturn: install(r)
            case .alertThirdButtonReturn: settings.skippedVersion = r.version
            default: break
            }
        } else {
            info += "\n\n" + L("Bản đang dùng được build từ mã nguồn. Để cập nhật, chạy lệnh sau trong Terminal:",
                               "This copy was built from source. To update, run in Terminal:")
                + "\n" + Self.sourceUpdateCommand
            alert.informativeText = info
            alert.addButton(withTitle: L("Sao chép lệnh cập nhật", "Copy Update Command"))
            alert.addButton(withTitle: L("Mở trang dự án UniKeyMac", "Open UniKeyMac Project Page"))
            alert.addButton(withTitle: L("Để sau", "Later"))
            alert.addButton(withTitle: L("Bỏ qua bản này", "Skip This Version"))
            switch alert.runModal() {
            case .alertFirstButtonReturn:
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(Self.sourceUpdateCommand, forType: .string)
            case .alertSecondButtonReturn: Self.openProjectPage()
            case NSApplication.ModalResponse(rawValue: 1003): // nút thứ tư
                settings.skippedVersion = r.version
            default: break
            }
        }
    }

    private func showMessage(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }

    private func showProgress() {
        let label = NSTextField(labelWithString: L("Đang tải và kiểm tra bản cập nhật…", "Downloading and verifying the update…"))
        let spinner = NSProgressIndicator()
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.startAnimation(nil)
        let stack = NSStackView(views: [spinner, label])
        stack.orientation = .horizontal
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
        let w = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        w.title = "UniKeyMac"
        w.contentView = stack
        w.isReleasedWhenClosed = false
        w.center()
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        progressWindow = w
    }

    // MARK: Cài bản mới

    private func install(_ r: ReleaseInfo) {
        guard let zipURL = r.zipURL, !installing else { return }
        installing = true
        showProgress()
        let current = currentVersion
        URLSession.shared.downloadTask(with: zipURL) { tmp, response, error in
            // File tạm bị xoá khi hàm này trả về: xử lý ngay trên luồng này.
            let result = Result { () -> (app: URL, work: URL) in
                if let error { throw error }
                if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                    throw UpdateError.message(L("Tải về lỗi: HTTP \(http.statusCode)", "Download failed: HTTP \(http.statusCode)"))
                }
                guard let tmp else { throw UpdateError.message(L("Tải về lỗi", "Download failed")) }
                return try Self.prepare(downloaded: tmp, expectedVersion: r.version, currentVersion: current)
            }
            DispatchQueue.main.async {
                self.progressWindow?.close()
                self.progressWindow = nil
                switch result {
                case .success(let p):
                    self.relaunch(into: p.app, work: p.work)
                case .failure(let e):
                    self.installing = false
                    NSApp.activate(ignoringOtherApps: true)
                    let alert = NSAlert()
                    alert.messageText = L("Không cập nhật được", "Update failed")
                    alert.informativeText = e.localizedDescription
                    alert.addButton(withTitle: L("Mở trang dự án UniKeyMac", "Open UniKeyMac Project Page"))
                    alert.addButton(withTitle: L("Đóng", "Close"))
                    if alert.runModal() == .alertFirstButtonReturn { Self.openProjectPage() }
                }
            }
        }.resume()
    }

    /// Giải nén và kiểm tra bản tải về. Trả về đường dẫn ứng dụng mới và thư mục tạm.
    private static func prepare(downloaded: URL, expectedVersion: String, currentVersion: String) throws
        -> (app: URL, work: URL) {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("UniKeyMacUpdate-\(UUID().uuidString)")
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        do {
            let zip = work.appendingPathComponent("update.zip")
            try fm.moveItem(at: downloaded, to: zip)
            let out = work.appendingPathComponent("unpacked")
            try run("/usr/bin/ditto", ["-x", "-k", zip.path, out.path])
            let items = try fm.contentsOfDirectory(at: out, includingPropertiesForKeys: nil)
            guard let app = items.first(where: { $0.pathExtension == "app" }) else {
                throw UpdateError.message(L("Gói cập nhật không chứa ứng dụng", "The update contains no app"))
            }
            try verifySignature(app)
            let version = Bundle(url: app)?.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
            guard normalize(version) == normalize(expectedVersion), isVersion(version, newerThan: currentVersion) else {
                throw UpdateError.message(L("Phiên bản trong gói cập nhật không khớp (\(version))",
                                            "Unexpected version in the update (\(version))"))
            }
            // Bỏ cờ cách ly để Gatekeeper không hỏi lại
            try? run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", app.path])
            return (app, work)
        } catch {
            try? fm.removeItem(at: work)
            throw error
        }
    }

    /// Bản mới phải thoả "yêu cầu chỉ định" (designated requirement) của bản đang chạy: cùng mã định danh,
    /// cùng chứng chỉ ký. Nhờ vậy macOS coi là cùng một ứng dụng và giữ nguyên quyền Trợ năng.
    private static func verifySignature(_ app: URL) throws {
        let bad = UpdateError.message(L("Chữ ký của bản cập nhật không hợp lệ hoặc không khớp với bản đang dùng",
                                        "The update's signature is invalid or does not match this app"))
        var me: SecCode?
        var meStatic: SecStaticCode?
        var requirement: SecRequirement?
        guard SecCodeCopySelf([], &me) == errSecSuccess, let me,
              SecCodeCopyStaticCode(me, [], &meStatic) == errSecSuccess, let meStatic,
              SecCodeCopyDesignatedRequirement(meStatic, [], &requirement) == errSecSuccess, let requirement
        else { throw bad }
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { throw bad }
        let flags = SecCSFlags(rawValue: SecCSFlags.RawValue(kSecCSCheckAllArchitectures | kSecCSStrictValidate
            | kSecCSCheckNestedCode))
        guard SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess else { throw bad }
    }

    private static func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            throw UpdateError.message("\((tool as NSString).lastPathComponent) exit \(p.terminationStatus)")
        }
    }

    /// Chạy một script tách rời: chờ ứng dụng thoát, thay bản cũ (giữ .old để khôi phục nếu lỗi), mở bản mới.
    private func relaunch(into newApp: URL, work: URL) {
        let dest = Bundle.main.bundlePath
        let script = """
            pid="$1"; new="$2"; dest="$3"; work="$4"
            for i in $(seq 1 300); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
            rm -rf "$dest.old"
            if mv "$dest" "$dest.old"; then
                if mv "$new" "$dest"; then rm -rf "$dest.old"; else mv "$dest.old" "$dest"; fi
            fi
            rm -rf "$work"
            open "$dest"
            """
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", script, "sh", String(ProcessInfo.processInfo.processIdentifier), newApp.path, dest, work.path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
        } catch {
            installing = false
            try? FileManager.default.removeItem(at: work)
            showMessage(L("Không cập nhật được", "Update failed"), error.localizedDescription)
            return
        }
        NSLog("UniKeyMac: installing update, relaunching")
        NSApp.terminate(nil)
    }
}
