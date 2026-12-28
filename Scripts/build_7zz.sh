#!/bin/bash
# 从 7zip 子仓库源码编译 macOS 版 7zz（全格式命令行内核）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/7zip/CPP/7zip/Bundles/Alone2"

if [ ! -d "$SRC" ]; then
  echo "缺少 7zip 子仓库，请先执行：git submodule update --init --recursive" >&2
  exit 1
fi

ARCH="$(uname -m)"
case "$ARCH" in
  arm64)
    MAKEFILE="cmpl_mac_arm64.mak"
    OUT="$SRC/b/m_arm64/7zz"
    ;;
  x86_64)
    MAKEFILE="cmpl_mac_x64.mak"
    OUT="$SRC/b/m_x64/7zz"
    ;;
  *)
    echo "不支持的架构：$ARCH" >&2
    exit 1
    ;;
esac

JOBS="$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"
make -C "$SRC" -f "../../$MAKEFILE" -j"$JOBS"

echo "已生成：$OUT"
"$OUT" | head -1