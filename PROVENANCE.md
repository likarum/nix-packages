# Provenance des recettes

- `pkgs/claude-desktop/package.nix` : extrait de la configuration NixOS de likarum,
  elle-même basée sur https://github.com/NixOS/nixpkgs/pull/537215. Les correctifs
  locaux Cowork/FHS, navigateur et keyring sont conservés. Licence du packaging
  nixpkgs : `licenses/nixpkgs-MIT.txt`. Les auteurs indiqués par la recette sont
  conservés. Les binaires proviennent de `downloads.claude.ai`.
- `pkgs/chatgpt-desktop/package.nix` et `nix/*.js`, `nix/patch-asar.cjs` : adaptés
  de https://github.com/danielbodart/chatgpt-desktop au commit
  `0760c41619de6572fb921de6561357496afe94db` (MIT, Dan Bodart ; texte conservé dans
  `licenses/chatgpt-packaging-MIT.txt`). Adaptations locales : options navigateur
  et keyring, updater commun, aucune configuration du cache Cachix tiers.
- `pkgs/chatgpt-desktop/openai-archive-keyring.asc` : clé publique reprise du même
  commit. Empreinte `3BFA0E4AE8B8CC16A2D9BA684A3B4A566C4660E4` (« Codex Linux
  Repository »). L'amont décrit son extraction du postinst d'un `.deb` OpenAI
  téléchargé par HTTPS. Notre updater n'exécute jamais ce postinst, ni aucun
  script téléchargé, et refuse toute rotation automatique de clé.
- Les sources ChatGPT sont vérifiées contre l'index signé officiel à l'intégration.
  Source produit : https://learn.chatgpt.com/docs/linux/linux-app.
- `pkgs/coroslink/` : recette extraite de `common/coroslink.nix`, configuration
  personnelle de likarum. Binaire : https://github.com/JunAkerBuilds/CorosLink.
- `pkgs/comfyui-desktop/` : recette originale. Binaire : AppImage ToDesktop de Comfy
  Desktop (https://github.com/Comfy-Org/Comfy-Desktop, source en double licence
  AGPL-3.0-or-later / commerciale, d'où `agpl3Plus`). Métadonnées de version :
  `https://download.todesktop.com/241130tqe9q3y/latest-linux.yml` (electron-builder) ;
  la recette épingle l'URL versionnée du fichier nommé
  (`comfyui-desktop-2-<version>-build-<id>-x86_64.AppImage`), jamais l'URL « latest ».
  `scripts/update.py` lit ce YAML, télécharge le fichier, vérifie le `sha512`
  annoncé et enregistre le hash SHA-256 SRI. Pas de signature claimée. L'amont ne
  publie que la dernière version : un pin ancien devient vérifiable seulement
  tant qu'il reste la dernière.
- `pkgs/claude-code-libsecret/` : wrapper extrait de `common/users.nix`, sans
  modifier le binaire Claude Code fourni par nixpkgs-unstable.
- `pkgs/sddm-theme-hexa-retro/` : recette et QML extraits de
  `common/desktop/sddm-hexa-retro*`, auteur likarum, GPL-3.0 selon metadata.desktop.
  Les images proviennent du paquet nixpkgs `adi1090x-plymouth-themes` et ne sont
  pas copiées dans ce dépôt. Les réglages SDDM de l'hôte restent dans NixOS.
- `pkgs/fastflowlm/` : recette originale, MIT. Binaire : archive portable
  `fastflowlm_1.0.12_linux.tar.gz` de https://github.com/ROCm/FastFlowLM (release
  v1.0.12, marquée « Latest » au 2026-11-11). Choix : l'archive embarque déjà XRT
  2.25 et le greffon `libxrt_driver_xdna`, ce qui évite de compiler XRT
  (Xilinx/XRT, xdna-driver, sous-modules, long à construire sur la CI) ; aucun paquet `xrt` séparé n'est
  donc fourni. Licences : depuis la 1.0.17, l'amont publie l'ensemble sous MIT
  (code d'orchestration, CLI et noyaux NPU) et a retiré `LICENSE_BINARY.txt` et
  `LICENSE_RUNTIME.txt` de l'archive ; seul `THIRD_PARTY_NOTICES.txt` subsiste et
  est inclus par le paquet dans `share/doc/fastflowlm`. `meta.license` vaut donc
  `mit` (auparavant `unfree`, licence binaire AMD des `.xclbin`). Le
  `TERMS.md` mentionné par d'anciennes versions n'existe plus dans l'amont.
  La mise en place du miroir
  `lib/x86_64-linux-gnu` (racine XRT via `dladdr`) reprend la logique du script
  `flm` de l'archive, appliquée à la construction. Version : la 1.0.12 est la
  dernière stable ; la régression ROCm/FastFlowLM#655 (`--asr` + `--embed`
  simultanés) est ouverte et non propre à une version.
- `pkgs/lemonade-server/` : recette originale, MIT. Binaires `lemond` et `lemonade` :
  archive `lemonade-embeddable-2026.44.1-ubuntu-x64.tar.gz` de
  https://github.com/lemonade-sdk/lemonade (Apache-2.0, `LICENSE` conservé).
  Ressources (interface web, schémas) : données du `.deb` Debian 13 de la même
  release, ses binaires ne sont pas utilisés. Choix de la 2026.44.1 : la 2026.45.3
  exige glibc 2.43, absente de NixOS 26.05 (glibc 2.42) ; les binaires du `.deb`
  exigeraient des bibliothèques Debian absentes de nixpkgs (cpp-httplib 0.41,
  libwebsockets 19). Ce choix est tenu par `max_version` dans `scripts/update.py` :
  la mise à jour automatique s'arrête à la 2026.44.1 et signale la release
  retenue ; à relever quand nixpkgs fournira glibc 2.43. Adaptation locale : copie de `defaults.json` avec seul
  `flm.prefer_system = true` (jq), désignée par `LEMONADE_DEFAULTS_PATH` dans le
  wrapper de `lemond`, pour que Lemonade utilise le `flm` du paquet au lieu de
  télécharger son propre FLM.
- `pkgs/luciole/package.nix` : adapté de `nix/package.nix` amont
  (https://github.com/noctalia-dev/luciole, MIT, commit
  `aadff3072e7e63262ce91ee3b6fd47d19c6f616d`, CI amont verte). Adaptations
  locales : `fetchFromGitHub` au lieu de la source locale, `gcc16Stdenv`
  (l'amont vérifie GCC 16 ; le GCC 15.3 de nixos-26.05 n'est pas validé),
  wayland-protocols 1.50 (le 1.48 de nixos-26.05 est sous le minimum 1.49),
  `-Dnative_optimizations=false` et `build_revision` fixé au SHA court. Aucune
  mise à jour automatique : l'amont n'a pas de release, et fusionner un `main`
  non relu après un délai ne serait pas une relecture. Monter `rev`, `version`
  et `hash` à la main.
- `pkgs/remotemac/package.nix` : recette originale, MIT. Source :
  https://github.com/lucid-fabrics/remotemac (GPL-3.0-or-later), commit
  `b738dbb19562c70722a5aa9eaeef22c0ca61e9a0` de `main`, CI amont verte (app
  Linux, cœur de protocole, utilitaire Mac). Ce dépôt est un fork de
  https://github.com/nekohasekai/open-screen-sharing, dont il garde le chemin de
  module Go ; seul `cmd/remotemac` est compilé, pas les apps Apple ni
  `machelper/`. Dépendances : `go.sum` de l'amont, figé par `vendorHash`. Les
  fichiers d'installation (desktop, metainfo, icônes) suivent la cible
  `install-linux` du Makefile amont. Revue du 2026-12-18 à ce commit, bornée à
  la recherche de porte dérobée et d'exfiltration : rien trouvé dans le client
  Linux, l'utilitaire Mac ni les modifications du fork ; `go mod verify` passe.
  Le commit contient un exécutable Mach-O arm64 versionné par erreur
  (`cmd/remotemac/sharelinux`), que rien ne compile ni n'installe ; retrait
  proposé à l'amont (lucid-fabrics/remotemac#1). Aucune mise à jour
  automatique : l'amont n'a pas de release. Monter `rev`, `version`, `hash` et
  `vendorHash` à la main, après relecture du diff amont.
- `pkgs/mistral-desktop/package.nix` : recette originale, modèle
  `pkgs/chatgpt-desktop/package.nix` (.deb Electron vendu, mainteneur amont
  jamais exécuté). Binaire : `vibe-<version>-amd64-linux.deb` publié par Mistral
  sur son flux electron-updater `latest-linux.yml`
  (https://storage.googleapis.com/mistralai-ci-desktop-app/latest-linux.yml,
  annonce produit : https://mistral.ai/products/vibe). La recette épingle
  l'URL versionnée du fichier nommé, jamais d'URL « latest » ; `scripts/update.py`
  lit ce YAML, télécharge le fichier, vérifie le `sha512` annoncé par le flux et
  enregistre le hash SHA-256 SRI. Pas de signature claimée : le flux ne publie
  que la dernière version, un pin ancien n'est donc vérifiable que tant qu'il
  reste la dernière. App id amont `ai.mistral.lechat.desktop`, binaire
  `le-chat-desktop` ; Mistral ne publie pas d'arm64. Choix locaux : le postinst
  (update-alternatives, chmod setuid de `chrome-sandbox`, profil AppArmor vers
  /etc) n'est jamais exécuté — NixOS laisse Chromium utiliser le bac à sable à
  espaces de noms non privilégiés, comme chatgpt-desktop ; l'updater intégré est
  neutralisé par le retrait de `resources/app-update.yml` (electron-updater se
  retrouve sans fournisseur et ne télécharge plus de .deb à confier à pkexec),
  l'application conservant sa connexion dans le trousseau système sans aucune
  option `passwordStore` imposée. Licence : unfree (conditions d'utilisation
  Mistral), `sourceProvenance` binaire natif.
- Étudié sans reprise de code : https://github.com/noamsto/nix-amd-ai (MIT,
  commit `e11eddc66283c8b99a29b2ecfc719d6e7e50f791`), qui compile XRT, le greffon,
  FastFlowLM et Lemonade depuis les sources. Aucune recette n'en a été copiée,
  donc aucun texte de licence supplémentaire n'est joint.

Aucune configuration réseau, clé privée, donnée utilisateur ou secret du dépôt
NixOS n'est inclus dans ce dépôt de paquets.
