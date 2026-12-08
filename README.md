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
| Tự cập nhật | ✅ Báo có bản mới, cập nhật một chạm (bản tải từ GitHub Releases) |
| IME/clipboard cho Unicode (riêng Windows) | ➖ Không cần trên macOS |
| — | ➕ Sửa lỗi gợi ý (autocomplete) trên thanh địa chỉ trình duyệt, Excel, ứng dụng Electron (Zalo, Slack…) và ô tìm kiếm Spotlight |
| — | ➕ Gõ tắt kiểu `vdd` → vđ, `ddc` → đc, `ddk` → đk như UniKey |

## Tải bản dựng sẵn

1. Vào trang [Releases](https://github.com/vtanhtbh/UniKeyMac/releases/latest), tải file `UniKeyMac-x.y.z.zip`.
2. Mở file zip, kéo **UniKeyMac.app** vào thư mục **Applications**.
3. Lần mở đầu tiên: **chuột phải vào UniKeyMac › Mở › Mở**. Ứng dụng được ký bằng chứng chỉ riêng của dự án (không qua Apple), nên macOS hỏi xác nhận một lần; các lần cập nhật sau không hỏi lại.
4. Cấp quyền Trợ năng như hướng dẫn bên dưới.

### Cập nhật tự động

UniKeyMac tự kiểm tra bản mới mỗi ngày một lần (tắt được trong Bảng điều khiển › *Tự động kiểm tra cập nhật*) hoặc khi bấm **Kiểm tra cập nhật…** trên menu. Khi có bản mới:

- Bản tải từ Releases: bấm **Cập nhật ngay**, ứng dụng tự tải về, kiểm tra chữ ký, thay bản cũ và mở lại. Quyền Trợ năng được giữ nguyên.
- Bản tự build từ mã nguồn: ứng dụng báo có bản mới và đưa lệnh cập nhật để dán vào Terminal.

Ứng dụng chỉ đọc trang Releases công khai trên GitHub, không gửi dữ liệu nào của người dùng.

## Cài từ mã nguồn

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

## Phát hành phiên bản mới (dành cho người duy trì)

```bash
./scripts/release.sh 1.1.0
```

Script kiểm thử, build bản phát hành ký bằng chứng chỉ **UniKeyMac Local Signing**, nén `build/UniKeyMac-1.1.0.zip`, tạo commit + tag `v1.1.0`, đẩy lên GitHub rồi mở trang tạo Release. Việc còn lại: viết "Có gì mới", đính kèm file zip và bấm **Publish release**.

> Mọi bản phát hành phải ký bằng **cùng một** chứng chỉ thì người dùng mới cập nhật được mà không mất quyền Trợ năng. Hãy sao lưu chứng chỉ: Keychain Access › Đăng nhập › Chứng chỉ của tôi › chuột phải *UniKeyMac Local Signing* › Xuất… (định dạng `.p12`, đặt mật khẩu) và cất ở nơi an toàn.

## Cách hoạt động

- `Sources/VietEngine` – lõi bộ gõ (không phụ thuộc giao diện): phân tích âm tiết, đặt dấu, kiểm tra chính tả, khôi phục phím, gõ tắt, bảng mã.
- `Sources/UniKeyMac` – ứng dụng thanh menu: bắt phím bằng `CGEventTap`, gửi thao tác "xoá lùi + gõ lại" (giống cách UniKey làm trên Windows), các cửa sổ cài đặt.
- `Sources/EngineTests` – bộ kiểm thử (`swift run EngineTests`), đối chiếu bảng mã VISCII/TCVN3 với `iconv` của hệ thống.

Cấu hình lưu trong `UserDefaults` (`local.unikeymac.app`), bảng gõ tắt lưu tại `~/Library/Application Support/UniKeyMac/ukmacro.txt`.

## Giấy phép

Phát hành theo giấy phép MIT (xem [LICENSE](LICENSE)).

UniKey là phần mềm của tác giả Phạm Kim Long. UniKeyMac là dự án độc lập, được phát triển dựa trên tính năng của UniKey. Mã nguồn được viết mới, không dùng lại mã của UniKey.
