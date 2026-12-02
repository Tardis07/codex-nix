# artifacts/versions.json 的 Nix 视图。
#
# 版本与哈希只维护在 artifacts/versions.json 中（由 scripts/update-version.sh
# 和 .github/workflows/update.yml 自动更新），这里只做读取和归一化。
let
  json = builtins.fromJSON (builtins.readFile ../artifacts/versions.json);

  # 把 {"x86_64-linux": {...}} 变成 {"x86_64-linux": { url, hash, ... }}
  targets = name: json.${name}.targets or {};

  unsupported = name: system:
    throw "${name}: unsupported system ${system} (supported: ${builtins.concatStringsSep ", " (builtins.attrNames (targets name))})";
in
{
  codex-cli = {
    inherit (json.codex-cli) version tag;

    # 每个平台：{ target, url, hash }
    for = system: (targets "codex-cli").${system} or (unsupported "codex-cli" system);

    systems = builtins.attrNames (targets "codex-cli");
  };

  codex-desktop = {
    inherit (json.codex-desktop) version;

    # 每个平台：{ arch, url, hash }
    for = system: (targets "codex-desktop").${system} or (unsupported "codex-desktop" system);

    systems = builtins.attrNames (targets "codex-desktop");
  };
}
