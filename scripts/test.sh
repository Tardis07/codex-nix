#!/usr/bin/env bash
# 构建并冒烟测试当前系统的所有包。
#
#   ./scripts/test.sh            # flake check + 构建 + 冒烟测试
#   ./scripts/test.sh --no-check # 跳过 nix flake check
set -euo pipefail

cd "$(dirname "$0")/.."

run_check=1
for arg in "$@"; do
  case "$arg" in
    --no-check) run_check=0 ;;
    -h | --help)
      sed -n '2,6p' "$0"
      exit 0
      ;;
    *)
      echo "unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

system=$(nix eval --impure --raw --expr 'builtins.currentSystem')
echo "==> system: ${system}"

if [[ "$run_check" == "1" ]]; then
  echo "==> nix flake check"
  nix flake check --print-build-logs
fi

echo "==> build codex-cli"
cli=$(nix build ".#packages.${system}.codex-cli" --no-link --print-out-paths --print-build-logs)

echo "==> build codex-desktop"
desktop=$(nix build ".#packages.${system}.codex-desktop" --no-link --print-out-paths --print-build-logs)

echo "==> smoke test: codex-cli"
version=$("$cli/bin/codex" --version)
echo "    ${version}"
[[ "$version" == codex-cli* ]] || {
  echo "error: unexpected codex-cli version output: $version" >&2
  exit 1
}
test -x "$cli/bin/codex"
# 完整包必须带上清单与内置资源，否则 app-server daemon 无法启动
test -f "$cli/codex-package.json"
test -x "$cli/codex-path/rg"
test -x "$cli/codex-resources/bwrap"
# shellcheck disable=SC2012
test -n "$(ls -A "$cli/share/bash-completion/completions" 2>/dev/null || true)"

# 回归测试：daemon 需要 codex-package.json，缺了会报
# "this CLI has no complete local package"
echo "==> smoke test: codex-cli app-server daemon"
daemon_home=$(mktemp -d)
CODEX_HOME="$daemon_home" "$cli/bin/codex" app-server daemon start >/dev/null 2>&1 || {
  echo "error: app-server daemon failed to start (missing codex-package.json?)" >&2
  CODEX_HOME="$daemon_home" "$cli/bin/codex" app-server daemon start >&2 || true
  exit 1
}
CODEX_HOME="$daemon_home" "$cli/bin/codex" app-server daemon stop >/dev/null 2>&1 || true
rm -rf "$daemon_home"
echo "    daemon start/stop ok"

echo "==> smoke test: codex-desktop"
# Electron 的 --version 不需要显示服务器
dversion=$("$desktop/bin/codex-desktop" --version)
echo "    ${dversion}"
[[ "$dversion" == "$(jq -r '."codex-desktop".version' artifacts/versions.json)" ]] || {
  echo "error: desktop version mismatch: $dversion" >&2
  exit 1
}

# 关键文件必须存在
for f in \
  "$desktop/lib/codex-desktop/ChatGPT" \
  "$desktop/lib/codex-desktop/resources/app.asar" \
  "$desktop/lib/codex-desktop/resources/codex" \
  "$desktop/share/applications/codex-desktop.desktop" \
  "$desktop/share/icons/hicolor/512x512/apps/codex-desktop.png"; do
  test -e "$f" || {
    echo "error: missing $f" >&2
    exit 1
  }
done

# 内置的静态 codex 二进制应可直接运行
bundled=$("$desktop/lib/codex-desktop/resources/codex" --version)
echo "    bundled codex: ${bundled}"

echo "==> all checks passed"
