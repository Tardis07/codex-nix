{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  cairo,
  cups,
  dbus,
  expat,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gsettings-desktop-schemas,
  gtk3,
  graphite2,
  harfbuzz,
  libdrm,
  libgbm,
  libglvnd,
  libnotify,
  libpulseaudio,
  libusb1,
  libxkbcommon,
  mesa,
  nspr,
  nss,
  pango,
  pipewire,
  systemd,
  tpm2-tss,
  wayland,
  libX11,
  libXcomposite,
  libXcursor,
  libXdamage,
  libXext,
  libXfixes,
  libXi,
  libXrandr,
  libXrender,
  libXScrnSaver,
  libXtst,
  libxcb,
  libxshmfence,
  zlib,
  cacert,
  bash,
  coreutils,
  findutils,
  gnugrep,
  gnused,
  ripgrep,
  bubblewrap,
  nodejs,
  xdg-utils,
  sources ? import ./sources.nix,
  # 用于上游 CDN 不可达 / 哈希漂移时，改为本地文件：srcOverride = ./chatgpt.deb;
  srcOverride ? null,
}:
let
  system = stdenv.hostPlatform.system;
  info = sources.codex-desktop;
  manifest = info.for system;

  src =
    if srcOverride != null
    then srcOverride
    else fetchurl {
      name = "chatgpt_${info.version}_${manifest.arch}.deb";
      inherit (manifest) url hash;
    };

  # Electron / Chromium 运行时依赖（等价于 nixpkgs 中 electron 的 libraries 列表）
  runtimeLibs = [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    gdk-pixbuf
    glib
    graphite2
    gtk3
    harfbuzz
    libdrm
    libgbm
    libglvnd
    libnotify
    libpulseaudio
    libusb1
    libxkbcommon
    mesa
    nspr
    nss
    pango
    pipewire
    systemd
    tpm2-tss
    wayland
    libX11
    libXcomposite
    libXcursor
    libXdamage
    libXext
    libXfixes
    libXi
    libXrandr
    libXrender
    libXScrnSaver
    libXtst
    libxcb
    libxshmfence
    zlib
    stdenv.cc.cc.lib
  ];

  # 桌面端会调用外部命令（codex 内置、rg、bwrap、git 等由用户环境提供）
  runtimePath = lib.makeBinPath [
    bash
    coreutils
    findutils
    gnugrep
    gnused
    ripgrep
    bubblewrap
    nodejs
    xdg-utils
  ];

  # Electron/ANGLE 在运行时 dlopen libGL/libEGL，RPATH 不生效，需要 LD_LIBRARY_PATH
  glLibraryPath = lib.makeLibraryPath [
    libglvnd
    mesa
  ];

  gsettingsSchemaPath = lib.makeSearchPath "share/gsettings-schemas" [
    glib
    gtk3
    gsettings-desktop-schemas
  ];
in
stdenv.mkDerivation {
  pname = "codex-desktop";
  inherit (info) version;

  inherit src;

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = runtimeLibs;

  # libqt5_shim / libqt6_shim 只在系统存在 Qt 时被 Electron 按需 dlopen，
  # 缺失不影响启动，因此不引入整套 Qt。
  autoPatchelfIgnoreMissingDeps = [
    "libQt5Core.so.5"
    "libQt5Gui.so.5"
    "libQt5Widgets.so.5"
    "libQt6Core.so.6"
    "libQt6Gui.so.6"
    "libQt6Widgets.so.6"
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --extract "$src" .
    runHook postUnpack
  '';

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib $out/bin
    cp -r usr/lib/chatgpt $out/lib/codex-desktop

    makeWrapper $out/lib/codex-desktop/ChatGPT $out/bin/codex-desktop \
      --suffix PATH : ${runtimePath} \
      --suffix LD_LIBRARY_PATH : ${glLibraryPath} \
      --suffix XDG_DATA_DIRS : ${gsettingsSchemaPath} \
      --set-default NIX_SSL_CERT_FILE ${cacert}/etc/ssl/certs/ca-bundle.crt \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations}}"

    # 桌面入口
    mkdir -p $out/share/applications $out/share/icons/hicolor/512x512/apps
    cp usr/share/pixmaps/chatgpt.png $out/share/icons/hicolor/512x512/apps/codex-desktop.png
    substitute usr/share/applications/chatgpt.desktop \
      $out/share/applications/codex-desktop.desktop \
      --replace-fail "Exec=chatgpt" "Exec=codex-desktop" \
      --replace-fail "Icon=chatgpt" "Icon=codex-desktop" \
      --replace-fail "Name=ChatGPT" "Name=Codex Desktop"

    runHook postInstall
  '';

  meta = {
    description = "OpenAI Codex desktop app (ChatGPT app for Linux)";
    homepage = "https://openai.com/codex";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = info.systems;
    mainProgram = "codex-desktop";
  };
}
