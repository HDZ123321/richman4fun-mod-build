#!/usr/bin/env bash
set -euo pipefail

# Standalone macOS + Xcode iOS SDK builder (no Theos / no CydiaSubstrate required).
# Outputs:
#   build/RichManCurrencyMod_arm64.dylib   (arm64 thin, recommended for IPA injection / TrollStore)
#   build/RichManCurrencyMod.dylib         (universal arm64 + arm64e, for jailbreak & universal use)

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="${SCRIPT_DIR}/build"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
MIN_IOS="15.0"

mkdir -p "${OUT_DIR}"

SRCS=(
  "${SCRIPT_DIR}/src/RichManCurrencyMod.m"
)

COMMON_FLAGS=(
  -isysroot "${SDK}"
  -miphoneos-version-min="${MIN_IOS}"
  -fobjc-arc
  -O2
  -Wall
  -Wextra
  -Wno-unused-parameter
  -fvisibility=hidden
  -dynamiclib
  -framework Foundation
  -framework UIKit
  -framework CoreGraphics
  -framework QuartzCore
)

echo "[*] Building arm64 slice..."
xcrun -sdk iphoneos clang -arch arm64 "${COMMON_FLAGS[@]}" \
  -install_name "@executable_path/Frameworks/RichManCurrencyMod.dylib" \
  "${SRCS[@]}" \
  -o "${OUT_DIR}/RichManCurrencyMod_arm64.dylib"

echo "[*] Building arm64e slice..."
xcrun -sdk iphoneos clang -arch arm64e "${COMMON_FLAGS[@]}" \
  -install_name "@executable_path/Frameworks/RichManCurrencyMod.dylib" \
  "${SRCS[@]}" \
  -o "${OUT_DIR}/RichManCurrencyMod_arm64e.dylib"

echo "[*] Creating universal RichManCurrencyMod.dylib..."
lipo -create \
  "${OUT_DIR}/RichManCurrencyMod_arm64.dylib" \
  "${OUT_DIR}/RichManCurrencyMod_arm64e.dylib" \
  -output "${OUT_DIR}/RichManCurrencyMod.dylib"

if command -v ldid >/dev/null 2>&1; then
  ldid -S "${OUT_DIR}/RichManCurrencyMod_arm64.dylib"
  ldid -S "${OUT_DIR}/RichManCurrencyMod.dylib"
elif command -v codesign >/dev/null 2>&1; then
  codesign -f -s - "${OUT_DIR}/RichManCurrencyMod_arm64.dylib"
  codesign -f -s - "${OUT_DIR}/RichManCurrencyMod.dylib"
fi

echo "[+] Built successfully:"
ls -lh "${OUT_DIR}/RichManCurrencyMod_arm64.dylib" "${OUT_DIR}/RichManCurrencyMod.dylib"
otool -L "${OUT_DIR}/RichManCurrencyMod_arm64.dylib"
