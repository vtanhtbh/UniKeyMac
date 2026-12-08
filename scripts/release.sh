#!/bin/bash
# Phát hành phiên bản mới: scripts/release.sh 1.1.0
# Build bản phát hành (ký bằng chứng chỉ "UniKeyMac Local Signing"), nén zip, tạo commit + tag,
# đẩy lên GitHub rồi mở trang tạo Release để đính kèm file zip.
set -euo pipefail
cd "$(dirname "$0")/.."
REPO="vtanhtbh/UniKeyMac"

NEW="${1:-}"
if [[ ! "$NEW" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Cách dùng: scripts/release.sh <phiên bản dạng x.y.z>, ví dụ: scripts/release.sh 1.1.0" >&2
    exit 1
fi
CUR="$(tr -d '[:space:]' < VERSION)"
if git rev-parse -q --verify "refs/tags/v$NEW" >/dev/null; then
    echo "Tag v$NEW đã tồn tại." >&2
    exit 1
fi
# Phiên bản mới phải lớn hơn bản hiện tại (được giữ nguyên khi phát hành lần đầu, chưa có tag)
if [[ "$NEW" != "$CUR" && "$(printf '%s\n%s\n' "$CUR" "$NEW" | sort -V | tail -1)" != "$NEW" ]]; then
    echo "Phiên bản mới ($NEW) phải lớn hơn phiên bản hiện tại ($CUR)." >&2
    exit 1
fi
if [[ -n "$(git status --porcelain)" ]]; then
    echo "Còn thay đổi chưa commit. Hãy commit hoặc bỏ chúng trước khi phát hành." >&2
    git status --short >&2
    exit 1
fi

echo "$NEW" > VERSION
./scripts/build_app.sh --release

ZIP="build/UniKeyMac-$NEW.zip"
rm -f "$ZIP"
# Không kèm thuộc tính mở rộng / resource fork của macOS (các file "._*" trong zip)
ditto -c -k --norsrc --noextattr --keepParent build/UniKeyMac.app "$ZIP"
echo "==> Đã tạo $ZIP"

if [[ -n "$(git status --porcelain VERSION)" ]]; then
    git add VERSION
    git commit -q -m "Phiên bản $NEW"
fi
git tag "v$NEW"
git push origin HEAD:main "v$NEW"

URL="https://github.com/$REPO/releases/new?tag=v$NEW&title=UniKeyMac%20$NEW"
open "$URL"
open -R "$ZIP"
cat <<EOF

==> Việc còn lại trên trang GitHub vừa mở:
    1. Viết vài dòng "Có gì mới" vào ô mô tả.
    2. Kéo file $(basename "$ZIP") (đang hiện trong Finder) vào ô đính kèm.
    3. Bấm "Publish release".
    Người dùng bản phát hành sẽ được báo có bản mới trong vòng 24 giờ.
EOF
