#!/usr/bin/env bash
set -euo pipefail

# 在 macOS 上免付費開發者帳號編譯未簽名 IPA，供 SideStore / LiveContainer / AltStore 側載

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "未找到 xcodegen，正在提示安裝方式..."
  echo "請先執行：brew install xcodegen"
  exit 1
fi

echo "==> 1. 產生 LiDARRoomScanner.xcodeproj"
xcodegen generate

echo "==> 2. 編譯未簽名 Release Archive (iphoneos)"
rm -rf build
xcodebuild archive \
  -project LiDARRoomScanner.xcodeproj \
  -scheme LiDARRoomScanner \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -archivePath build/LiDARRoomScanner.xcarchive \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  AD_HOC_CODE_SIGNING_ALLOWED=NO

echo "==> 3. 打包成 build/LiDARRoomScanner-unsigned.ipa"
mkdir -p build/Payload
cp -R "build/LiDARRoomScanner.xcarchive/Products/Applications/LiDARRoomScanner.app" build/Payload/
rm -rf "build/Payload/LiDARRoomScanner.app/_CodeSignature"
(cd build && zip -r -y LiDARRoomScanner-unsigned.ipa Payload)

echo "完成！未簽名 IPA 位置：$(pwd)/build/LiDARRoomScanner-unsigned.ipa"
