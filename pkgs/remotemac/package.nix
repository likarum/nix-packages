{
  lib,
  buildGoModule,
  fetchFromGitHub,
  pkg-config,
  wrapGAppsHook4,
  gobject-introspection,
  glib,
  gtk4,
  libadwaita,
  libx11,
  libxfixes,
  libxi,
  wayland,
  ffmpeg,
  libva,
  libepoxy,
  libpulseaudio,
}:
let
  # Amont : main seulement, aucune release. Commit dont la CI amont est verte.
  rev = "b738dbb19562c70722a5aa9eaeef22c0ca61e9a0";
in
buildGoModule (finalAttrs: {
  pname = "remotemac";
  version = "0.1.0-unstable-2026-11-03";

  src = fetchFromGitHub {
    owner = "lucid-fabrics";
    repo = "remotemac";
    inherit rev;
    hash = "sha256-K7oa1MDuYxxdsu8Mo6m7aP7dJFaTX0s1SL3shOj2DuY=";
  };

  vendorHash = "sha256-OCyZN0XriUIJd7XeFoLam7GhgJhUfJuzpWFAFakzusc=";

  # Le dépôt contient aussi les apps Apple de l'amont et leurs outils de build.
  subPackages = [ "cmd/remotemac" ];

  nativeBuildInputs = [
    pkg-config
    wrapGAppsHook4
    gobject-introspection
  ];

  buildInputs = [
    glib
    gtk4
    libadwaita
    libx11
    libxfixes
    libxi
    wayland
    ffmpeg
    libva
    libepoxy
    libpulseaudio
  ];

  ldflags = [
    "-s"
    "-w"
  ];

  # Comme `make install-linux` de l'amont.
  postInstall = ''
    data=cmd/remotemac/data
    id=com.lucidfabrics.RemoteMac
    install -Dm644 $data/$id.desktop $out/share/applications/$id.desktop
    install -Dm644 $data/$id.metainfo.xml $out/share/metainfo/$id.metainfo.xml
    install -Dm644 $data/$id.svg $out/share/icons/hicolor/scalable/apps/$id.svg
    install -Dm644 $data/$id-symbolic.svg $out/share/icons/hicolor/symbolic/apps/$id-symbolic.svg
    for size in 16 24 32; do
      install -Dm644 $data/$id-small.svg $out/share/icons/hicolor/''${size}x$size/apps/$id.svg
    done
  '';

  meta = {
    description = "Remote Mac, a Linux client for the macOS Screen Sharing server (HEVC video, sound, HDR, clipboard, file drops)";
    homepage = "https://github.com/lucid-fabrics/remotemac";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = finalAttrs.pname;
  };
})
