{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  dpkg,
  makeShellWrapper,
  wrapGAppsHook3,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  atk,
  cairo,
  cups,
  dbus,
  expat,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  libdrm,
  libgbm,
  libGL,
  libglvnd,
  libnotify,
  libpulseaudio,
  libsecret,
  libuuid,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxkbfile,
  libxrandr,
  libXScrnSaver,
  libXtst,
  mesa,
  nspr,
  nss,
  pango,
  pipewire,
  systemd,
  vulkan-loader,
  xdg-utils,
  sources ? lib.importJSON ./sources.json,
}:

let
  source =
    sources.sources.${stdenv.hostPlatform.system}
      or (throw "mistral-desktop has no Linux package for ${stdenv.hostPlatform.system}; Mistral publishes amd64 only");

  # Where the .deb puts everything (/opt/Vibe), and where we keep it. The app
  # resolves its resources (app.asar, icons, updater cache) relative to the
  # binary, so the layout under $out only has to stay self-consistent.
  appDir = "lib/mistral-desktop";
in
stdenv.mkDerivation (finalAttrs: {
  pname = "mistral-desktop";
  version = sources.version;

  src = fetchurl {
    inherit (source) url hash;
  };

  nativeBuildInputs = [
    autoPatchelfHook
    dpkg
    makeShellWrapper
    wrapGAppsHook3
  ];

  buildInputs = [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    libdrm
    libgbm
    libGL
    libnotify
    libsecret
    libuuid
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxkbfile
    libxrandr
    libXScrnSaver
    libXtst
    mesa
    nspr
    nss
    pango
    # The system-audio helper the app installs in resources/bin links
    # libpipewire directly, though the .deb does not declare it.
    pipewire
    (lib.getLib systemd)
  ];

  # Loaded with dlopen at runtime rather than linked, so autoPatchelfHook
  # cannot see the need for them from the ELF headers.
  runtimeDependencies = [
    (lib.getLib systemd)
    libglvnd
    libnotify
    libpulseaudio
    libsecret
    vulkan-loader
  ];

  autoPatchelfIgnoreMissingDeps = [
    # Chromium's optional Qt integration, chosen at runtime only under a Qt
    # desktop. The .deb does not depend on Qt either.
    "libQt5Core.so.5"
    "libQt5Gui.so.5"
    "libQt5Widgets.so.5"
    "libQt6Core.so.6"
    "libQt6Gui.so.6"
    "libQt6Widgets.so.6"
    # koffi ships musl prebuilds beside the glibc ones and picks between them
    # at runtime; on NixOS it is always the glibc one.
    "libc.musl-x86_64.so.1"
  ];

  # The .deb has no setuid chrome-sandbox to drop: the postinst makes it setuid
  # only on systems without user namespaces, and NixOS lets Chromium use the
  # unprivileged user namespace sandbox like for chatgpt-desktop. That postinst,
  # its update-alternatives call and its AppArmor profile install (/etc is not
  # ours to write) never run here: the extraction below copies package files
  # only, and no maintainer script is executed, as for chatgpt-desktop.
  unpackPhase = ''
    runHook preUnpack

    dpkg-deb --fsys-tarfile "$src" |
      tar --extract --no-same-permissions --no-same-owner --wildcards './opt/Vibe/*' './usr/share/*'

    runHook postUnpack
  '';

  # Electron ships a prebuilt Chromium whose asar archive and V8 snapshots are
  # checked against their own offsets; rewriting the binary breaks it.
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/${appDir}" "$out/bin" "$out/share"
    cp -r opt/Vibe/. "$out/${appDir}/"
    cp -r usr/share/applications usr/share/icons "$out/share/"

    # Neutralize the built-in updater, as chatgpt-desktop leaves it out of
    # action on the read-only store. Vibe's feed is live (electron-updater,
    # generic provider): with app-update.yml gone, electron-updater has no
    # provider configured and its checks fail locally instead of downloading
    # a 270 MB .deb to hand to pkexec, which NixOS has no use for. Updates
    # come from the pin in sources.json, via scripts/update.py.
    rm "$out/${appDir}/resources/app-update.yml"

    # The bare /opt/Vibe path in Exec= only exists on Debian systems. Point it
    # at the wrapper instead, so a launcher finds the app without the profile
    # having to be on PATH.
    install -Dm644 usr/share/applications/ai.mistral.lechat.desktop.desktop \
      "$out/share/applications/ai.mistral.lechat.desktop.desktop"

    substituteInPlace "$out/share/applications/ai.mistral.lechat.desktop.desktop" \
      --replace-fail "Exec=/opt/Vibe/le-chat-desktop" "Exec=$out/bin/mistral-desktop"

    runHook postInstall
  '';

  # Straight at the Electron binary, no intermediate launcher.
  #
  # xdg-utils is what the app shells out to for opening links and files; the
  # .deb depends on it for the same reason.
  postFixup = ''
    makeShellWrapper "$out/${appDir}/le-chat-desktop" "$out/bin/mistral-desktop" \
      "''${gappsWrapperArgs[@]}" \
      --prefix PATH : ${lib.makeBinPath [ xdg-utils ]} \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations}}"
  '';

  # wrapGAppsHook3 would otherwise wrap the Electron binary directly, and the
  # wrapper it writes replaces argv[0] with a path Chromium then re-execs for
  # its zygote processes.
  dontWrapGApps = true;

  passthru = {
    inherit (source) url;
    updateScript = [
      "python3"
      "scripts/update.py"
      "mistral-desktop"
    ];
  };

  meta = {
    description = "Desktop application for Mistral Vibe, packaged from Mistral's published .deb";
    longDescription = ''
      The official Mistral Vibe desktop application for Linux (Work and Code
      in one window). Mistral publishes amd64 only.

      Repackaged from the .deb Mistral serves from its electron-updater feed
      (latest-linux.yml), pinned to the SHA-256 that feed's own SHA-512
      advertised and we verified at integration time.
    '';
    homepage = "https://mistral.ai/products/vibe";
    downloadPage = "https://docs.mistral.ai/vibe/code/desktop/linux";
    license = {
      fullName = "Mistral AI Terms of Service";
      url = "https://mistral.ai/terms";
      free = false;
      redistributable = false;
    };
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "mistral-desktop";
  };
})
