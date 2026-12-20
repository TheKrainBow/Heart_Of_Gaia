# Heart of Gaïa

Jeu de rythme type RPG, PC, 3e personne, coop en ligne. Trois héros « esprits sylvestres » :
Gardien (bouclier), Archer, Tambour. Moteur : Godot 4.8 stable (GDScript).

## Prérequis

- Godot 4.8 stable (édition standard), variable d'environnement `GODOT` pointant vers `godot_console.exe`
- Python 3.12+ avec `gdtoolkit==4.*` (`gdformat`, `gdlint`)
- Git + Git LFS

## Prototype jouable

Lancer le jeu (`F5` dans l'éditeur) : menu de choix du héros, puis aire de jeu avec des cubes.

- ZQSD / WASD : se déplacer (relatif à la caméra) · Espace : sauter · K : dash
- J : action (animation Action) · H : réaction (animation Hit, pour tester)
- Souris : orbiter la caméra · Échap : libérer la souris · clic gauche : la recapturer
- M : retour au menu de choix

## Vérifications

```powershell
powershell -ExecutionPolicy Bypass -File ci/check.ps1
```

Linux / CI : `bash ci/check.sh`

## Structure

- `assets/characters/` : GLB des héros (Git LFS). Le script `scripts/tools/hero_post_import.gd` règle les boucles d'animation, les portées LOD et des matériaux modifiables à l'import.
- `scenes/characters/` : une scène par héros (instance du GLB, rotation de 180° pour faire face à -Z, convention Godot).
- `scenes/world/test_grove.tscn` : scène de test (sol, lumière, brouillard, trois héros, caméra libre).
- `scripts/core/` : autoloads `Conductor` (horloge musicale, à venir) et `Game` (état de jeu).
- `tests/run_tests.gd` : tests headless des scènes de héros.
- `ci/` : scripts de vérification et d'export.

## Conventions

- GDScript typé, un script par responsabilité, signaux plutôt que références croisées.
- Pas de logique de rythme sur un compteur de frames : l'horloge musicale se lit sur la position audio compensée de la latence.
- Commentaires et noms en anglais ; messages à l'utilisateur en français.
