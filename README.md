# Heart of Gaïa

Jeu de rythme type RPG, PC, 3e personne (TPS), coop en ligne. Trois héros « esprits sylvestres » :
Gardien, Archer, Barde. Moteur : Godot 4.8 stable (GDScript).

## Prérequis

- Godot 4.8 stable (édition standard), variable d'environnement `GODOT` pointant vers `godot_console.exe`
- Python 3.12+ avec `gdtoolkit==4.*` (`gdformat`, `gdlint`)
- Git + Git LFS

## Prototype jouable

Lancer le jeu (`F5` dans l'éditeur) : menu de choix du héros, puis aire de jeu avec des cubes.

Menu : les trois héros attendent dans l'ombre (seule leur silhouette accroche une lumière froide
venue de derrière). Survoler un héros (souris, ou flèches gauche / droite) l'éclaire par le dessus
(faisceau, poussières, flaque de lumière au sol) et fait apparaître son nom ; clic ou Entrée pour
le choisir.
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
- `scenes/world/test_grove.tscn` : scène de test (sol, lumière, brouillard, trois héros, caméra libre).
- `scripts/core/` : autoloads `Conductor` (horloge musicale, à venir) et `Game` (état de jeu).
- `tests/run_tests.gd` : tests headless des héros et de leurs actions.
- `ci/` : scripts de vérification et d'export.

## Conventions

- GDScript typé, un script par responsabilité, signaux plutôt que références croisées.
- Pas de logique de rythme sur un compteur de frames : l'horloge musicale se lit sur la position audio compensée de la latence.
- Commentaires et noms en anglais ; messages à l'utilisateur en français.

À l'import (`scripts/tools/hero_post_import.gd`), les racines, épines et feuilles qui pendent sous
les pieds des modèles sont retirées (morceaux détachés près du sol, accrochés à un seul os de jambe) ;
les orteils en écorce restent.
