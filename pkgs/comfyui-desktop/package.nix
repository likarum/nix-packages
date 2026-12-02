{ lib, fetchurl, appimageTools }:
let
  sources = lib.importJSON ./sources.json;
  pname = "comfyui-desktop";
  inherit (sources) version;
  src = fetchurl { inherit (sources.sources.x86_64-linux) url hash; };
  contents = appimageTools.extractType2 { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;
  # L'application crée au premier lancement un environnement Python (uv, wheels
  # PyTorch/ROCm manylinux) hors du store : l'environnement FHS doit donc fournir
  # les bibliothèques système usuelles que ces wheels chargent par dlopen.
  extraPkgs = p: [
    p.stdenv.cc.cc.lib # libstdc++, libgcc_s
    p.zlib
    p.libGL
    p.libdrm # libdrm_amdgpu pour ROCm/HIP
    p.numactl # libnuma (ROCm)
    p.glib # opencv, pillow, etc.
    p.libglvnd
    p.vulkan-loader
    p.libxcb
    p.libx11
    p.openssl
    p.bzip2
    p.xz
    p.libffi
    p.ncurses
    p.expat
    p.sqlite
    p.git # ComfyUI et ses nœuds personnalisés sont gérés via git
  ];
  extraInstallCommands = ''
    install -Dm444 ${contents}/comfyui-desktop-2.desktop \
      $out/share/applications/${pname}.desktop
    # Conserve les options amont (--no-sandbox) ; le binaire installé s'appelle ${pname}.
    substituteInPlace $out/share/applications/${pname}.desktop \
      --replace-fail 'Exec=AppRun' 'Exec=${pname}' \
      --replace-fail 'Icon=comfyui-desktop-2' 'Icon=${pname}'
    # Toutes les tailles d'icône fournies par l'amont (hicolor), renommées.
    for dir in ${contents}/usr/share/icons/hicolor/*/apps; do
      size=$(basename "$(dirname "$dir")")
      install -Dm444 "$dir"/*.png $out/share/icons/hicolor/$size/apps/${pname}.png
    done
  '';
  passthru.updateScript = [ "python3" "scripts/update.py" "comfyui-desktop" ];
  meta = {
    description = "Comfy Desktop (ComfyUI Desktop), application de bureau pour ComfyUI";
    homepage = "https://github.com/Comfy-Org/Comfy-Desktop";
    # Source en double licence (AGPL-3.0-or-later ou licence commerciale) ; le
    # binaire ToDesktop est distribué gratuitement.
    license = lib.licenses.agpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
