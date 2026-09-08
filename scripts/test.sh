#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${PROJECT_DIR}"

DEVELOPER_DIR="$(xcode-select -p)"

if [[ "${DEVELOPER_DIR}" == */CommandLineTools ]]; then
    FRAMEWORK_DIR="${DEVELOPER_DIR}/Library/Developer/Frameworks"
    INTEROP_LIBRARY="${DEVELOPER_DIR}/Library/Developer/usr/lib/lib_TestingInterop.dylib"
    BUILD_DIR="$(swift build --show-bin-path)"

    mkdir -p "${BUILD_DIR}"
    cp -R "${FRAMEWORK_DIR}/Testing.framework" "${BUILD_DIR}/Testing.framework"
    cp "${INTEROP_LIBRARY}" "${BUILD_DIR}/lib_TestingInterop.dylib"

    swift test \
        -Xswiftc -F -Xswiftc "${FRAMEWORK_DIR}" \
        -Xlinker -F -Xlinker "${FRAMEWORK_DIR}"
else
    swift test
fi
