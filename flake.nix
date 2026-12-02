{
  description = "OpenAI Codex CLI and Codex desktop app packaged for Nix/NixOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = {
    self,
    nixpkgs,
    flake-utils,
    ...
  }:
    flake-utils.lib.eachSystem ["x86_64-linux" "aarch64-linux"] (
      system: let
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfree = true;
        };

        packages = {
          codex-cli = pkgs.callPackage ./pkgs/codex-cli.nix {};
          codex-desktop = pkgs.callPackage ./pkgs/codex-desktop.nix {};
          default = packages.codex-desktop;
        };

        apps = {
          codex-cli = {
            type = "app";
            program = "${packages.codex-cli}/bin/codex";
            meta.description = "OpenAI Codex CLI";
          };
          codex-desktop = {
            type = "app";
            program = "${packages.codex-desktop}/bin/codex-desktop";
            meta.description = "OpenAI Codex desktop app";
          };
        };
      in {
        inherit packages;

        apps = apps // {default = apps.codex-desktop;};

        devShells.default = pkgs.mkShell {
          buildInputs = with pkgs; [
            nix
            git
            jq
            curl
            nodejs
          ];

          shellHook = ''
            echo "codex-nix 开发环境"
            echo "  nix build .#codex-cli"
            echo "  nix run   .#codex-cli -- --version"
            echo "  nix build .#codex-desktop"
          '';
        };
      }
    )
    // {
      overlays.default = final: prev: {
        codex-cli = final.callPackage ./pkgs/codex-cli.nix {};
        codex-desktop = final.callPackage ./pkgs/codex-desktop.nix {};
      };
    };
}
