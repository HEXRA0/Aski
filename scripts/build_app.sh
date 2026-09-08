#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${PROJECT_DIR}"

echo "🔨 Building Askı (Release)..."
mkdir -p .build/ModuleCache

swift build -c release --product Aski -Xswiftc -module-cache-path -Xswiftc .build/ModuleCache
BIN_DIR="$(swift build -c release --show-bin-path)"

APP_NAME="Askı"
EXECUTABLE_NAME="Aski"
BUILD_DIR="build"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

echo "📦 Creating macOS App Bundle..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}"
mkdir -p "${RESOURCES_DIR}"

# Copy binary
cp "${BIN_DIR}/${EXECUTABLE_NAME}" "${MACOS_DIR}/${EXECUTABLE_NAME}"
chmod +x "${MACOS_DIR}/${EXECUTABLE_NAME}"

# Copy Info.plist
cp "Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"

# Ad-hoc code signing
echo "🔏 Code signing app bundle..."
codesign --force --deep -s - "${APP_BUNDLE}"

echo "✅ Build complete! App created at: ${APP_BUNDLE}"
echo "👉 To run: open ${APP_BUNDLE}"
