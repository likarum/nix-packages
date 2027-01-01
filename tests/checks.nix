{ pkgs }:
let
  inherit (pkgs) lib chatgpt-desktop claude-desktop coroslink comfyui-desktop claude-code-libsecret sddm-theme-hexa-retro fastflowlm lemonade-server luciole mistral-desktop remotemac;
in {
  inherit chatgpt-desktop claude-desktop coroslink comfyui-desktop claude-code-libsecret sddm-theme-hexa-retro
    fastflowlm lemonade-server luciole remotemac;

  update-validation = pkgs.runCommand "update-validation" { nativeBuildInputs = [ pkgs.python3 ]; } ''
    export PYTHONDONTWRITEBYTECODE=1
    python -m unittest discover -s ${../.}/tests -p 'test_*.py'
    touch $out
  '';
  workflows = pkgs.runCommand "workflow-validation" { nativeBuildInputs = [ pkgs.actionlint ]; } ''
    actionlint ${../.github/workflows/check.yml} ${../.github/workflows/update.yml} \
      ${../.github/workflows/automerge.yml}
    touch $out
  '';
  scripts = pkgs.runCommand "script-validation" { nativeBuildInputs = [ pkgs.shellcheck ]; } ''
    shellcheck --shell=bash --external-sources ${../scripts/pin-slug.sh} ${../scripts/automerge.sh}
    touch $out
  '';
  chatgpt-store-copies = pkgs.runCommand "chatgpt-store-copies" { nativeBuildInputs = [ pkgs.nodejs ]; } ''
    node ${../pkgs/chatgpt-desktop/nix/store-copies-test.js} ${../pkgs/chatgpt-desktop/nix/store-copies.js}
    touch $out
  '';
  chatgpt-version = pkgs.runCommand "chatgpt-version" { nativeBuildInputs = [ pkgs.jq ]; } ''
    test "$(jq -r .version ${chatgpt-desktop}/lib/chatgpt/resources/linux-package-metadata.json)" = "${chatgpt-desktop.version}"
    touch $out
  '';
  chatgpt-asar = pkgs.runCommand "chatgpt-asar" { nativeBuildInputs = [ pkgs.asar ]; } ''
    archive=${chatgpt-desktop}/lib/chatgpt/resources/app.asar
    asar extract-file "$archive" .vite/build/early-bootstrap.js
    asar extract-file "$archive" .vite/build/worker.js
    asar extract-file "$archive" node_modules/@parcel/watcher/node_modules/detect-libc/lib/filesystem.js
    grep -q 'Prepended by the chatgpt-desktop Nix package' early-bootstrap.js
    grep -q 'Prepended by the chatgpt-desktop Nix package' worker.js
    grep -q "LDD_PATH = '${builtins.storeDir}/.*/bin/ldd'" filesystem.js
    # Avoid grep -q + pipefail/SIGPIPE on this large archive listing.
    asar list --is-pack "$archive" > archive-files
    grep -q '^unpack : /node_modules/better-sqlite3/build/Release/better_sqlite3.node$' archive-files
    touch $out
  '';
  mistral-desktop-files = pkgs.runCommand "mistral-desktop-files" { nativeBuildInputs = [ pkgs.glibc.bin ]; } ''
    # Sans affichage ni trousseau : les fichiers sont ceux attendus, le lanceur
    # et le binaire amont sont en place, et l'updater intégré est bien neutralisé.
    test -x ${mistral-desktop}/bin/mistral-desktop
    test -x ${mistral-desktop}/lib/mistral-desktop/le-chat-desktop
    test -s ${mistral-desktop}/share/applications/ai.mistral.lechat.desktop.desktop
    grep -q "Exec=${mistral-desktop}/bin/mistral-desktop" ${mistral-desktop}/share/applications/ai.mistral.lechat.desktop.desktop
    test -s ${mistral-desktop}/share/icons/hicolor/512x512/apps/le-chat-desktop.png
    # L'updater neutralisé : electron-updater sans fournisseur ne télécharge rien.
    test ! -e ${mistral-desktop}/lib/mistral-desktop/resources/app-update.yml
    touch $out
  '';
  claude-libsecret = pkgs.runCommand "claude-libsecret" { nativeBuildInputs = [ pkgs.python3 ]; } ''
    # Exercise the dlopen that motivated the wrapper, not a version-string test.
    LD_LIBRARY_PATH=${lib.makeLibraryPath [ pkgs.libsecret ]} \
      python -c 'import ctypes; ctypes.CDLL("libsecret-1.so.0")'
    test -x ${claude-code-libsecret}/bin/claude
    touch $out
  '';
  theme-assets = pkgs.runCommand "sddm-theme-assets" { nativeBuildInputs = [ pkgs.imagemagick ]; } ''
    theme=${sddm-theme-hexa-retro}/share/sddm/themes/hexa_retro
    test -s "$theme/Main.qml"
    test -s "$theme/metadata.desktop"
    grep -qx 'QtVersion=6' "$theme/metadata.desktop"
    test "$(magick identify "$theme/hexa_retro.gif" | wc -l)" -eq 90
    touch $out
  '';
  # Sans NPU ni réseau : le binaire démarre, toutes les bibliothèques se résolvent
  # et le greffon XRT est placé là où XRT le cherche (<racine>/lib/x86_64-linux-gnu).
  fastflowlm-smoke = pkgs.runCommand "fastflowlm-smoke" { nativeBuildInputs = [ pkgs.glibc.bin ]; } ''
    export HOME=$TMPDIR
    # Pas de grep -q en bout de tube : SIGPIPE + pipefail rendrait le test instable.
    root=${fastflowlm}/lib/fastflowlm
    # flm-real exige AVX-512 (F/BW/DQ/VL), présent sur les Ryzen AI (Zen 5) mais
    # pas sur tous les runners CI (AMD EPYC 7763, Zen 3) : sans lui, SIGILL.
    # Les vérifications statiques ci-dessous tournent dans tous les cas.
    if grep -qw avx512f /proc/cpuinfo && grep -qw avx512bw /proc/cpuinfo \
      && grep -qw avx512dq /proc/cpuinfo && grep -qw avx512vl /proc/cpuinfo; then
      test "$(${fastflowlm}/bin/flm --version)" = "FLM v${fastflowlm.version}"
      ${fastflowlm}/bin/flm --help > help.txt
      grep -q 'validate' help.txt
      ${fastflowlm}/bin/flm list > list.txt
      grep -q 'd3:edge' list.txt
    else
      echo "CPU sans AVX-512 : exécution de flm ignorée, vérifications statiques seules"
    fi
    test -s ${fastflowlm}/share/flm/xclbins/Gemma3-1B-NPU2/layer.xclbin
    test -e $root/lib/x86_64-linux-gnu/libxrt_driver_xdna.so.2
    # flm-real dépend de tous les moteurs NPU : un seul ldd couvre la fermeture.
    for f in $root/flm-real $root/lib/x86_64-linux-gnu/libxrt_driver_xdna.so.2; do
      if ldd "$f" | grep -q 'not found'; then ldd "$f"; echo "bibliothèque manquante pour $f"; exit 1; fi
    done
    touch $out
  '';
  lemonade-defaults = pkgs.runCommand "lemonade-defaults" { nativeBuildInputs = [ pkgs.jq ]; } ''
    d=${lemonade-server}/lib/lemonade-server
    test "$(jq -r .flm.prefer_system $d/defaults-nixos.json)" = true
    # L'amont reste intact et seule cette clé diffère.
    test "$(jq -r .flm.prefer_system $d/resources/defaults.json)" = false
    test "$(jq -S 'del(.flm.prefer_system)' $d/defaults-nixos.json)" = "$(jq -S 'del(.flm.prefer_system)' $d/resources/defaults.json)"
    # Pas de grep -q en bout de tube : SIGPIPE + pipefail rendrait le test instable.
    grep -c 'LEMONADE_DEFAULTS_PATH' ${lemonade-server}/bin/lemond > count.txt
    test "$(cat count.txt)" -ge 1
    touch $out
  '';
  lemonade-smoke = pkgs.runCommand "lemonade-smoke" { nativeBuildInputs = [ pkgs.curl pkgs.glibc.bin ]; } ''
    export HOME=$TMPDIR
    test "$(${lemonade-server}/bin/lemonade --version)" = "lemonade version ${lemonade-server.version}"
    ${lemonade-server}/bin/lemonade --help > help.txt
    grep -q 'Lemonade CLI' help.txt
    for f in ${lemonade-server}/lib/lemonade-server/lemond ${lemonade-server}/lib/lemonade-server/lemonade; do
      if ldd "$f" | grep -q 'not found'; then ldd "$f"; exit 1; fi
    done
    # Serveur local seul (port non standard, boucle locale du bac à sable).
    ${lemonade-server}/bin/lemond --port 13399 > lemond.log 2>&1 &
    pid=$!
    for _ in $(seq 1 30); do
      curl -sf http://127.0.0.1:13399/api/v1/health > health.json && break
      sleep 1
    done
    kill $pid || true
    grep -q '"status":"ok"' health.json || { cat lemond.log; exit 1; }
    touch $out
  '';
  # Sans affichage, ni trousseau, ni réseau : les bibliothèques se résolvent, les
  # options sont lues et la liste des Mac enregistrés (vide) s'affiche.
  remotemac-smoke = pkgs.runCommand "remotemac-smoke" { nativeBuildInputs = [ pkgs.glibc.bin ]; } ''
    export HOME=$TMPDIR
    if ldd ${remotemac}/bin/.remotemac-wrapped | grep -q 'not found'; then
      ldd ${remotemac}/bin/.remotemac-wrapped; exit 1
    fi
    ${remotemac}/bin/remotemac -list > list.txt
    test ! -s list.txt
    ${remotemac}/bin/remotemac -h > help.txt 2>&1 || true
    grep -q 'usage: remotemac' help.txt
    test -s ${remotemac}/share/applications/com.lucidfabrics.RemoteMac.desktop
    test -s ${remotemac}/share/icons/hicolor/scalable/apps/com.lucidfabrics.RemoteMac.svg
    touch $out
  '';
}
