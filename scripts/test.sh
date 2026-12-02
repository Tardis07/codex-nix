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
# shellcheck disable=SC2012
test -n "$(ls -A "$cli/share/bash-completion/completions" 2>/dev/null || true)"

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
