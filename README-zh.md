# codex-nix

面向 **OpenAI Codex** 的自动更新 Nix Flake —— CLI 与桌面端，开箱即用，版本可固定。

[English](README.md) | 简体中文

[![Update Codex](https://github.com/Tardis07/codex-nix/actions/workflows/update.yml/badge.svg)](https://github.com/Tardis07/codex-nix/actions/workflows/update.yml)
[![CI](https://github.com/Tardis07/codex-nix/actions/workflows/ci.yml/badge.svg)](https://github.com/Tardis07/codex-nix/actions/workflows/ci.yml)
[![Flake Check](https://img.shields.io/badge/flake-check%20passing-success)](https://github.com/Tardis07/codex-nix)
[![NixOS](https://img.shields.io/badge/NixOS-ready-blue?logo=nixos)](https://nixos.org)

## 提供内容

- **两个组件**：
  - `codex-cli` —— Codex CLI（`codex`），官方完整包
    （`codex-package-<target>.tar.gz`：静态二进制 + `codex-package.json` + 内置 `rg`/`bwrap`）。
  - `codex-desktop` —— Codex 桌面端（OpenAI 官方 Linux 版 ChatGPT 桌面应用），取自官方 `.deb`。
- **原生运行，无 FHS 沙箱**：桌面端用 `autoPatchelfHook` 修补 ELF 解释器与 RPATH，
  与 nixpkgs 中 VS Code 的做法一致；不依赖 `nix-ld`，也不需要 `buildFHSEnv`。
- **自动更新**：GitHub Actions 每天 07:00 UTC 检查上游版本，自动更新哈希、构建验证、
  开 PR、跑 CI、合并并打 tag 发布。
- **多架构**：`x86_64-linux` 与 `aarch64-linux` 都有哈希；CI 在 x86_64 上构建验证，
  aarch64 做求值校验。
- **版本固定**：每次上游更新都会打 tag，可随时钉住某个可复现的版本。

## 快速开始

默认（= codex-desktop）

```bash
nix run github:Tardis07/codex-nix
```

Codex CLI

```bash
nix run github:Tardis07/codex-nix#codex-cli
```

Codex 桌面端

```bash
nix run github:Tardis07/codex-nix#codex-desktop
```

## 安装

### NixOS

`flake.nix`：

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    codex-nix = {
      url = "github:Tardis07/codex-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, codex-nix, ... }: {
    nixosConfigurations.your-hostname = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        {
          environment.systemPackages = [
            codex-nix.packages.x86_64-linux.codex-cli
            codex-nix.packages.x86_64-linux.codex-desktop
          ];
        }
      ];
    };
  };
}
```

### Home Manager

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager.url = "github:nix-community/home-manager";
    codex-nix = {
      url = "github:Tardis07/codex-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, home-manager, codex-nix, ... }: {
    homeConfigurations.your-user = home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        {
          home.packages = [
            codex-nix.packages.x86_64-linux.codex-cli
            codex-nix.packages.x86_64-linux.codex-desktop
          ];
        }
      ];
    };
  };
}
```

### Overlay

```nix
{
  nixpkgs.overlays = [ inputs.codex-nix.overlays.default ];

  environment.systemPackages = with pkgs; [
    codex-cli
    codex-desktop
  ];
}
```

## 使用

```bash
codex                      # 启动 Codex CLI（TUI）
codex exec "..."           # 非交互模式
codex --help

codex-desktop              # 启动桌面端（首次需登录）
```

桌面端安装后会出现在应用菜单中（名称 **Codex Desktop**，图标与命令名均为 `codex-desktop`）。

### Wayland

设置 `NIXOS_OZONE_WL=1` 后，启动器会自动追加
`--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations`：

```nix
environment.sessionVariables.NIXOS_OZONE_WL = "1";
```

X11 下无需任何配置。

## 包详情

### `codex-cli`

| 项目 | 说明 |
| --- | --- |
| 上游 | `https://github.com/openai/codex/releases`，tag 形如 `rust-v0.172.0` |
| 产物 | `codex-package-<target>.tar.gz` —— **完整包**，不是裸的 `codex-<target>.tar.gz` |
| 布局 | 原样安装到 store 根目录：`bin/codex`、`codex-package.json`、`codex-path/rg`、`codex-resources/{bwrap,voice}` |
| 打包 | 不需要 wrapper，也不需要 patchelf；包内全是 musl 静态二进制 |
| 运行时 | CLI 会自己把 `codex-path`（内置 `rg`）和 `codex-resources`（内置 `bwrap`）加入 `PATH` |
| 补全 | bash / zsh / fish |

### `codex-desktop`

| 项目 | 说明 |
| --- | --- |
| 上游 | `https://persistent.oaistatic.com/codex-app-prod/linux/deb/`（官方 stable APT 仓库） |
| 产物 | `chatgpt_<版本>_<amd64|arm64>.deb` |
| 打包 | `dpkg-deb -x` 解包 → `$out/lib/codex-desktop` → `autoPatchelfHook` 修补所有 ELF |
| 启动器 | `makeWrapper` 生成 `$out/bin/codex-desktop` |
| 运行时依赖 | Chromium/Electron 全套库、`LD_LIBRARY_PATH`（`libglvnd` + `mesa`，ANGLE 需要）、GSettings schema、CA 证书、`bash`/`coreutils`/`ripgrep`/`bubblewrap`/`nodejs`/`xdg-utils` |
| 桌面集成 | `share/applications/codex-desktop.desktop` + hicolor 图标 |
| Qt shim | `libqt5_shim.so` / `libqt6_shim.so` 仅在系统存在 Qt 时按需 dlopen，因此不引入 Qt；缺失不影响启动 |

桌面端内置了上游打包的 `codex`、`rg`、`code-mode-host` 等二进制（位于
`$out/lib/codex-desktop/resources/`），它们由官方签名包直接复用，不做修改。

## 自动更新与 CI

仓库里有 4 个 GitHub Actions 工作流，全部依赖 `artifacts/versions.json` 作为唯一版本来源。

```
.github/workflows/
├── update.yml            # 每天 07:00 UTC 检查上游 → 更新哈希 → 开 PR → 跑 CI → 合并
├── ci.yml                # PR / push 时 flake check + 构建 + 冒烟测试
├── release.yml           # 更新合并后自动打 tag 并创建 GitHub Release
└── cleanup-branches.yml  # 清理已合并的 auto-update/* 分支
scripts/
├── update-version.sh     # 查询上游最新版本、预取哈希、写 artifacts/versions.json
├── check-version.sh      # 只对比本地与上游版本（不写文件）
└── test.sh               # 构建 + 冒烟测试（CI 与本地共用）
artifacts/
└── versions.json         # 版本 + 各架构 URL + SRI 哈希
```

### 更新流程

1. `update.yml` 每天 07:00 UTC 运行（也可在 Actions 页面手动 `workflow_dispatch`）。
2. `scripts/update-version.sh`：
   - `codex-cli`：调用 GitHub API 取 `releases/latest`，对两个 musl target 的**完整包**执行
     `nix store prefetch-file --hash-type sha256` 预取哈希。
   - `codex-desktop`：读取官方 APT 仓库的 `dists/stable/main/binary-<arch>/Packages`，
     直接使用元数据里的 `SHA256` 转成 SRI，**无需下载 500MB 的 deb**。
   - 版本没变化时不改写文件，因此不会产生空 PR。
3. 有变化时，工作流先 `nix flake check` + 构建两个包（验证哈希与打包），再创建
   `auto-update/codex-<版本>` 分支的 PR。
4. 机器人创建的 PR 不会自动触发 `pull_request` 工作流，所以工作流会手动
   `gh workflow run ci.yml`，等待 `Linux (x86_64)` 任务成功后再 squash 合并。
5. 合并后 `release.yml` 打 tag `v<cli 版本>` 并创建 Release；如果该 tag 已存在
   （只有桌面端更新），则使用 `v<cli 版本>-desktop.<桌面端版本>`。

### 本地运行

```bash
# 只检查是否有新版本（不写文件），退出码 0=最新 / 1=有更新
./scripts/check-version.sh

# 更新 artifacts/versions.json
GITHUB_TOKEN=$(gh auth token) ./scripts/update-version.sh

# 构建 + 冒烟测试（等价于 CI 的集成测试）
./scripts/test.sh
```

依赖：`bash`、`curl`、`jq`、`awk`、`nix`（`nix store prefetch-file` / `nix hash convert`）。

### 手动升级

1. 运行 `./scripts/update-version.sh`。
2. `git diff artifacts/versions.json` 检查版本与哈希。
3. `./scripts/test.sh` 确认可构建。
4. 提交 PR / 直接 push；push 到 `main`/`master` 后 `release.yml` 会自动发版。

## 版本固定

```nix
# 跟随最新（推荐）
inputs.codex-nix.url = "github:Tardis07/codex-nix";

# 钉住某个发布
inputs.codex-nix.url = "github:Tardis07/codex-nix/v0.172.0";
```

更新到最新：

```bash
nix flake update codex-nix
```

所有发布：`https://github.com/Tardis07/codex-nix/releases`

## 故障排查

### `fetchurl` 失败或哈希不匹配

上游 CDN 不可达、区域限制、上游重新打包导致哈希漂移时，可以把文件下载到本地并覆盖 `src`：

```nix
# codex-cli
codex-nix.packages.${system}.codex-cli.override {
  srcOverride = /absolute/path/to/codex-x86_64-unknown-linux-musl.tar.gz;
}

# codex-desktop
codex-nix.packages.${system}.codex-desktop.override {
  srcOverride = /absolute/path/to/chatgpt_26.1120.50957_amd64.deb;
}
```

`srcOverride` 只替换源码，打包逻辑（patcher、wrapper、桌面项）保持不变，不需要 `--impure`。

### `codex` 报 `this CLI has no complete local package`

该错误表示用的是裸的 `codex-<target>.tar.gz` 产物，里面没有 `codex-package.json`，
CLI 因此无法准备后台 app-server daemon。本 flake 打包的是完整的
`codex-package-<target>.tar.gz`，`$out/codex-package.json`、`$out/codex-path/rg`、
`$out/codex-resources/bwrap` 始终存在。如果仍然遇到，说明 pin 的是旧版本，
执行 `nix flake update codex-nix` 即可。

临时绕过办法：给命令加 `--no-daemon`。

### 桌面端启动报 `libGL.so.1` / ANGLE 错误

启动器已经通过 `LD_LIBRARY_PATH` 提供 `libglvnd` + `mesa`。如果仍然失败，检查是否被
自定义 wrapper 覆盖了 `LD_LIBRARY_PATH`，或用 `LIBGL_ALWAYS_SOFTWARE=1 codex-desktop` 验证。

### 桌面端卡在登录页 / 网络请求失败

`codex-desktop` 需要访问 OpenAI 服务；如果 `--version` 正常但界面空白，通常是网络或
代理问题。可设置 `HTTPS_PROXY` 后启动：

```bash
HTTPS_PROXY=http://127.0.0.1:7890 codex-desktop
```

### 沙箱 / `bubblewrap` 报错

Codex CLI 在 Linux 上使用 `bubblewrap` 实现沙箱，本包已将其加入启动器的 `PATH`。
若 Codex 提示找不到辅助程序或 user namespace 报错，请确认正在使用本包的 CLI，
并检查宿主系统是否允许其 Bubblewrap 辅助程序正常运行。有关不同发行版的配置
（包括 AppArmor 限制），请参阅 [Codex Linux 沙箱指南](https://learn.chatgpt.com/docs/sandboxing)。

请保持 CLI 沙箱启用。若宿主系统或容器安全策略阻止 Bubblewrap 运行，请先收集
完整启动报错与宿主系统发行版、版本信息，再判断是否需要调整安全策略。

### Electron 沙箱崩溃（`SUID sandbox helper`）

桌面端的 Electron/Chromium 沙箱与 Codex CLI 沙箱相互独立。部分内核或容器环境
可能因 user namespace 限制而导致 Electron 无法启动。NixOS 的
`security.unprivilegedUsernsClone` 选项已在
[本 flake 锁定的 Nixpkgs 版本中移除](https://github.com/NixOS/nixpkgs/blob/e713fda5ec9fad59317d86214b1ee646a11896ea/nixos/modules/security/misc.nix#L7-L20)，
请勿在使用该版本的配置中添加此选项。

正常使用时请保持 Electron 沙箱启用。排查时请记录完整的 Electron 启动报错以及
宿主系统的 NixOS 版本或 Linux 发行版信息。背景资料见
[Electron 沙箱文档](https://www.electronjs.org/docs/latest/tutorial/sandbox)。

### 内置自动更新

桌面端上游带有自更新逻辑，但 Nix store 是只读的，更新会被跳过；升级请通过
`nix flake update codex-nix` 完成。

### macOS

本 flake 只打包 Linux（`x86_64-linux`、`aarch64-linux`）。macOS 用户请使用官方
`.dmg`，或改用其他社区打包。

## 环境要求

- 启用 flakes 的 Nix
- `allowUnfree = true`（桌面端为 OpenAI 专有软件；flake 内部已为自身 pkgs 设置，
  但在系统层面引用时仍需你的 nixpkgs 允许 unfree）

## 贡献

1. Fork 本仓库
2. 创建分支
3. `./scripts/test.sh` 确认通过
4. 提交 PR

CI 会执行 `nix flake check`、aarch64 求值校验以及完整的构建 + 冒烟测试。

## 许可

打包脚本以 MIT 许可发布，见 [LICENSE](LICENSE)。

Codex CLI 为 Apache-2.0；Codex 桌面端（ChatGPT 桌面应用）为 OpenAI 的专有软件。
本仓库是非官方打包，与 OpenAI 无隶属关系。
