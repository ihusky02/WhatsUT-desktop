#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${ROOT_DIR}/build"
PREFIX="${1:-${HOME}/.local}"

echo "==> Building whatsut-daemon (Go + CGO)..."
mkdir -p "${BUILD_DIR}"
(
    cd "${ROOT_DIR}/backend"
    CGO_ENABLED=1 go build -trimpath -ldflags="-s -w" -o "${BUILD_DIR}/whatsut-daemon" .
)

echo "==> Building whatsut UI (Qt5 / QML)..."
cmake -S "${ROOT_DIR}" -B "${BUILD_DIR}" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="${PREFIX}"
cmake --build "${BUILD_DIR}" -j"$(nproc)"

echo "==> Installing to ${PREFIX}..."
cmake --install "${BUILD_DIR}"
install -m 0755 "${BUILD_DIR}/whatsut-daemon" "${PREFIX}/bin/whatsut-daemon"

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "${PREFIX}/share/applications" 2>/dev/null || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -t "${PREFIX}/share/icons/hicolor" 2>/dev/null || true
fi

echo "==> Done! Launch with: ${PREFIX}/bin/whatsut"
