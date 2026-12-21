# Heart of Gaïa

Jeu de rythme type RPG, PC, 3e personne (TPS), coop en ligne. Trois héros « esprits sylvestres » :
Gardien, Archer, Barde. Moteur : Godot 4.8 stable (GDScript).

## Prérequis

- Godot 4.8 stable (édition standard), variable d'environnement `GODOT` pointant vers `godot_console.exe`
- Python 3.12+ avec `gdtoolkit==4.*` (`gdformat`, `gdlint`)
- Git + Git LFS

## Prototype jouable

Lancer le jeu (`F5` dans l'éditeur) : menu principal (Créer / Rejoindre une salle, Paramètres, Quitter) sur le décor du village en plein jour, puis le choix du héros, puis le village (plaza, maisons, estrade des tambours, palissade ; forêt dense infranchissable autour).
La forêt de ronces reste jouable via `scenes/world/forest.tscn` (clairière de
départ avec cercle de pierres, sentier pavé vers l'Arbre-gardien au nord, rochers à escalader à
l'est, bosquet mort à l'ouest ; murs invisibles à 78 m du centre).

Menu principal (`scenes/ui/main_menu.tscn`) : caméra qui oscille lentement au-dessus de la plaza, la forêt
visible par-dessus la palissade. Créer une salle ouvre une salle (nom au choix) sur le serveur de jeu, Rejoindre
entre dans une salle existante par son nom.
Choix du héros (`scenes/ui/hero_select.tscn`) : les trois héros se tiennent sur la plaza, bien éclairés.
Survoler un héros (souris, ou flèches gauche / droite) ajoute un faisceau de lumière par le dessus, des
poussières et son nom ; clic ou Entrée pour le choisir, Échap pour revenir au menu principal.
Le décor des deux menus est `scripts/ui/menu_backdrop.gd` (le village sans joueur, éclairage renforcé).
Caméra par-dessus l'épaule : le héros est à gauche de l'écran, le viseur au centre.

- ZQSD / WASD : se déplacer (relatif à la caméra) · Maj : courir · Espace : sauter · K : dash
- Clic droit (maintenu) : viser (viseur, caméra rapprochée, le héros fait face à la visée, pas de course)
- Clic gauche : action du héros
  - Archer : en visée, tire la flèche puis en encoche une autre. Sans visée, pas de flèche en main.
    La flèche part de l'arc vers le point sous le viseur (légère courbe, compensée pour arriver
    pile sur la cible) et se plante dans le décor, où elle reste 30 s.
  - Gardien : parade, tout le corps campé derrière le bouclier, de durée fixe (on ne peut pas la
    tenir) ; il est presque immobile pendant la parade.
  - Barde : un coup de baguette sur le tambour.
- J : action (animation Action) · H : réaction (animation Hit, pour tester)
- En l'air : les touches de déplacement dirigent le saut (air strafe, façon Counter-Strike : on
  garde son élan, et straffer en tournant la caméra courbe la trajectoire) ; le héros regarde où
  regarde la caméra.
- Double saut : Espace en l'air (une fois par saut), en prenant appui sur un fin cercle d'air
  blanc qui se forme sous les pieds. Une touche de déplacement maintenue réoriente l'élan.
  - Archer : salto avant groupé.
  - Gardien : bond vers l'avant, plus long que haut, sans rotation ; de discrets traits de vitesse
    défilent autour de lui jusqu'à l'atterrissage.
  - Barde : un tour sur lui-même, plus haut que l'archer, avec des traînées de vitesse.
- Escaliers : on monte automatiquement les marches jusqu'à 0,55 m en marchant dedans.
- Souris : orbiter la caméra · molette : zoomer / dézoomer · Échap : libérer la souris · clic : la recapturer
- M : retour au menu de choix

À venir : en visée, Maj verrouille la cible sous le viseur (Gardien, Barde). Les flèches ne font
pas encore de dégâts.

## Lanceur (Windows)

Les joueurs installent le jeu avec `heart_of_gaia-launcher.exe` (https://gaia.maagosti.fr/heart_of_gaia-launcher.exe) :
il liste les versions publiées, montre leurs nouveautés, télécharge et lance celle choisie, et se met à jour tout seul.
Tout est rangé dans `%APPDATA%\.heart_of_gaia` (versions installées, réglages du jeu). Seule la version exacte
du serveur peut le rejoindre. Chaque tag `vX.Y.Z` poussé sur `master` est publié automatiquement (voir `CLAUDE.md`).

## Vérifications

```powershell
powershell -ExecutionPolicy Bypass -File ci/check.ps1
```

Linux / CI : `bash ci/check.sh`

## Animations

Les GLB fournissent Idle, Walk, Action et Hit. Les autres (course, saut — impulsion, descente
bras qui redescendent, chute longue au-delà d'une seconde, réception, salto de l'archer et
tour sur lui-même du barde au double saut —, visée et tir de l'archer, parade, coup de tambour) sont écrites en code dans `scripts/tools/build_hero_animations.gd` (poses en IK :
l'encoche tombe sur la corde, la baguette sur la peau du tambour) et enregistrées dans
`assets/animations/<héros>.tres`. Après une modification des poses :

```powershell
godot --headless --path . -s res://scripts/tools/build_hero_animations.gd
```

Ce script écrase les `.tres` : ne pas les retoucher dans l'éditeur.

## Structure

- `assets/characters/` : GLB des héros (Git LFS). Le script `scripts/tools/hero_post_import.gd` règle les boucles d'animation, les portées LOD et des matériaux modifiables à l'import ; pour l'archer, il ajoute un os `bowstring` (corde tendue) et cache la flèche modélisée dans la main.
- `assets/animations/` : animations générées (une bibliothèque par héros).
- `scenes/characters/` : une scène par héros (instance du GLB, rotation de 180° pour faire face à -Z, convention Godot) et le joueur (contrôleur TPS, viseur).
- `scripts/characters/` : `hero_visual.gd` (AnimationTree : locomotion, visée et gestes sur le haut du corps) et un script par héros.
- `scripts/vfx/` et `assets/shaders/` : effets visuels (cercle d'air du double saut, traînées du tour du
  barde, traits de vitesse du bond du gardien).
- `scripts/combat/` : projectiles (flèche de l'archer).
- `assets/world/` : kit de décor « Forêt de ronces » (69 GLB dont 30 de village, `manifest.json`, guide `KIT_DECOR.md`).
  Le script `scripts/tools/world_post_import.gd` règle à l'import les portées LOD (d'après le
  manifest), les matériaux partagés de `assets/world/materials/` (écorce, feuillage et tissu
  ondulent au vent : `assets/shaders/vegetation_wind.gdshader`) et coupe l'ombre des végétaux au sol.
- `scenes/world/forest.tscn` : niveau de test. Les repères (cercle de pierres, Arbre-gardien,
  rochers…) sont placés à la main sous `Landmarks` ; le reste est semé au chargement par
  `scripts/world/forest_scatter.gd` (arbres et props avec collisions, végétation au sol en
  MultiMesh, dalles le long du `Trail`). Même graine, même forêt ; les clairières, la graine et la
  densité se règlent sur le nœud `ForestScatter` (bouton « Régénérer la forêt » dans l'inspecteur).
- `scenes/world/village.tscn` : le village de départ, d'où partiront les runs (lancé depuis le menu). Grand plaza autour du feu de camp, estrade des tambours, maisons, atelier, coin tir à l'arc ; palissade haute fermant tout le cercle (rayon 40 m) avec la porte des runs au nord, un mur invisible de 20 m longeant chaque pièce de palissade (on ne peut pas sauter par-dessus), forêt dense tout autour. Pièces placées par `scripts/world/village_layout.gd` (tableau `PIECES`). Feu et lanternes : `scripts/vfx/campfire.gd`.
- Sol : `assets/shaders/ground.gdshader` (textures ambientCG CC0 dans `assets/textures/ground/`, 3 niveaux de qualité selon le réglage du terrain : herbe seule, herbe + normales + anti-répétition + terre battue, puis mousse/litière et détail fin) et `scripts/world/grass_field.gd` (brins d'herbe qui suivent la caméra, ondulent au vent et s'écartent du héros ; 5 600 à 36 000 touffes selon la qualité).
- `scenes/world/playground.tscn` : ancienne aire de jeu à cubes, gardée pour les tests de
  déplacement et de flèches.
- `scenes/world/test_grove.tscn` : scène de test (sol, lumière, brouillard, trois héros, caméra libre).
- `scripts/core/` : autoloads `Settings` (réglages graphiques et volumes, sauvegardés dans `user://settings.cfg`), `Audio` (effets sonores), `Conductor` (tambour de fond à 65 BPM, horloge musicale) et `Game` (état de jeu).
- `scripts/audio/sound_files.gd` : les sons enregistrés (`assets/audio/*.mp3`, avec le point de départ et le gain de chaque fichier, mesurés par `scripts/tools/measure_audio.py`) ; `scripts/audio/sound_bank.gd` : sons synthétisés par code, utilisés pour les noms sans fichier (`drum_soft`, boucle de tambour). `scripts/ui/pause_menu.gd` : menu Échap ; `scripts/ui/settings_panel.gd` : réglages partagés avec le menu principal (ombres, qualité du terrain et des héros, distance du LOD, volumes).
- `tests/run_tests.gd` : tests headless des héros et de leurs actions.
- `ci/` : scripts de vérification et d'export.

## Conventions

- GDScript typé, un script par responsabilité, signaux plutôt que références croisées.
- Pas de logique de rythme sur un compteur de frames : l'horloge musicale se lit sur la position audio compensée de la latence.
- Commentaires et noms en anglais ; messages à l'utilisateur en français.

À l'import (`scripts/tools/hero_post_import.gd`), les racines, épines et feuilles qui pendent sous
les pieds des modèles sont retirées (morceaux détachés près du sol, accrochés à un seul os de jambe) ;
les orteils en écorce restent.

## Village vivant et PNJ

- **Habitants** (`assets/npcs/`, `scripts/npcs/`) : villageois, anciens et enfants se baladent dans le village (navmesh cuit au lancement), discutent par paires, regardent le héros de près ; les enfants lui font coucou aléatoirement.
- **4 bâtiments spéciaux** (Taverne, Cabane du mage, Cabane de l'alchimiste, Forge) avec leur PNJ : s'approcher et appuyer sur **E** ouvre le dialogue (les améliorations arriveront plus tard).
- **Ambiance** : `assets/world/forest_environment.tres` (ciel sombre, brouillard et brouillard volumétrique) partagé par `village.tscn` et `forest.tscn`.
- Import : les GLB de `assets/npcs/` utilisent `scripts/tools/npc_post_import.gd`, ceux de `assets/world/` `world_post_import.gd`.

## Multijoueur

Un serveur dédié relaie les salles (3 joueurs au plus chacune) ; chaque joueur déplace son propre héros et
envoie son état (20 fois par seconde) et ses actions (double saut, coup, flèche…) aux autres de la salle.
Le serveur ne simule rien. Code : `scripts/net/` (`net.gd` est l'autoload `Net`, `remote_player.gd` la
marionnette d'un autre joueur).

- Créer une salle (le nom doit être libre) ; Rejoindre une salle = cliquer une salle dans la liste des salles ouvertes (
  la liste se rafraîchit seule). Le choix du héros montre qui a pris quoi : un héros ne peut être pris que par un joueur, les héros
  pris restent grisés avec le nom de leur joueur. Choisir son héros mène au village, où l'on attend les autres : il faut au moins 2 joueurs, un Gardien et un Archer (un bandeau liste les héros manquants).
- Serveur (PC ou Ubuntu, Godot 4.8 + le dépôt avec Git LFS, une fois `godot --headless --import` fait) :
  `godot --headless --path . -s res://scripts/net/server_main.gd -- --port 7777`, port UDP 7777 à ouvrir.
  Sur la box Ubuntu, le lancer par un service systemd pour qu'il redémarre seul.
- Le jeu se connecte toujours à `gaia.maagosti.fr` (aucune adresse à saisir). Pour viser un autre serveur (test local) :
  `godot --path . -- --server 127.0.0.1[:port]`.
- Essai sans interface : `tests/net_client.gd` (bot qui crée / rejoint une salle, prend un héros, envoie des états).
- Pas encore répliqués : les sons des autres joueurs, les dégâts. Le menu pause ne met pas les autres en pause
  mais le joueur qui l'ouvre est figé (le jeu est mis en pause chez lui).
