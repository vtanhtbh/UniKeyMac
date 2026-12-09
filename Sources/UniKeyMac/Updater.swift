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
            dir = shellQuote(d)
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
        watchSourceUpdate()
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
            info += "\n\n" + L("Bản đang dùng được build từ mã nguồn. Bấm \"Cập nhật ngay\" để tự tải mã nguồn mới, build và cài lại (khoảng 1–2 phút).",
                               "This copy was built from source. Click \"Update Now\" to download the latest source, rebuild and reinstall (about 1–2 minutes).")
            alert.informativeText = info
            alert.addButton(withTitle: L("Cập nhật ngay", "Update Now"))
            alert.addButton(withTitle: L("Sao chép lệnh cập nhật", "Copy Update Command"))
            alert.addButton(withTitle: L("Mở trang dự án UniKeyMac", "Open UniKeyMac Project Page"))
            alert.addButton(withTitle: L("Để sau", "Later"))
            alert.addButton(withTitle: L("Bỏ qua bản này", "Skip This Version"))
            switch alert.runModal() {
            case .alertFirstButtonReturn:
                runSourceUpdate(to: r.version)
            case .alertSecondButtonReturn:
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(Self.sourceUpdateCommand, forType: .string)
            case .alertThirdButtonReturn: Self.openProjectPage()
            case NSApplication.ModalResponse(rawValue: 1004): // nút thứ năm
                settings.skippedVersion = r.version
            default: break
            }
        }
    }

    // MARK: Cập nhật bản build từ mã nguồn (chạy ngầm)

    static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static var supportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("UniKeyMac", isDirectory: true)
    }
    /// Có mặt khi đang chờ kết quả cập nhật; nội dung là phiên bản cần cập nhật lên.
    private static var pendingFile: URL { supportDir.appendingPathComponent("update-pending") }
    /// Script ghi mã thoát của lệnh cập nhật vào đây khi chạy xong.
    private static var resultFile: URL { supportDir.appendingPathComponent("update-result") }
    private static var logFile: URL { supportDir.appendingPathComponent("update.log") }
    private static var scriptFile: URL { supportDir.appendingPathComponent("update.sh") }
    /// Quá thời gian này mà chưa có kết quả thì coi như lần cập nhật đã bị bỏ dở.
    private static let pendingTimeout: TimeInterval = 30 * 60
    private var watchTimer: Timer?
    private var sourceProgress: SourceUpdateWindow?

    /// Chạy lệnh cập nhật ngầm (không mở Terminal), hiện tiến trình trong cửa sổ cập nhật.
    /// Lệnh build sẽ thoát bản đang chạy và mở bản mới; kết quả được ghi ra file để bản đang chạy
    /// (khi lỗi) hoặc bản mới (khi thành công) báo cho người dùng.
    private func runSourceUpdate(to version: String) {
        let fm = FileManager.default
        if let age = Self.pendingAge(), age < Self.pendingTimeout {
            if let w = sourceProgress { w.show() } else {
                showMessage(L("Đang cập nhật", "Update in progress"),
                            L("UniKeyMac đang được cập nhật. Vui lòng chờ.", "UniKeyMac is being updated. Please wait."))
            }
            return
        }
        let q = Self.shellQuote
        let script = """
            #!/bin/bash
            export PATH="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin:$PATH"
            export GIT_TERMINAL_PROMPT=0
            RES=\(q(Self.resultFile.path))
            exec >\(q(Self.logFile.path)) 2>&1 </dev/null
            cd ~ || { echo 1 > "$RES"; exit 1; }
            echo "==> Tải mã nguồn mới"
            ( \(Self.sourceUpdateCommand) )
            code=$?
            echo "$code" > "$RES"
            if [ "$code" -ne 0 ]; then
                pgrep -x UniKeyMac >/dev/null || open \(q(Bundle.main.bundlePath))
            fi
            """
        do {
            try fm.createDirectory(at: Self.supportDir, withIntermediateDirectories: true)
            try? fm.removeItem(at: Self.resultFile)
            try? fm.removeItem(at: Self.logFile)
            try script.write(to: Self.scriptFile, atomically: true, encoding: .utf8)
            try version.write(to: Self.pendingFile, atomically: true, encoding: .utf8)
            // Tiến trình tách rời: vẫn chạy tiếp khi lệnh cài đặt thoát ứng dụng này
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/nohup")
            p.arguments = ["/bin/bash", Self.scriptFile.path]
            p.standardInput = FileHandle.nullDevice
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            try p.run()
        } catch {
            try? fm.removeItem(at: Self.pendingFile)
            showMessage(L("Không chạy được lệnh cập nhật", "Could not start the update"), error.localizedDescription)
            return
        }
        let w = SourceUpdateWindow(version: version)
        sourceProgress = w
        w.show()
        watchSourceUpdate()
    }

    private static func pendingAge() -> TimeInterval? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: pendingFile.path),
              let date = attrs[.modificationDate] as? Date else { return nil }
        return Date().timeIntervalSince(date)
    }

    /// Theo dõi kết quả cập nhật (khi mở ứng dụng và sau khi bấm "Cập nhật ngay").
    private func watchSourceUpdate() {
        guard watchTimer == nil, Self.pendingAge() != nil else { return }
        checkSourceUpdateResult()
        guard Self.pendingAge() != nil else { return }
        watchTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.checkSourceUpdateResult()
        }
    }

    private func stopWatching() {
        watchTimer?.invalidate()
        watchTimer = nil
    }

    /// Nhật ký cập nhật, đã bỏ mã màu của terminal.
    private static func readLog() -> String {
        let raw = (try? String(contentsOf: logFile, encoding: .utf8)) ?? ""
        return raw.replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[A-Za-z]", with: "", options: .regularExpression)
    }

    private func checkSourceUpdateResult() {
        let fm = FileManager.default
        guard let age = Self.pendingAge() else { stopWatching(); return }
        let target = (try? String(contentsOf: Self.pendingFile, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let raw = try? String(contentsOf: Self.resultFile, encoding: .utf8) else {
            sourceProgress?.update(log: Self.readLog())
            if age > Self.pendingTimeout {
                // Không có kết quả (tiến trình bị dừng giữa chừng…): bỏ qua
                try? fm.removeItem(at: Self.pendingFile)
                stopWatching()
                sourceProgress?.close()
                sourceProgress = nil
            }
            return
        }
        stopWatching()
        let code = Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)) ?? -1
        if code == 0, relaunchIfReplacedOnDisk() { return }
        try? fm.removeItem(at: Self.pendingFile)
        try? fm.removeItem(at: Self.resultFile)
        sourceProgress?.close()
        sourceProgress = nil
        if code == 0 {
            available = nil
            showMessage(L("Cập nhật thành công", "Update succeeded"),
                        L("UniKeyMac đã được cập nhật và đang chạy bản \(currentVersion).",
                          "UniKeyMac has been updated and is now running version \(currentVersion)."))
        } else {
            showSourceUpdateFailure(target: target, code: code, log: Self.readLog())
        }
    }

    /// Bản mới đã được cài nhưng tiến trình này (bản cũ) vẫn chạy: mở lại từ đĩa.
    /// Giữ nguyên file kết quả để bản mới báo "Cập nhật thành công".
    private func relaunchIfReplacedOnDisk() -> Bool {
        let path = Bundle.main.bundlePath
        guard let disk = NSDictionary(contentsOfFile: path + "/Contents/Info.plist")?["CFBundleShortVersionString"] as? String,
              normalize(disk) != normalize(currentVersion) else { return false }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "for i in $(seq 1 100); do kill -0 \"$1\" 2>/dev/null || break; sleep 0.1; done; open \"$2\"",
                       "sh", String(ProcessInfo.processInfo.processIdentifier), path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        NSLog("UniKeyMac: newer version installed on disk (%@), relaunching", disk)
        NSApp.terminate(nil)
        return true
    }

    private func normalize(_ v: String) -> String { Self.normalize(v) }

    /// Thông báo lỗi gọn: một câu tóm tắt, nhật ký đầy đủ nằm trong khung cuộn được.
    private func showSourceUpdateFailure(target: String, code: Int, log: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("Không cập nhật được", "Update failed")
        alert.informativeText = L("Cập nhật lên bản \(target) không thành công (mã lỗi \(code)). Bạn vẫn đang dùng bản \(currentVersion). Chi tiết lỗi:",
                                  "Updating to \(target) failed (exit code \(code)). You are still on version \(currentVersion). Details:")
        let text = log.trimmingCharacters(in: .whitespacesAndNewlines)
        let scroll = SourceUpdateWindow.makeLogView(width: 440, height: 150)
        let tv = scroll.documentView as! NSTextView
        tv.string = text.isEmpty ? L("(Không có nhật ký)", "(No log)") : text
        // Cuộn tới dòng lỗi đầu tiên (nếu có), không thì tới cuối
        let ns = tv.string as NSString
        let err = ns.range(of: "error", options: .caseInsensitive)
        tv.scrollRangeToVisible(err.location != NSNotFound ? err : NSRange(location: ns.length, length: 0))
        alert.accessoryView = scroll
        alert.addButton(withTitle: L("Đóng", "Close"))
        alert.addButton(withTitle: L("Sao chép chi tiết lỗi", "Copy Details"))
        alert.addButton(withTitle: L("Mở trang dự án UniKeyMac", "Open UniKeyMac Project Page"))
        switch alert.runModal() {
        case .alertSecondButtonReturn:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        case .alertThirdButtonReturn: Self.openProjectPage()
        default: break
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

/// Cửa sổ tiến trình khi cập nhật bản build từ mã nguồn: bước hiện tại, thanh tiến trình
/// và nhật ký (ẩn mặc định, bấm "Chi tiết" để xem).
final class SourceUpdateWindow {
    /// Các bước theo thứ tự xuất hiện trong nhật ký (dòng "==> …" của script cập nhật và script build).
    private static let steps: [(marker: String, title: String)] = [
        ("Tải mã nguồn mới", L("Đang tải mã nguồn mới…", "Downloading the latest source…")),
        ("Kiểm thử engine", L("Đang kiểm thử bộ gõ…", "Testing the engine…")),
        ("Build ứng dụng", L("Đang build ứng dụng…", "Building the app…")),
        ("Đóng gói", L("Đang đóng gói…", "Packaging…")),
        ("Ký", L("Đang ký ứng dụng…", "Signing…")),
        ("Cài vào", L("Đang cài đặt và mở lại UniKeyMac…", "Installing and relaunching…")),
    ]

    private let window: NSWindow
    private let status = NSTextField(labelWithString: "")
    private let bar = NSProgressIndicator()
    private let logScroll: NSScrollView
    private let toggle: NSButton
    private var lastLog = ""

    static func makeLogView(width: CGFloat, height: CGFloat) -> NSScrollView {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.autohidesScrollers = true
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        tv.isEditable = false
        tv.isSelectable = true
        tv.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
        tv.textContainerInset = NSSize(width: 4, height: 4)
        tv.isVerticallyResizable = true
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        scroll.documentView = tv
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.widthAnchor.constraint(equalToConstant: width).isActive = true
        scroll.heightAnchor.constraint(equalToConstant: height).isActive = true
        return scroll
    }

    init(version: String) {
        let title = NSTextField(labelWithString: L("Đang cập nhật UniKeyMac lên bản \(version)", "Updating UniKeyMac to \(version)"))
        title.font = .boldSystemFont(ofSize: 13)
        status.font = .systemFont(ofSize: 12)
        status.textColor = .secondaryLabelColor
        status.stringValue = Self.steps[0].title
        bar.style = .bar
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = Double(Self.steps.count)
        bar.doubleValue = 0.3
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.widthAnchor.constraint(equalToConstant: 380).isActive = true
        logScroll = Self.makeLogView(width: 380, height: 130)
        logScroll.isHidden = true
        toggle = NSButton(title: L("Chi tiết", "Details"), target: nil, action: nil)
        toggle.bezelStyle = .disclosure
        toggle.setButtonType(.pushOnPushOff)
        toggle.title = ""
        let toggleLabel = NSTextField(labelWithString: L("Chi tiết", "Details"))
        toggleLabel.font = .systemFont(ofSize: 11)
        let toggleRow = NSStackView(views: [toggle, toggleLabel])
        toggleRow.spacing = 4
        let stack = NSStackView(views: [title, status, bar, toggleRow, logScroll])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.setCustomSpacing(12, after: bar)
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
        window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "UniKeyMac"
        window.contentView = stack
        window.isReleasedWhenClosed = false
        toggle.target = self
        toggle.action = #selector(toggleLog)
    }

    @objc private func toggleLog() {
        logScroll.isHidden = toggle.state != .on
        window.layoutIfNeeded()
        window.setContentSize(window.contentView!.fittingSize)
    }

    func show() {
        window.setContentSize(window.contentView!.fittingSize)
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close() { window.close() }

    func update(log: String) {
        guard log != lastLog else { return }
        lastLog = log
        let markers = log.split(separator: "\n").filter { $0.hasPrefix("==> ") }
        if let last = markers.last,
           let i = Self.steps.lastIndex(where: { last.dropFirst(4).hasPrefix($0.marker) }) {
            status.stringValue = Self.steps[i].title
            bar.doubleValue = Double(i) + 0.5
        }
        let tv = logScroll.documentView as! NSTextView
        let atBottom = (logScroll.verticalScroller?.floatValue ?? 1) > 0.98 || tv.string.isEmpty
        tv.string = log
        if atBottom { tv.scrollToEndOfDocument(nil) }
    }
}
