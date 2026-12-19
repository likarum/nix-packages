# nix-packages

Recettes personnelles de likarum. Un flake, dix paquets, mises à jour proposées
par GitHub Actions. Aucun déploiement, service persistant ni cache tiers n'est
ajouté par ce flake. Un seul secret de dépôt existe, `ANTHROPIC_API_KEY`, utilisé
par le workflow Review (voir « Revue agent des sources non signées ») ; aucun
secret n'entre dans un paquet ni dans une configuration.

## Paquets

| Attribut | Origine et adaptations |
|---|---|
| `claude-desktop` | `.deb` Anthropic ; environnement FHS, correctifs Cowork ; options `browser` et `passwordStore` |
| `chatgpt-desktop` | `.deb` OpenAI ; adaptation ELF, copie depuis le store et détection libc ; options `browser` et `passwordStore` |
| `coroslink` | AppImage du projet CorosLink ; lanceur, icône, ffmpeg/yt-dlp |
| `comfyui-desktop` | AppImage ToDesktop officielle de Comfy Desktop (ComfyUI) ; environnement FHS pour les wheels Python/ROCm installées au premier lancement |
| `claude-code-libsecret` | Claude Code de nixpkgs-unstable avec libsecret dans le chemin des bibliothèques |
| `sddm-theme-hexa-retro` | Thème QML maison et animation issue du thème Plymouth hexa_retro |
| `fastflowlm` | Archive portable officielle FastFlowLM (commande `flm`), avec XRT 2.25 et le greffon `amdxdna` embarqués ; **non libre** |
| `lemonade-server` | Binaires officiels `lemond` et `lemonade` (API compatible OpenAI, port 13305) ; `flm` dans leur `PATH` |
| `luciole` | Gestionnaire de fichiers Wayland de Noctalia, compilé depuis un commit de `main` (aucune release amont) ; GCC 16, wayland-protocols 1.50 ; **épinglé à la main**, hors mises à jour automatiques |
| `remotemac` | Client Linux du Partage d'écran macOS (vidéo HEVC, son, HDR, presse-papiers, fichiers), compilé depuis un commit de `main` de `lucid-fabrics/remotemac` (aucune release amont) ; GTK 4 et libadwaita ; **épinglé à la main**, hors mises à jour automatiques |

Les sorties exposées et la CI ciblent **x86_64-linux**. Les manifests Debian
conservent aussi les hashes arm64, sans prétendre valider cette architecture.
PrismLauncher, Basic Memory et Hermes ne sont pas migrés dans ce dépôt.

## Utilisation

```bash
nix build github:likarum/nix-packages#chatgpt-desktop
nix run github:likarum/nix-packages#chatgpt-desktop
```

`nix run` lance réellement l'application avec les droits de l'utilisateur.
Le premier lancement interactif doit vérifier login, keyring, fichiers et outils.
Un build vert ne valide pas ces fonctions.

Dans un flake NixOS :

```nix
inputs.maison = {
  url = "github:likarum/nix-packages";
  inputs.nixpkgs.follows = "nixpkgs";
  inputs.nixpkgs-unstable.follows = "nixpkgs-unstable";
};
```

Ajouter `maison` aux arguments de `outputs`, puis l'overlay au module de l'hôte :

```nix
nixpkgs.overlays = [ maison.overlays.default ];
nixpkgs.config.allowUnfree = true;
```

L'overlay utilise `pkgs.unstable.claude-code` si le consommateur expose déjà cet
ensemble ; sinon il utilise le nixpkgs-unstable verrouillé ici. Les autres paquets
utilisent le nixpkgs du consommateur. La CI NixOS doit donc aussi évaluer le
résultat de l'intégration après chaque mise à jour de l'input.

Installer les paquets choisis dans `environment.systemPackages` ou dans le profil
utilisateur. Exemple adapté à une session Hyprland :

```nix
users.users.likarum.packages = [
  (pkgs.claude-desktop.override {
    browser = pkgs.brave;
    passwordStore = "gnome-libsecret";
  })
  (pkgs.chatgpt-desktop.override {
    browser = pkgs.brave;
    passwordStore = "gnome-libsecret";
  })
];
services.gnome.gnome-keyring.enable = true;
# Pour le runtime documentaire téléchargé par ChatGPT :
programs.nix-ld.enable = true;
```

Pour le thème :

```nix
services.displayManager.sddm.theme =
  "${pkgs.sddm-theme-hexa-retro}/share/sddm/themes/hexa_retro";
```

Claude Desktop/Cowork conserve ses besoins existants : accès KVM et environnement
FHS/bubblewrap. Le flake ne donne pas automatiquement de groupes à un utilisateur.

## NPU AMD XDNA 2 (`fastflowlm`, `lemonade-server`)

Pour un Ryzen AI à NPU XDNA 2 (Strix, Krackan, Gorgon). Le flake n'empaquette ni
le pilote noyau ni le firmware ; il ne déclare aucun service.

L'hôte doit fournir :

- noyau 7.0 ou plus avec le module `amdxdna` et le firmware NPU (1.1.0.0 ou plus),
  `/dev/accel/accel0` présent ;
- l'utilisateur dans les groupes `render` et `video` (accès à `/dev/accel`) ;
- une limite memlock illimitée pour cet utilisateur
  (`security.pam.loginLimits`, ou `LimitMEMLOCK=infinity` dans un service) ;
- de la place pour les modèles : `flm` les télécharge (réseau, Hugging Face) dans
  `~/.config/flm/models`, ou dans le dossier de `FLM_MODEL_PATH`.

Essai sans rien installer :

```bash
nix run github:likarum/nix-packages#fastflowlm -- validate
nix run github:likarum/nix-packages#fastflowlm -- run gemma3:1b
nix run github:likarum/nix-packages#lemonade-server -- --port 13305
```

`nix run` ... `lemond` expose l'API sur `http://127.0.0.1:13305` ; `lemonade --help`
liste les commandes du client. Le paquet `fastflowlm` est non libre : activer
`nixpkgs.config.allowUnfree = true` (ou un prédicat pour `fastflowlm`).

Le wrapper de `flm` fixe `FLM_XCLBIN_PATH`, `FLM_MODELINFO_PATH`,
`FLM_CONFIG_PATH` (paquet lui-même) et `FLM_DISABLE_UPDATE_CHECK=1`. Ces variables
restent surchargeables. `lemonade-server` ne contient ni ROCm, ni Vulkan, ni
génération d'images, ni application de bureau ; FFmpeg n'est pas fourni (entrée
vidéo/audio de `flm` non couverte). Une régression amont connue
(ROCm/FastFlowLM#655) fait échouer le chargement d'un modèle quand `--asr 1` et
`--embed 1` sont activés ensemble : n'en utiliser qu'un à la fois.

Adaptation NixOS : le wrapper de `lemond` pose `LEMONADE_DEFAULTS_PATH` (surchargeable)
vers une copie de `defaults.json` où seul `flm.prefer_system` vaut `true`. Sans
cela, Lemonade ignore le `flm` du `PATH` et tente de télécharger son propre FLM,
inutilisable sur NixOS. Le fichier amont n'est pas modifié.

Comportements de `lemond` à connaître :

- une balise UDP de découverte est active par défaut (`--no-broadcast` la coupe) ;
- un serveur WebSocket supplémentaire écoute sur le port 9000, en boucle locale ;
- avec `LEMONADE_API_KEY`, même `/api/v1/health` exige la clé.

Essai réel (Ryzen AI série 300, XDNA 2, noyau 7.3.1, NixOS 26.05) : `flm validate`
passe, un modèle de discussion et Whisper tournent sur le NPU, y compris à travers
Lemonade avec l'adaptation ci-dessus.

Limites : ces paquets sont construits et testés sans NPU (démarrage, aide, liste
des modèles, serveur sans modèle). `flm validate`, le chargement d'un modèle et
l'inférence ne sont validés que sur une machine équipée ; un build vert ne les
garantit pas. La mise à jour automatique les couvre : chaque version ouvre sa PR
et passe par le délai de 7 jours comme les autres paquets, sans essai sur NPU.
`lemonade-server` est plafonné à la 2026.44.1 (`max_version` dans
`scripts/update.py`) : les releases suivantes exigent glibc 2.43, absente de
NixOS 26.05. L'updater tient le pin et dit dans sa sortie quelle release attend ;
à relever quand nixpkgs fournira glibc 2.43.

## Remote Mac (`remotemac`)

Client du serveur Partage d'écran intégré à macOS, binaire `remotemac`. Rien à
installer sur le Mac, sauf l'utilitaire souris optionnel de l'amont, que ce
dépôt n'empaquette pas.

```bash
nix run github:likarum/nix-packages#remotemac
nix run github:likarum/nix-packages#remotemac -- -no-grab
```

À savoir côté hôte et côté Mac :

- le décodage HEVC matériel passe par VA-API (`hardware.graphics.enable`) ; sans
  lui, le décodage se fait en logiciel ;
- « Remember this Mac » range le mot de passe du compte macOS dans le Secret
  Service (`services.gnome.gnome-keyring.enable` ou KWallet) : tout programme de
  la session peut le relire ;
- tant que la fenêtre contrôle le Mac, elle retient les raccourcis du
  compositeur (Hyprland compris) : `Ctrl+Alt+Shift+F` pour le plein écran,
  `Ctrl+Alt+Shift+M` pour changer de mode, ou `-no-grab` au lancement ;
- un refus « account name or password was not accepted » avec le bon mot de
  passe vient d'un Mac en Gestion à distance où le compte n'a pas de droits :
  les lui donner, ou revenir au Partage d'écran simple.

Limites : le build lance les tests de l'amont et un démarrage sans affichage.
La connexion à un Mac, la vidéo, le son et le trousseau ne sont validés que par
un essai interactif.

## Comfy Desktop (`comfyui-desktop`)

AppImage officielle (ToDesktop), binaire `comfyui-desktop`. Au premier lancement,
l'application crée un environnement Python avec uv (PyTorch, ROCm pour AMD) dans
le répertoire utilisateur, hors du store : l'environnement FHS fournit les
bibliothèques usuelles des wheels manylinux (libstdc++, zlib, libGL, libdrm,
numactl, glib, Vulkan, git...). L'accès GPU relève de l'hôte (groupes `render` et
`video`, pilote amdgpu). Licence de la source : AGPL-3.0-or-later (ou licence
commerciale) ; le paquet n'est pas `unfree`.

L'auto-update d'Electron (electron-updater, fournisseur générique) n'a pas
d'interrupteur documenté : l'AppImage du store est en lecture seule, une mise à
jour in situ échoue sans dommage. La version suit le dépôt, via `scripts/update.py`.

## Mises à jour

- Tous les jours à 05:17 UTC : recherche de nouvelles versions pour chaque paquet
  épinglé. Le cron GitHub est indicatif et peut être retardé.
- Le lundi : mise à jour des deux inputs nixpkgs, qui mettent aussi à jour Claude
  Code et la base du thème.
- À la demande : Actions → Update → Run workflow, en saisissant un nom de paquet
  ou `all` (qui inclut les inputs). Un nom inconnu fait échouer le run au lieu de
  ne rien mettre à jour en silence.
- La matrice des deux workflows vient de `scripts/update.py --list` : un paquet
  ajouté à l'updater y entre sans toucher aux workflows.
- Un paquet dont la recette ne peut pas porter la dernière release a un plafond
  (`max_version`) : l'updater s'y arrête et signale la release retenue, au lieu
  de proposer une version qui ne tourne pas. Aujourd'hui : `lemonade-server`.
- Couverture vérifiée par les tests : toute recette de `pkgs/` doit être gérée par
  l'updater, ou figurer dans `UNMANAGED` (`scripts/update.py`) avec sa raison.
  Sinon `tests/test_update.py` échoue, et le build avec. Un nouveau paquet ne peut
  donc pas rester hors du cycle de mise à jour par oubli. Aujourd'hui hors
  updater : `claude-code-libsecret` et `sddm-theme-hexa-retro` (suivent les inputs
  nixpkgs) `luciole` et `remotemac` (l'amont ne publie aucune release ; le pin est un
  commit choisi à la main, CI amont verte).
- Une PR par version : la branche est `updates/<paquet>/<version>` (pour les
  inputs, les deux revs de lock abrégées). Une nouvelle version ouvre donc sa
  propre PR au lieu de réécrire celle de la précédente.
- Les versions et hashes sont les seuls changements automatiques des recettes.
  Un correctif qui ne s'applique plus doit être repris manuellement.
- Les builds et tests sont exécutés avant ouverture de la PR. Un échec conserve
  `main` intact et apparaît dans Actions ; aucun pin cassé n'est fusionné.

### Auto-merge après 7 jours

Tous les jours à 07:41 UTC, le workflow Auto-merge fusionne les PR de mise à
jour ouvertes depuis 7 jours ou plus. Le délai est l'âge de la PR ; il n'est
jamais remis à zéro par une version plus récente, qui attend son propre délai
dans sa propre PR. Les PR d'un même paquet sont traitées de la plus ancienne
version à la plus récente.

Avant chaque fusion, le job rejoue le pin sur le `main` courant — le diff
remplace un seul fichier généré, donc aucun conflit n'est possible et la PR
garde son identité, donc son délai — reconstruit avec `nix flake check`, puis
fusionne en squash et supprime la branche. Ce build est nécessaire : les PR
créées avec `GITHUB_TOKEN` ne déclenchent pas le workflow Check.

Ne sont jamais fusionnées automatiquement : un brouillon, une PR portant le
label `hold`, une PR ouverte par un humain ou hors de `updates/<paquet>/`, une
PR qui modifie autre chose que son fichier de pin, une PR dont le build échoue —
elle reçoit un commentaire, reste ouverte, et le run passe au rouge — et une PR
de source non signée sans verdict d'approbation de la revue agent.

Fermer une PR de mise à jour refuse cette version définitivement : l'updater ne
repropose jamais une version déjà fermée.

Essai à blanc, sans rien fusionner : Actions → Auto-merge → Run workflow, avec
`dry_run`.

### Revue agent des sources non signées

`scripts/update.py --trust` classe chaque pin selon ce qui garantit l'artefact :

| Niveau | Paquets | Ce qui garantit le hash |
|---|---|---|
| `signed` | `chatgpt-desktop` | index InRelease vérifié ici avec la clé relue du dépôt |
| `vendor-https` | `claude-desktop` | index HTTPS de l'éditeur, non signé |
| `nixpkgs` | `inputs` | une révision nixpkgs, relue par l'arbre nixpkgs |
| `unsigned` | `comfyui-desktop`, `coroslink`, `fastflowlm`, `lemonade-server` | rien d'autre que l'hôte qui a servi le fichier |

Pour le niveau `unsigned`, le délai de 7 jours et un build vert ne suffisent pas
à la fusion : le workflow Review doit avoir approuvé **ces octets-là**.

Son déroulé, après chaque run Update et à 06:23 UTC :

1. `scripts/artifact-report.py` télécharge l'artefact proposé et celui épinglé
   sur `main`, vérifie que les octets correspondent aux hashes, les dépaquette
   sans jamais rien exécuter, et écrit un rapport : fichiers ajoutés et retirés,
   bits exécutables, bibliothèques nouvellement liées, hôtes apparaissant dans
   les octets, scripts ajoutés ou modifiés, notes de release et commits amont.
2. Un agent (Claude Code en `-p`, sans aucun outil, sans MCP, un seul tour) lit
   ce rapport avec `scripts/review-prompt.md` et répond un JSON.
3. `scripts/review-verdict.py` valide cette réponse contre un vocabulaire fixe,
   la nettoie, et rend un commentaire portant un marqueur
   `<!-- agent-review package=… pin=<sha256 du manifest> verdict=… -->`.
4. Un job distinct, le seul à avoir les droits d'écriture sur la PR, poste le
   commentaire et pose `agent-approved` ou `agent-held`.

Le verdict est lié à l'empreinte du manifest, pas au commit : le pin rejoué par
l'Auto-merge garde donc sa revue, et un autre pin n'en hérite jamais.

Tout ce qui sort du cadre est une retenue, jamais une fusion : réponse illisible,
appel d'API en échec, approbation en confiance `low`, paquet non classé,
verdict absent. Le job qui lit les données amont n'a aucun droit d'écriture et
reçoit un token sans portée sur les PR ; l'agent n'a pas d'outil, donc rien à
détourner, et son texte est privé de `<!--` pour qu'il ne puisse pas forger le
marqueur que l'Auto-merge lit.

Ce que cette revue ne vaut pas : elle regarde ce que l'artefact change et ce que
l'amont en dit. Elle n'est pas une relecture humaine, ne lit pas le code natif, et
« approuvée » ne prouve pas l'absence de porte dérobée. Un `hold` posé à la main
l'emporte sur tout.

Ce qu'elle coûte : le secret de dépôt `ANTHROPIC_API_KEY` (Settings → Secrets and
variables → Actions), et le téléchargement de deux artefacts par release à
relire. Le CLI de l'agent est installé depuis npm à une version figée dans
`.github/workflows/review.yml`. Sans le secret, le workflow échoue et les PR de
sources non signées restent simplement ouvertes.

Relancer une revue : Actions → Review → Run workflow. Une PR déjà pourvue d'un
verdict pour son pin est sautée, donc un run de plus ne coûte rien.

Ce que l'auto-merge ne garantit pas : `nix flake check` construit et lance les
tests, il ne valide ni le login, ni le keyring, ni le NPU. Un pin fusionné
automatiquement n'a donc pas été essayé de façon interactive. Pour un paquet qui
doit l'être, poser le label `hold` sur sa PR et la fusionner à la main.

Commandes locales :

```bash
nix develop
python3 scripts/update.py --list
python3 scripts/update.py chatgpt-desktop --verify
python3 scripts/update.py claude-desktop --check
python3 scripts/update.py fastflowlm
python3 scripts/update.py lemonade-server
nix flake update nixpkgs nixpkgs-unstable
nix flake check --print-build-logs
```

Le token intégré `GITHUB_TOKEN` suffit : activer « Allow GitHub Actions to create
and approve pull requests » dans Settings → Actions → General. Il n'y a aucun
secret PAT à créer ; le seul secret du dépôt est `ANTHROPIC_API_KEY`, lu par le
seul job qui interroge l'agent. Les workflows de PR créées par ce token peuvent nécessiter
une approbation GitHub ; les tests du workflow Update sont donc exécutés avant
création de la PR, sans dépendre du déclenchement d'un second workflow.
Les Actions sont figées à des commits, et seuls les jobs Update et Auto-merge ont
les droits d'écriture nécessaires aux PR. Le checkout ne persiste pas les
credentials, sauf dans Auto-merge, qui doit pousser le pin rejoué sur la branche
de la PR avant de la fusionner.

Dans le dépôt NixOS, une fusion ici ne change rien au pin consommé :

```bash
nix flake update maison
nix build .#nixosConfigurations.archon.config.system.build.toplevel
# Sur la machine cible, après revue :
sudo nixos-rebuild test --flake .#archon
sudo nixos-rebuild switch --flake .#archon
```

Pour revenir à une recette précédente, restaurer le `flake.lock` antérieur du
consommateur et reconstruire. Cela ne restaure pas les données dans le home.

## Limites de confiance

- OpenAI : l'updater vérifie InRelease avec la clé locale et son empreinte fixée,
  puis la taille et le SHA256 de l'index Packages. Nix vérifie le `.deb` au build.
  La clé initiale provient du packaging tiers documenté dans `PROVENANCE.md` :
  sa racine de confiance reste le bootstrap TLS initial, pas une preuve indépendante.
- Anthropic : index officiel HTTPS, SHA256 fourni par l'index et vérifié par Nix.
  Aucune vérification PGP n'est revendiquée pour cette source.
- CorosLink : téléchargement de l'AppImage officielle du projet tiers et calcul
  du SHA256 ; comparaison au digest GitHub si présent. Aucun build depuis les
  sources ni signature éditeur n'est revendiqué. Le lanceur conserve les flags
  existants, dont `--no-sandbox` : extraire la recette ne renforce pas son isolation.
- Les downgrades et les changements de hash/URL d'une version existante sont
  refusés par l'updater. Les mises à jour ne relisent pas automatiquement les
  modifications du code propriétaire embarqué.
- ChatGPT télécharge un runtime documentaire dans `~/.cache/codex-runtimes`, hors
  du store et du verrouillage Nix. Il partage `~/.codex` avec Codex CLI.
- NixOS n'est pas officiellement supporté par ChatGPT Linux. Les deux correctifs
  JavaScript sont locaux, attribués et testés ; ils n'ont pas pour but de modifier
  les politiques d'autorisation de l'agent.
- Aucun cache binaire de ce dépôt n'est publié : cela évite également de
  redistribuer les applications propriétaires.
- FastFlowLM et Lemonade : archives et `.deb` des releases GitHub officielles,
  hash SHA256 fixé et vérifié par Nix ; aucune signature éditeur n'est
  revendiquée. `autoPatchelf` modifie les binaires dans le store du consommateur.
- La revue agent des sources non signées est une inspection de ce que l'artefact
  change, pas une preuve : elle dépend d'un modèle, d'un rapport tronqué au-delà
  de ses plafonds, et de données amont qu'elle lit comme indices. Elle réduit la
  surface d'une fusion automatique, elle ne la supprime pas.

## Licences et provenance

Le code original de packaging est MIT, sauf le thème QML GPL-3.0 indiqué dans
ses métadonnées. Les parties reprises conservent leurs licences et attributions
(`licenses/`, `PROVENANCE.md`). Les applications et ressources empaquetées restent
sous leurs propres licences ; la licence de ce dépôt ne les relicencie pas.
