#!/usr/bin/env bash
# 对比 artifacts/versions.json 中固定的版本与上游最新版本。
#
# 退出码：0 = 已是最新；1 = 有更新（或查询失败）
set -euo pipefail

cd "$(dirname "$0")/.."

OUTPUT_JSON="artifacts/versions.json"
CLI_REPO="openai/codex"
APT_BASE="https://persistent.oaistatic.com/codex-app-prod/linux/deb"
APT_DIST="stable"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

curl_std() { curl -fsSL --retry 3 --retry-delay 2 "$@"; }
curl_github() {
  if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    curl_std -H "Authorization: Bearer ${GITHUB_TOKEN}" \
      -H "Accept: application/vnd.github+json" "$@"
  else
    curl_std -H "Accept: application/vnd.github+json" "$@"
  fi
}
apt_field() { awk -v key="$1" '$1 == key":" { print $2; exit }'; }

if [[ ! -f "$OUTPUT_JSON" ]]; then
  printf '%b\n' "${RED}Error: ${OUTPUT_JSON} 不存在，请先运行 scripts/update-version.sh${NC}"
  exit 1
fi

rc=0

echo "codex-cli"
echo "----------"
current_cli=$(jq -r '."codex-cli".version // "unknown"' "$OUTPUT_JSON")
latest_tag=$(curl_github "https://api.github.com/repos/${CLI_REPO}/releases/latest" | jq -r '.tag_name // empty')
latest_cli="${latest_tag#rust-v}"
echo "  current: ${current_cli}"
echo "  latest:  ${latest_cli:-<unknown>}"
if [[ "$current_cli" == "$latest_cli" ]]; then
  printf '%b\n' "  ${GREEN}✓ 已是最新${NC}"
else
  printf '%b\n' "  ${YELLOW}⚠ 有更新${NC}"
  rc=1
fi
echo ""

echo "codex-desktop"
echo "--------------"
current_desktop=$(jq -r '."codex-desktop".version // "unknown"' "$OUTPUT_JSON")
packages=$(curl_std "${APT_BASE}/dists/${APT_DIST}/main/binary-amd64/Packages")
latest_desktop=$(apt_field Version <<<"$packages")
echo "  current: ${current_desktop}"
echo "  latest:  ${latest_desktop:-<unknown>}"
if [[ "$current_desktop" == "$latest_desktop" ]]; then
  printf '%b\n' "  ${GREEN}✓ 已是最新${NC}"
else
  printf '%b\n' "  ${YELLOW}⚠ 有更新${NC}"
  rc=1
fi
echo ""

exit "$rc"
