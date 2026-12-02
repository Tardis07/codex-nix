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

    # Bundled plugins 在 Nix store 中为只读（目录 0555、文件 0444）。
    # Electron 启动与切回焦点时，BundledPluginsMarketplace 会通过 Node 的
    # fs.promises.cp（保留源权限位）把 resources/plugins/openai-bundled 拷贝到
    # ~/.codex/.tmp/bundled-marketplaces/*.staging-*，随后改写 plugin.json
    # 或清理 staging 目录时触发 EACCES，并残留无法删除的 staging 目录。
    # 启动前为当前 store 路径缓存一份用户可写的 plugins 副本，并通过上游内置的
    # CODEX_ELECTRON_BUNDLED_PLUGINS_RESOURCES_PATH 环境变量指向该副本。
    storeId="$(basename "$out")"
    cat > bundled-plugins-hook.sh <<'EOF'
_codex_bundled_plugins_src="@out@/lib/codex-desktop/resources/plugins"
if [ -z "''${CODEX_ELECTRON_BUNDLED_PLUGINS_RESOURCES_PATH:-}" ] && [ -d "$_codex_bundled_plugins_src" ]; then
  _codex_cache_base="''${XDG_CACHE_HOME:-''${HOME:+$HOME/.cache}}"
  if [ -n "$_codex_cache_base" ]; then
    _codex_cache_root="$_codex_cache_base/codex-desktop/bundled-plugins-resources"
    _codex_plugins_res="$_codex_cache_root/@storeId@"
    if [ ! -f "$_codex_plugins_res/.ready" ]; then
      _codex_staging="$_codex_cache_root/.staging-@storeId@-$$"
      ${coreutils}/bin/rm -rf "$_codex_staging" 2>/dev/null || true
      if ${coreutils}/bin/mkdir -p "$_codex_staging/plugins" 2>/dev/null \
        && ${coreutils}/bin/cp -r --preserve=mode,links --no-preserve=ownership "$_codex_bundled_plugins_src/." "$_codex_staging/plugins/" 2>/dev/null \
        && ${coreutils}/bin/chmod -R u+w "$_codex_staging/plugins" 2>/dev/null \
        && ${coreutils}/bin/touch "$_codex_staging/.ready" 2>/dev/null; then
        if ! ${coreutils}/bin/mv -T "$_codex_staging" "$_codex_plugins_res" 2>/dev/null; then
          ${coreutils}/bin/rm -rf "$_codex_staging" 2>/dev/null || true
        fi
        for _codex_old in "$_codex_cache_root"/*; do
          if [ "$_codex_old" = "$_codex_plugins_res" ] || { [ ! -e "$_codex_old" ] && [ ! -L "$_codex_old" ]; }; then
            continue
          fi
          ${coreutils}/bin/chmod -R u+w "$_codex_old" 2>/dev/null || true
          ${coreutils}/bin/rm -rf "$_codex_old" 2>/dev/null || true
        done
      else
        ${coreutils}/bin/chmod -R u+w "$_codex_staging" 2>/dev/null || true
        ${coreutils}/bin/rm -rf "$_codex_staging" 2>/dev/null || true
      fi
    fi
    if [ -f "$_codex_plugins_res/.ready" ]; then
      export CODEX_ELECTRON_BUNDLED_PLUGINS_RESOURCES_PATH="$_codex_plugins_res"
    fi
  fi
fi
_codex_home="''${CODEX_HOME:-''${HOME:+$HOME/.codex}}"
if [ -n "$_codex_home" ] && [ -d "$_codex_home/.tmp/bundled-marketplaces" ]; then
  ${coreutils}/bin/chmod -R u+w "$_codex_home/.tmp/bundled-marketplaces" 2>/dev/null || true
fi
unset _codex_bundled_plugins_src _codex_cache_base _codex_cache_root _codex_plugins_res _codex_staging _codex_old _codex_home
EOF
    substituteInPlace bundled-plugins-hook.sh \
      --replace-fail "@out@" "$out" \
      --replace-fail "@storeId@" "$storeId"

    makeWrapper $out/lib/codex-desktop/ChatGPT $out/bin/codex-desktop \
      --suffix PATH : ${runtimePath} \
      --suffix LD_LIBRARY_PATH : ${glLibraryPath} \
      --suffix XDG_DATA_DIRS : ${gsettingsSchemaPath} \
      --set-default NIX_SSL_CERT_FILE ${cacert}/etc/ssl/certs/ca-bundle.crt \
      --run "$(cat bundled-plugins-hook.sh)" \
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
