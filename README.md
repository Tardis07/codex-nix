# codex-nix

Auto-updating Nix Flake for **OpenAI Codex** — CLI and desktop app, zero configuration, version-pinned.

English | [简体中文](README-zh.md)

[![Update Codex](https://github.com/Tardis07/codex-nix/actions/workflows/update.yml/badge.svg)](https://github.com/Tardis07/codex-nix/actions/workflows/update.yml)
[![CI](https://github.com/Tardis07/codex-nix/actions/workflows/ci.yml/badge.svg)](https://github.com/Tardis07/codex-nix/actions/workflows/ci.yml)
[![Flake Check](https://img.shields.io/badge/flake-check%20passing-success)](https://github.com/Tardis07/codex-nix)
[![NixOS](https://img.shields.io/badge/NixOS-ready-blue?logo=nixos)](https://nixos.org)

## What This Provides

- **Two components**:
  - `codex-cli` — the Codex CLI (`codex`), the official complete Linux package
    (`codex-package-<target>.tar.gz`: static binary + `codex-package.json` + bundled `rg`/`bwrap`).
  - `codex-desktop` — the Codex desktop app (OpenAI's official Linux ChatGPT desktop app), taken from the official `.deb`.
- **Native execution, no FHS sandbox**: the desktop app is patched with `autoPatchelfHook`
  (ELF interpreter + RPATH), the same approach nixpkgs uses for VS Code. No `nix-ld`
  and no `buildFHSEnv` required.
- **Automated updates**: GitHub Actions checks upstream daily at 07:00 UTC, updates the
  hashes, verifies the build, opens a PR, runs CI, merges it and publishes a tagged release.
- **Multi-architecture**: hashes for both `x86_64-linux` and `aarch64-linux`; CI builds and
  verifies on x86_64 and evaluates the aarch64 derivations.
- **Version pinning**: every upstream update is tagged, so you can pin a reproducible version at any time.

## Quick Start

Default (= codex-desktop)

```bash
nix run github:Tardis07/codex-nix
```

Codex CLI

```bash
nix run github:Tardis07/codex-nix#codex-cli
```

Codex desktop app

```bash
nix run github:Tardis07/codex-nix#codex-desktop
```

## Installation

### NixOS

`flake.nix`:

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

## Usage

```bash
codex                      # start the Codex CLI (TUI)
codex exec "..."           # non-interactive mode
codex --help

codex-desktop              # start the desktop app (sign-in required on first run)
```

After installation the desktop app appears in your application menu as **Codex Desktop**
(the command and icon name are both `codex-desktop`).

### Wayland

With `NIXOS_OZONE_WL=1` set, the launcher automatically appends
`--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations`:

```nix
environment.sessionVariables.NIXOS_OZONE_WL = "1";
```

No configuration is needed on X11.

## Package Details

### `codex-cli`

| Item | Description |
| --- | --- |
| Upstream | `https://github.com/openai/codex/releases`, tags look like `rust-v0.172.0` |
| Artifact | `codex-package-<target>.tar.gz` — the **complete** package, not the bare `codex-<target>.tar.gz` |
| Layout | Installed verbatim at the store root: `bin/codex`, `codex-package.json`, `codex-path/rg`, `codex-resources/{bwrap,voice}` |
| Packaging | No wrapper and no patchelf needed; everything inside is a musl static binary |
| Runtime | The CLI prepends its own `codex-path` (bundled `rg`) and `codex-resources` (bundled `bwrap`) to `PATH` |
| Completions | bash / zsh / fish |

### `codex-desktop`

| Item | Description |
| --- | --- |
| Upstream | `https://persistent.oaistatic.com/codex-app-prod/linux/deb/` (official stable APT repository) |
| Artifact | `chatgpt_<version>_<amd64|arm64>.deb` |
| Packaging | `dpkg-deb -x` into `$out/lib/codex-desktop`, then `autoPatchelfHook` patches every ELF |
| Launcher | `makeWrapper` generates `$out/bin/codex-desktop` |
| Runtime deps | Full Chromium/Electron library set, `LD_LIBRARY_PATH` (`libglvnd` + `mesa`, required by ANGLE), GSettings schemas, CA certificates, `bash`/`coreutils`/`ripgrep`/`bubblewrap`/`nodejs`/`xdg-utils` |
| Desktop integration | `share/applications/codex-desktop.desktop` + hicolor icon |
| Qt shims | `libqt5_shim.so` / `libqt6_shim.so` are only `dlopen`ed when Qt is present on the system, so Qt is not pulled in; their absence does not affect startup |

The desktop package reuses the `codex`, `rg`, `code-mode-host` and other binaries bundled by
upstream (under `$out/lib/codex-desktop/resources/`) byte-for-byte from the signed official package.

## Auto-update & CI

The repository ships four GitHub Actions workflows, all driven by `artifacts/versions.json`
as the single source of truth for versions.

```
.github/workflows/
├── update.yml            # daily 07:00 UTC: check upstream → update hashes → PR → CI → merge
├── ci.yml                # on PR / push: flake check + build + smoke test
├── release.yml           # after an update merges: tag + GitHub Release
└── cleanup-branches.yml  # clean up merged auto-update/* branches
scripts/
├── update-version.sh     # query upstream, prefetch hashes, write artifacts/versions.json
├── check-version.sh      # compare local vs upstream only (writes nothing)
└── test.sh               # build + smoke test (shared by CI and local use)
artifacts/
└── versions.json         # version + per-architecture URL + SRI hash
```

### Update flow

1. `update.yml` runs daily at 07:00 UTC (or manually via `workflow_dispatch` in the Actions tab).
2. `scripts/update-version.sh`:
   - `codex-cli`: queries the GitHub API for `releases/latest` and prefetches hashes for the
     complete package of both musl targets with `nix store prefetch-file --hash-type sha256`.
   - `codex-desktop`: reads the official APT metadata at
     `dists/stable/main/binary-<arch>/Packages` and converts the `SHA256` field to SRI —
     **the 500 MB `.deb` is never downloaded**.
   - If nothing changed, the file is left untouched, so no empty PRs are created.
3. When something changed, the workflow runs `nix flake check` and builds both packages
   (validating the new hashes and packaging) before opening a PR from
   `auto-update/codex-<version>`.
4. PRs opened by a bot do not trigger `pull_request` workflows, so the workflow dispatches
   `ci.yml` manually, waits for the `Linux (x86_64)` job, and then squash-merges.
5. After the merge, `release.yml` tags `v<cli version>` and creates a Release. If that tag
   already exists (desktop-only update), it uses `v<cli version>-desktop.<desktop version>` instead.

### Running locally

```bash
# Check for new versions only (writes nothing); exit 0 = up to date, 1 = update available
./scripts/check-version.sh

# Update artifacts/versions.json
GITHUB_TOKEN=$(gh auth token) ./scripts/update-version.sh

# Build + smoke test (same as the CI integration test)
./scripts/test.sh
```

Requirements: `bash`, `curl`, `jq`, `awk`, `nix` (`nix store prefetch-file` / `nix hash convert`).

### Manual upgrade

1. Run `./scripts/update-version.sh`.
2. Review `git diff artifacts/versions.json` (versions and hashes).
3. Run `./scripts/test.sh` to confirm it builds.
4. Open a PR or push directly; pushing to `main`/`master` makes `release.yml` publish automatically.

## Version Pinning

```nix
# Track the latest (recommended)
inputs.codex-nix.url = "github:Tardis07/codex-nix";

# Pin a specific release
inputs.codex-nix.url = "github:Tardis07/codex-nix/v0.172.0";
```

Update to the latest:

```bash
nix flake update codex-nix
```

All releases: `https://github.com/Tardis07/codex-nix/releases`

## Troubleshooting

### `fetchurl` fails or the hash does not match

If the upstream CDN is unreachable, region-restricted, or an upstream republish changed the
hash, point the package at a local file:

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

`srcOverride` only replaces the source; the packaging logic (patcher, wrapper, desktop entry)
is unchanged and no `--impure` is required.

### `codex` fails with "this CLI has no complete local package"

That error means the binary was packaged from the bare `codex-<target>.tar.gz` asset, which has no
`codex-package.json`, so the CLI cannot prepare its background app-server daemon. This flake
packages the complete `codex-package-<target>.tar.gz` instead, so `$out/codex-package.json`,
`$out/codex-path/rg` and `$out/codex-resources/bwrap` are always present. If you see it, you are
running an outdated pin — `nix flake update codex-nix`.

As a temporary workaround the CLI also accepts `--no-daemon`.

### Desktop app reports `libGL.so.1` / ANGLE errors

The launcher already provides `libglvnd` + `mesa` through `LD_LIBRARY_PATH`. If it still fails,
check whether a custom wrapper overrides `LD_LIBRARY_PATH`, or verify with
`LIBGL_ALWAYS_SOFTWARE=1 codex-desktop`.

### Desktop app stuck on the sign-in page / network requests fail

`codex-desktop` needs access to OpenAI services. If `--version` works but the window stays
blank, it is usually a network or proxy issue. Start it with a proxy:

```bash
HTTPS_PROXY=http://127.0.0.1:7890 codex-desktop
```

### Sandbox / `bubblewrap` errors

The Codex CLI uses `bubblewrap` for Linux sandboxing, and this package puts it on
the launcher's `PATH`. If Codex reports a missing helper or a user namespace error,
check that the packaged CLI is being used and that the host allows its Bubblewrap
helper to run. See [Codex's Linux sandbox guidance](https://learn.chatgpt.com/docs/sandboxing)
for distribution-specific setup, including AppArmor restrictions.

Keep the CLI sandbox enabled. If the host or container policy prevents Bubblewrap
from working, collect the exact startup error and host distribution/version before
changing any security policy.

### Electron sandbox crash (`SUID sandbox helper`)

The desktop app's Electron/Chromium sandbox is separate from the Codex CLI sandbox.
Some kernel or container setups restrict user namespaces and can prevent Electron
from starting. The NixOS option `security.unprivilegedUsernsClone` was
[removed in the Nixpkgs revision pinned by this flake](https://github.com/NixOS/nixpkgs/blob/e713fda5ec9fad59317d86214b1ee646a11896ea/nixos/modules/security/misc.nix#L7-L20);
do not add it to a configuration using that revision.

Keep the Electron sandbox enabled for normal use. Record the exact Electron
startup error and the host's NixOS release or Linux distribution when diagnosing
the issue. For background, see [Electron's sandbox documentation](https://www.electronjs.org/docs/latest/tutorial/sandbox).

### Built-in auto-updater

The desktop app ships with an upstream self-updater, but the Nix store is read-only, so updates
are skipped. Upgrade with `nix flake update codex-nix` instead.

### macOS

This flake only packages Linux (`x86_64-linux`, `aarch64-linux`). macOS users should use the
official `.dmg` or another community package.

## Requirements

- Nix with flakes enabled
- `allowUnfree = true` (the desktop app is proprietary OpenAI software; the flake sets this for
  its own `pkgs`, but your nixpkgs still needs to allow unfree when referencing it from a system
  configuration)

## Contributing

1. Fork this repository
2. Create a branch
3. Make sure `./scripts/test.sh` passes
4. Open a pull request

CI runs `nix flake check`, evaluates the aarch64 derivations, and performs a full build plus
smoke test.

## License

The packaging code is released under the MIT license, see [LICENSE](LICENSE).

The Codex CLI is Apache-2.0; the Codex desktop app (ChatGPT desktop) is proprietary software
by OpenAI. This is an unofficial package, not affiliated with or endorsed by OpenAI.
