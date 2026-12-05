#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "این فرمان فقط روی macOS اجرا می‌شود؛ ویندوز برای ساخت برنامه آیفون کافی نیست." >&2
  exit 2
fi
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "Xcode نصب نیست. ابتدا Xcode را از فروشگاه رسمی اپل نصب کنید." >&2
  exit 2
fi
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "ابزار XcodeGen نصب نیست. راهنمای BUILD_MACOS_FA.md را ببینید." >&2
  exit 2
fi

xcodegen generate --spec project.yml
xcodebuild \
  -project TakhfifKhanvar.xcodeproj \
  -scheme TakhfifKhanvar \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  build

echo "ساخت نسخه شبیه‌ساز پایان یافت. برای نصب روی آیفون واقعی باید در Xcode حساب اپل و امضای برنامه تنظیم شود."
