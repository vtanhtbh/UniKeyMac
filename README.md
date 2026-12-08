# UniKeyMac – Bộ gõ tiếng Việt cho macOS

Bản chuyển thể **không chính thức** của UniKey 4.6 RC2 (Windows) sang macOS. Mã nguồn viết mới hoàn toàn bằng Swift, chỉ cần Command Line Tools để build (không cần Xcode).

## Chức năng (đối chiếu UniKey 4.6)

| UniKey (Windows) | UniKeyMac |
|---|---|
| Kiểu gõ Telex, VNI, VIQR, Simple Telex, tự định nghĩa (keymap.txt) | ✅ Đủ cả 5. Đọc/ghi được file `keymap.txt` của UniKey |
| Bảng mã khi gõ: Unicode, TCVN3 (ABC), VNI Windows, VIQR, Unicode tổ hợp | ✅ |
| Phím chuyển Ctrl+Shift / Alt+Z | ✅ Ctrl+Shift, ⌘+Shift, Ctrl+Option, Option+Z |
| Bật kiểm tra chính tả | ✅ |
| Tự động khôi phục phím với từ sai | ✅ (vd: gõ `text`, `windows`, `class` không bị bỏ dấu) |
| Dùng oà, uý (thay vì òa, úy) | ✅ |
| Cho phép gõ tự do | ✅ |
| Gõ tắt (macro), gõ tắt cả khi tắt tiếng Việt, tự viết hoa theo khoá | ✅ Có trình soạn bảng gõ tắt, nhập/xuất file |
| Bật/tắt tiếng Việt theo từng ứng dụng | ✅ Cộng thêm danh sách ứng dụng luôn tắt tiếng Việt |
| Kêu bíp khi chuyển chế độ | ✅ |
| Khởi động cùng hệ thống | ✅ (SMAppService) |
| Giao diện tiếng Việt / tiếng Anh | ✅ |
| Công cụ chuyển mã (Toolkit): Unicode, TCVN3, VNI, VIQR, VISCII, CP1258, UTF-8, NCR Dec/Hex, Unicode C string; chữ hoa/thường, bỏ dấu; clipboard, file TXT/RTF | ✅ Phím tắt Ctrl+Shift+F9 chuyển mã clipboard |
| Tự cập nhật, IME/clipboard cho Unicode (riêng Windows) | ➖ Không cần trên macOS |
| — | ➕ Sửa lỗi gợi ý (autocomplete) trên thanh địa chỉ trình duyệt, Excel, ứng dụng Electron (Zalo, Slack…) và ô tìm kiếm Spotlight |
| — | ➕ Gõ tắt kiểu `vdd` → vđ, `ddc` → đc, `ddk` → đk như UniKey |

## Cài đặt

Yêu cầu: macOS 13 trở lên, Xcode hoặc Command Line Tools (`xcode-select --install`), git 2.29 trở lên.

Mở Terminal, dán lệnh sau rồi nhấn Enter (tải mã nguồn, kiểm thử, build, cài vào /Applications và mở ứng dụng):

```bash
git clone https://github.com/vtanhtbh/UniKeyMac.git ~/UniKeyMac && cd ~/UniKeyMac && ./scripts/build_app.sh --install
```

Cập nhật lên phiên bản mới nhất:

```bash
cd ~/UniKeyMac && git pull && ./scripts/build_app.sh --install
```

Bỏ `--install` nếu chỉ muốn build ra `build/UniKeyMac.app`.

Lần đầu chạy, cấp quyền tại **Cài đặt hệ thống › Quyền riêng tư & Bảo mật › Trợ năng** → bật **UniKeyMac**. Bộ gõ tự hoạt động ngay khi có quyền, không cần mở lại.

> Mặc định ứng dụng được ký ad-hoc. Sau mỗi lần build lại, macOS coi đó là ứng dụng mới: vào mục Trợ năng, xoá UniKeyMac cũ (nút −) rồi cấp quyền lại.
> Để khỏi phải cấp lại, tạo một chứng chỉ ký mã tự ký tên **UniKeyMac Local Signing** trong Keychain Access (Trợ lý chứng chỉ › Tạo chứng chỉ, loại *Ký mã*); script build sẽ tự dùng chứng chỉ này.

Nên dùng bàn phím **ABC / U.S.** của macOS và tắt bộ gõ tiếng Việt có sẵn của macOS để tránh xử lý trùng.

## Cách hoạt động

- `Sources/VietEngine` – lõi bộ gõ (không phụ thuộc giao diện): phân tích âm tiết, đặt dấu, kiểm tra chính tả, khôi phục phím, gõ tắt, bảng mã.
- `Sources/UniKeyMac` – ứng dụng thanh menu: bắt phím bằng `CGEventTap`, gửi thao tác "xoá lùi + gõ lại" (giống cách UniKey làm trên Windows), các cửa sổ cài đặt.
- `Sources/EngineTests` – bộ kiểm thử (`swift run EngineTests`), đối chiếu bảng mã VISCII/TCVN3 với `iconv` của hệ thống.

Cấu hình lưu trong `UserDefaults` (`local.unikeymac.app`), bảng gõ tắt lưu tại `~/Library/Application Support/UniKeyMac/ukmacro.txt`.

## Giấy phép

Phát hành theo giấy phép MIT (xem [LICENSE](LICENSE)).

UniKey là phần mềm của tác giả Phạm Kim Long. UniKeyMac là dự án độc lập, được phát triển dựa trên tính năng của UniKey. Mã nguồn được viết mới, không dùng lại mã của UniKey.
