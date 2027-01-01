#!/usr/bin/env bash
# 在主机（macOS/Linux/WSL）编译并运行纯 C 匹配器单测。
# 用法：bash tests/run_host_tests.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

CC_BIN="${CC:-cc}"
mkdir -p build-host

echo "[host-test] using $($CC_BIN --version | head -1)"
$CC_BIN -std=c11 -O2 -Wall -Wextra -Isrc/Match \
    tests/test_matcher.c src/Match/LC2MatchC.c \
    -lm -o build-host/test_matcher

./build-host/test_matcher
