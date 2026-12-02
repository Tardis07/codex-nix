{
  lib,
  stdenv,
  fetchurl,
  installShellFiles,
  makeWrapper,
  ripgrep,
  bubblewrap,
  sources ? import ./sources.nix,
  # 用于上游 CDN 不可达 / 哈希漂移时，改为本地文件：srcOverride = ./codex.tar.gz;
  srcOverride ? null,
}:
let
  system = stdenv.hostPlatform.system;
  info = sources.codex-cli;
  manifest = info.for system;

  src =
    if srcOverride != null
    then srcOverride
    else fetchurl {
      inherit (manifest) url hash;
    };
in
stdenv.mkDerivation {
  pname = "codex-cli";
  inherit (info) version;

  inherit src;

  # 官方发布的是 musl 静态链接单文件，无需 autoPatchelf。
  sourceRoot = ".";

  nativeBuildInputs = [
    installShellFiles
    makeWrapper
  ];

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin
    install -m0755 ./codex-${manifest.target} $out/bin/codex

    # ripgrep 用于代码检索，bubblewrap 用于 Linux 沙箱模式
    wrapProgram $out/bin/codex \
      --suffix PATH : ${lib.makeBinPath [ ripgrep bubblewrap ]}

    for shell in bash zsh fish; do
      $out/bin/codex completion "$shell" > "codex.$shell" || true
    done
    installShellCompletion --bash codex.bash --zsh codex.zsh --fish codex.fish || true

    runHook postInstall
  '';

  meta = {
    description = "OpenAI Codex CLI - coding agent that runs in your terminal";
    homepage = "https://github.com/openai/codex";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = info.systems;
    mainProgram = "codex";
  };
}
