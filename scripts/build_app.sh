#!/bin/bash
# Build UniKeyMac.app (không cần Xcode, chỉ cần Command Line Tools)
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
APP="$ROOT/build/UniKeyMac.app"
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"

# Tuỳ chọn: --install (cài vào /Applications và mở), --release (bản phát hành: bắt buộc ký bằng chứng chỉ)
INSTALL=0
RELEASE=0
for arg in "$@"; do
    case "$arg" in
        --install) INSTALL=1 ;;
        --release) RELEASE=1 ;;
        *) echo "Tuỳ chọn không hợp lệ: $arg (dùng --install, --release)" >&2; exit 1 ;;
    esac
done

CERT_NAME="UniKeyMac Local Signing"
CERT_HASH="$(security find-identity -p codesigning 2>/dev/null | awk -v n="\"$CERT_NAME\"" '$0 ~ n {print $2; exit}')"
if [[ $RELEASE == 1 && -z "$CERT_HASH" ]]; then
    echo "Bản phát hành phải ký bằng chứng chỉ \"$CERT_NAME\" (không tìm thấy trong Keychain)." >&2
    exit 1
fi

echo "==> Kiểm thử engine"
swift build -c release --product EngineTests >/dev/null
.build/release/EngineTests

echo "==> Build ứng dụng"
swift build -c release --product UniKeyMac

echo "==> Đóng gói $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/UniKeyMac "$APP/Contents/MacOS/UniKeyMac"

TMP="$(mktemp -d)"
swift scripts/make_icon.swift "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$TMP"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>UniKeyMac</string>
    <key>CFBundleDisplayName</key><string>UniKeyMac</string>
    <key>CFBundleIdentifier</key><string>local.unikeymac.app</string>
    <key>CFBundleExecutable</key><string>UniKeyMac</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHumanReadableCopyright</key><string>Unofficial macOS port inspired by UniKey</string>
</dict>
</plist>
PLIST

if [[ $RELEASE == 0 ]]; then
    # Bản build từ mã nguồn: ghi lại thư mục mã nguồn để hộp thoại cập nhật đưa đúng lệnh
    plutil -insert UKMSourceDir -string "$ROOT" "$APP/Contents/Info.plist"
fi
if [[ $RELEASE == 1 ]]; then
    # Đánh dấu bản phát hành: chỉ bản này mới tự cập nhật được (cùng chữ ký với bản trên GitHub)
    /usr/libexec/PlistBuddy -c "Add :UKMReleaseBuild bool true" "$APP/Contents/Info.plist"
fi

# Ký bằng chứng chỉ cố định (nếu có) để macOS giữ quyền Trợ năng qua các lần build
if [[ -n "$CERT_HASH" ]]; then
    echo "==> Ký bằng chứng chỉ \"$CERT_NAME\""
    codesign --force --deep --sign "$CERT_HASH" "$APP"
else
    echo "==> Không thấy chứng chỉ \"$CERT_NAME\" – ký ad-hoc (phải cấp lại quyền sau mỗi lần build)"
    codesign --force --deep --sign - "$APP"
fi
codesign --verify --verbose=1 "$APP"
echo "==> Xong: $APP"

if [[ $INSTALL == 1 ]]; then
    echo "==> Cài vào /Applications (chỉ giữ một bản duy nhất)"
    # -a: kể cả khi script được chính UniKeyMac chạy (nút "Cập nhật ngay"); mặc định pkill bỏ qua tiến trình cha
    pkill -a -x UniKeyMac 2>/dev/null || true
    sleep 1
    rm -rf /Applications/UniKeyMac.app
    mv "$APP" /Applications/UniKeyMac.app
    open /Applications/UniKeyMac.app
    if [[ -n "$CERT_HASH" ]]; then
        echo "==> Đã cài. Quyền Trợ năng được giữ nguyên (chỉ cần cấp một lần cho chứng chỉ này)."
    else
        echo "==> Đã cài. Nhớ cấp lại quyền Trợ năng (xoá mục cũ rồi thêm lại)."
    fi
fi
