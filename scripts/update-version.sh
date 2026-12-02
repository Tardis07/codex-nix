#!/usr/bin/env bash
# 检查上游最新版本，更新 artifacts/versions.json（版本 + SRI 哈希）。
#
# 数据来源：
#   codex-cli     -> GitHub Releases (openai/codex, tag 形如 rust-v0.172.0)
#                    使用 codex-package-<target>.tar.gz（完整包，含 codex-package.json）
#   codex-desktop -> OpenAI 官方 Linux APT 仓库 (stable/main/binary-<arch>/Packages)
#
# 依赖：bash, curl, jq, awk, nix (nix store prefetch-file / nix hash convert)
set -euo pipefail

cd "$(dirname "$0")/.."

OUTPUT_JSON="artifacts/versions.json"

CLI_REPO="openai/codex"
CLI_TARGETS=(
  "x86_64-linux:x86_64-unknown-linux-musl"
  "aarch64-linux:aarch64-unknown-linux-musl"
)

APT_BASE="https://persistent.oaistatic.com/codex-app-prod/linux/deb"
APT_DIST="stable"
APT_PACKAGE="chatgpt"
APT_TARGETS=(
  "x86_64-linux:amd64"
  "aarch64-linux:arm64"
)

log_info() { printf '\033[0;32m[INFO]\033[0m %s\n' "$*" >&2; }
log_warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2; }
log_error() { printf '\033[0;31m[ERROR]\033[0m %s\n' "$*" >&2; }

curl_std() { curl -fsSL --retry 3 --retry-delay 2 "$@"; }

curl_github() {
  if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    curl_std -H "Authorization: Bearer ${GITHUB_TOKEN}" \
      -H "Accept: application/vnd.github+json" "$@"
  else
    curl_std -H "Accept: application/vnd.github+json" "$@"
  fi
}

mkdir -p artifacts
if [[ ! -f "$OUTPUT_JSON" ]]; then
  echo '{}' >"$OUTPUT_JSON"
fi

current=$(cat "$OUTPUT_JSON")
result="$current"

# ---------------------------------------------------------------------------
# codex-cli
# ---------------------------------------------------------------------------
log_info "检查 codex-cli 最新版本 ..."
release_json=$(curl_github "https://api.github.com/repos/${CLI_REPO}/releases/latest")
cli_tag=$(jq -r '.tag_name // empty' <<<"$release_json")
if [[ -z "$cli_tag" ]]; then
  log_error "无法从 GitHub API 获取 codex-cli 最新 release"
  exit 1
fi
cli_version="${cli_tag#rust-v}"

cli_current_tag=$(jq -r '."codex-cli".tag // empty' <<<"$current")
cli_current_count=$(jq -r '."codex-cli".targets // {} | length' <<<"$current")

if [[ "$cli_tag" == "$cli_current_tag" && "$cli_current_count" != "0" ]]; then
  log_info "codex-cli 已是最新版本 (${cli_version})，跳过下载"
else
  log_info "codex-cli: ${cli_current_tag:-<none>} -> ${cli_tag}"
  cli_targets='{}'
  for entry in "${CLI_TARGETS[@]}"; do
    IFS=':' read -r system target <<<"$entry"
    url="https://github.com/${CLI_REPO}/releases/download/${cli_tag}/codex-package-${target}.tar.gz"
    log_info "  预取哈希 ${system} <- ${url}"
    hash=$(nix store prefetch-file --json --hash-type sha256 "$url" | jq -r '.hash')
    if [[ -z "$hash" || "$hash" == "null" ]]; then
      log_error "无法获取哈希: ${url}"
      exit 1
    fi
    cli_targets=$(jq -c \
      --arg system "$system" --arg target "$target" --arg url "$url" --arg hash "$hash" \
      '. + {($system): {target: $target, url: $url, hash: $hash}}' <<<"$cli_targets")
  done
  result=$(jq \
    --arg version "$cli_version" --arg tag "$cli_tag" --argjson targets "$cli_targets" \
    '."codex-cli" = {version: $version, tag: $tag, targets: $targets}' <<<"$result")
fi

# ---------------------------------------------------------------------------
# codex-desktop
# ---------------------------------------------------------------------------
apt_field() { # apt_field <字段名> <<< "Packages 内容"
  awk -v key="$1" '$1 == key":" { print $2; exit }'
}

log_info "检查 codex-desktop 最新版本 ..."
desktop_targets='{}'
desktop_version=""
for entry in "${APT_TARGETS[@]}"; do
  IFS=':' read -r system arch <<<"$entry"
  packages=$(curl_std "${APT_BASE}/dists/${APT_DIST}/main/binary-${arch}/Packages")
  version=$(apt_field Version <<<"$packages")
  filename=$(apt_field Filename <<<"$packages")
  sha256=$(apt_field SHA256 <<<"$packages")
  if [[ -z "$version" || -z "$filename" || -z "$sha256" ]]; then
    log_error "无法解析 APT 元数据 (${arch})"
    exit 1
  fi
  if [[ -z "$desktop_version" ]]; then
    desktop_version="$version"
  elif [[ "$desktop_version" != "$version" ]]; then
    log_warn "各架构版本不一致：${desktop_version} vs ${version}（以 ${desktop_version} 记录）"
  fi
  url="${APT_BASE}/${filename}"
  # APT 元数据已给出 deb 的 SHA256，直接转 SRI，无需下载 500MB 的包
  hash=$(nix hash convert --to sri --hash-algo sha256 "$sha256")
  desktop_targets=$(jq -c \
    --arg system "$system" --arg arch "$arch" --arg url "$url" --arg hash "$hash" \
    '. + {($system): {arch: $arch, url: $url, hash: $hash}}' <<<"$desktop_targets")
done

desktop_current_version=$(jq -r '."codex-desktop".version // empty' <<<"$current")
if [[ "$desktop_version" == "$desktop_current_version" ]]; then
  log_info "codex-desktop 已是最新版本 (${desktop_version})"
else
  log_info "codex-desktop: ${desktop_current_version:-<none>} -> ${desktop_version}"
fi
# 始终用最新的 APT 元数据刷新，保证哈希与上游一致
result=$(jq \
  --arg version "$desktop_version" --argjson targets "$desktop_targets" \
  '."codex-desktop" = {version: $version, targets: $targets}' <<<"$result")

# ---------------------------------------------------------------------------
# 写回
# ---------------------------------------------------------------------------
pretty=$(jq -S '.' <<<"$result")

if [[ "$pretty" == "$(jq -S '.' <<<"$current")" ]]; then
  log_info "artifacts/versions.json 无变化"
else
  tmp=$(mktemp)
  printf '%s\n' "$pretty" >"$tmp"
  mv "$tmp" "$OUTPUT_JSON"
  log_info "已更新 ${OUTPUT_JSON}"
fi

echo ""
log_info "当前版本："
jq -r 'to_entries[] | "  \(.key): \(.value.version)"' "$OUTPUT_JSON"
