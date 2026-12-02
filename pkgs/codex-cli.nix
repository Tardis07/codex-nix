{
  lib,
  stdenv,
  fetchurl,
  installShellFiles,
  sources ? import ./sources.nix,
  # 用于上游 CDN 不可达 / 哈希漂移时，改为本地文件：
  # srcOverride = ./codex-package-x86_64-unknown-linux-musl.tar.gz;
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

  # 必须使用上游的 "package" 产物（codex-package-<target>.tar.gz），
  # 而不是裸的 codex-<target>.tar.gz：后者只有单个可执行文件，缺少
  # codex-package.json / codex-path / codex-resources，启动后台 app-server
  # 时会报 "this CLI has no complete local package"。
  #
  # 包内全部是 musl 静态二进制，因此不需要 autoPatchelf。
  sourceRoot = ".";

  nativeBuildInputs = [
    installShellFiles
  ];

  installPhase = ''
    runHook preInstall

    # 上游布局本身就是「包根目录」，原样安装到 $out：
    #   $out/bin/codex              入口
    #   $out/codex-package.json     清单（daemon 会读取）
    #   $out/codex-path/rg          内置 ripgrep（自动加入 PATH）
    #   $out/codex-resources/...    bwrap、voice 等资源
    mkdir -p $out
    cp -a ./bin ./codex-path ./codex-resources ./codex-package.json $out/
    chmod -R u+w $out

    for shell in bash zsh fish; do
      $out/bin/codex completion "$shell" > "codex.$shell" || true
    done
    installShellCompletion --bash codex.bash --zsh codex.zsh --fish codex.fish || true

    runHook postInstall
  '';

  # 冒烟测试：二进制能跑，且包清单在位（daemon 依赖它）
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    $out/bin/codex --version
    test -f $out/codex-package.json
    test -x $out/codex-path/rg
    test -x $out/codex-resources/bwrap
    runHook postInstallCheck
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
