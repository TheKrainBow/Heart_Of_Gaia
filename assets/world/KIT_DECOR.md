# Kit de décor « Forêt de ronces » — guide d'intégration Godot 4

69 assets GLB (39 de forêt + 30 de village), même thème que les trois esprits sylvestres. Voir `manifest.json` pour les triangles, tailles et distances de LOD de chaque asset.

## Conventions
- Y vers le haut, 1 unité = 1 m, chaque objet repose sur y = 0.
- Chaque GLB contient trois nœuds `<id>_LOD0`, `<id>_LOD1`, `<id>_LOD2`, superposés, et des collisions nommées `<id>_ColN-convcolonly`.
- Cinq matériaux partagés : `Ecorce_ronces`, `Tissu`, `Feuillage`, `Pierre`, et `Braise` (flammes, non éclairé). Base blanche, la couleur vient des vertex colors. Pas de texture.
- **Canal alpha des vertex colors (COLOR_0) = poids de vent** : 0 à la base, 1 aux extrémités, toujours 0 pour la pierre.

## 1. Import
1. Copier `out/world/*.glb` dans `res://assets/world/`.
2. Dans l'import (onglet Import), laisser « Import as Scene ». Les nœuds `-convcolonly` deviennent automatiquement des `CollisionShape3D` convexes dans un `StaticBody3D`.
3. Extraire les 4 matériaux une seule fois (Advanced Import Settings → Materials → Save to file) dans `res://assets/world/materials/`, puis réutiliser ces `.tres` pour tous les assets.

## 2. Matériaux
- Mettre « Vertex Color → Use as Albedo » sur les 4 matériaux, culling désactivé (double face) pour `Feuillage` et `Tissu`.
- `Pierre` : un shader triplanar donne un meilleur rendu que les UV (il n'y en a pas de tuilables). Ajouter une texture de roche + mousse en haut (`NORMAL.y`) si besoin.
- Les feuilles sont des quads : utiliser « Alpha Scissor » si vous ajoutez une texture de feuille.

## 3. Vent (shader)
```glsl
shader_type spatial;
render_mode cull_disabled;
uniform float wind_strength = 0.08;
uniform float wind_speed = 1.2;
void vertex() {
    float w = COLOR.a;
    vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    float t = TIME * wind_speed;
    VERTEX.x += sin(t + wp.x * 0.6 + wp.z * 0.4) * wind_strength * w;
    VERTEX.z += cos(t * 0.8 + wp.z * 0.5) * wind_strength * w;
}
void fragment() { ALBEDO = COLOR.rgb; ROUGHNESS = 0.9; }
```
Appliquer sur `Ecorce_ronces`, `Feuillage` et `Tissu` (les poids sont déjà dosés par matériau).

## 4. LOD
Le plus simple : à l'import, supprimer les nœuds LOD inutiles ou utiliser la visibilité par distance sur chaque nœud `_LODn` (`visibility_range_begin` / `visibility_range_end`, avec `visibility_range_fade_mode = Self`). Distances conseillées dans `manifest.json` → `lod_distances_m` (`[LOD0→LOD1, LOD1→LOD2]`).
Fond de scène : au-delà de ~80 m, remplacer par des impostors ou cacher.

## 5. Dispersion (MultiMesh)
Pour les touffes, mousses, brindilles et rochers S/M, utiliser un `MultiMeshInstance3D` par asset et par zone (chunks de ~64 m) plutôt que des milliers de nœuds. Les arbres : instances normales ou MultiMesh avec `visibility_range`.
Variation : rotation Y aléatoire, échelle uniforme 0,85–1,2.

## 6. Ombres
Arbres et rochers : projettent des ombres. Désactiver l'ombre pour `Tapis_Feuilles`, `Mousse_Monticule`, `Touffe_*`, `Brindilles`.

## 7. Points de vigilance
- Collisions non testées dans Godot (boîtes, cylindres, enveloppes convexes) : vérifier le premier import.
- `Arbre_Gardien` (~62 k triangles au LOD0) est un monument unique, à ne pas répéter.
- Si une collision gêne le joueur (branches basses), supprimer le nœud correspondant dans l'import.

## 8. Kit village (catégorie « Village »)
- **Orientation** : les bâtiments ont leur porte sur la face +Z. Pour tourner une cabane vers le feu, orienter son axe Z local vers lui.
- **Matériau `Braise`** : sans éclairage (unlit), couleurs dans les sommets. `Feu_Camp` n'a plus de flammes (à faire en particules `GPUParticles3D`, émetteur à ~0,15 m au centre) ; il garde ses braises. `Lanterne_Poteau` garde sa petite flamme. Le matériau n'émet pas de lumière : ajouter une `OmniLight3D` orange (portée ~8 m, énergie ~2, avec un léger scintillement par script) sur `Feu_Camp` et `Lanterne_Poteau`. Le canal alpha de vent fait onduler les flammes : appliquer le shader de vent de la section 3 avec `wind_strength` ~0,05.
- **Chaume** : les toits sont faits de quads feuille (`Feuillage`) sur une sous-couche ; au LOD2 il ne reste que la sous-couche.
- **Collisions** : `Cabane_Ronde` (anneau avec porte ouverte) et `Maison_Commune` (murs, porte à gauche de la façade) sont franchissables. Les autres bâtiments ont une collision pleine. `Estrade_Rythme` est une surface praticable de 0,38 m de haut.
- **Assemblage** : `Trepied_Marmite` se pose sur `Feu_Camp` (même origine). `Palissade_3m` se juxtapose tous les 3,1 m ; `Palissade_Porte` fait 4,5 m de large pour une ouverture de 3,4 m.
- **Budget** : `Cabane_Perchee`, `Maison_Commune`, `Palissade_Porte` dépassent 12 000 triangles au LOD0 ; utiliser les LOD de `manifest.json` et ne pas les instancier en nombre.

## 9. Bâtiments & métiers (catégorie « Bâtiments & métiers »)
Tous les bâtiments ont leur porte sur la face +Z, comme les cabanes du village.

| Asset | Contenu | Triangles LOD0 / 1 / 2 | Emprise L × P × H |
|---|---|---|---|
| `Taverne` | Taverne (bâtiment  intérieur accessible) | 20 857 / 7 516 / 2 746 | 8.34 × 7.38 × 4.89 m |
| `Taverne_Table` | Table de taverne | 886 / 600 / 466 | 1.8 × 0.89 × 0.97 m |
| `Taverne_Chaise` | Chaise de taverne | 566 / 357 / 216 | 0.5 × 0.55 × 1 m |
| `Taverne_Tabouret` | Tabouret de taverne | 506 / 256 / 184 | 0.47 × 0.47 × 0.65 m |
| `Taverne_Comptoir` | Comptoir de taverne (3 4 m) avec étagères | 9 504 / 5 069 / 2 008 | 3.6 × 1.74 × 2.31 m |
| `Taverne_Enseigne` | Enseigne sur poteau | 1 484 / 609 / 242 | 1.43 × 0.4 × 2.71 m |
| `Cabane_Mage` | Cabane du mage (bibliothèque de savant) | 16 130 / 7 051 / 2 587 | 6.03 × 5.34 × 5.09 m |
| `Cabane_Alchimiste` | Cabane de l’alchimiste (chaudron  potions) | 21 300 / 9 449 / 4 862 | 5.87 × 5.2 × 5.01 m |
| `Forge` | Forge ouverte du forgeron | 14 166 / 6 183 / 3 108 | 6.91 × 6.28 × 5.41 m |
| `Bibliotheque` | Bibliothèque haute | 3 932 / 2 148 / 426 | 2.88 × 1.14 × 2.45 m |
| `Bureau_Savant` | Bureau de savant | 728 / 608 / 452 | 1.63 × 0.79 × 1.22 m |
| `Pile_Livres` | Piles de livres | 180 / 180 / 180 | 1.23 × 0.87 × 0.35 m |
| `Telescope` | Télescope sur trépied | 472 / 297 / 176 | 1.02 × 1.09 × 2.04 m |
| `Chaudron` | Chaudron d’alchimiste sur braises | 1 444 / 1 206 / 790 | 1.24 × 1.1 × 1.35 m |
| `Table_Alchimie` | Table d’alchimie (alambic  fioles) | 1 904 / 1 294 / 1 066 | 1.81 × 0.9 × 1.2 m |
| `Etagere_Potions` | Étagère à potions | 6 348 / 3 288 / 1 632 | 1.6 × 0.32 × 1.7 m |
| `Enclume` | Enclume sur billot | 620 / 246 / 166 | 1.11 × 0.72 × 1.18 m |
| `Soufflet` | Soufflet de forge | 262 / 177 / 144 | 0.48 × 1.15 × 1.22 m |

- **Matériau `Braise`** (non éclairé) : fenêtres de la taverne, orbes bleus du mage, fioles et potions de l'alchimiste, braises de la forge et de l'enclume, flaque du chaudron. Rien n'éclaire autour : ajouter des `OmniLight3D` (orange pour taverne/forge, bleue pour le mage, verte pour l'alchimiste) et, si le rendu le permet, un bloom léger.
- **Intérieurs accessibles** : `Taverne` (6,8 × 4,8 m), `Cabane_Mage` (3,8 × 3,2 m) et `Cabane_Alchimiste` (3,4 × 3,0 m) ont des murs à collision avec une porte ouverte. Poser le mobilier à l'intérieur : `Taverne_Comptoir` (adossé au mur du fond), `Taverne_Table`, `Taverne_Chaise`, `Taverne_Tabouret` ; `Bibliotheque`, `Bureau_Savant`, `Pile_Livres` pour le mage ; `Table_Alchimie`, `Etagere_Potions`, `Chaudron` pour l'alchimiste. L'intérieur des murs est sombre et sans éclairage propre : prévoir une lumière.
- **Forge** : abri ouvert (pas de murs à l'avant). Contient foyer en pierre avec braises, soufflet, enclume sur billot, bac de trempe, outils, épées et meule. `Enclume` et `Soufflet` existent aussi seuls pour d'autres ateliers.
- **Cheminées** : les trois bâtiments à cheminée (taverne, mage, alchimiste) et la forge ont un conduit de pierre ; fumée à faire en `GPUParticles3D` au sommet.
- **Budget** : `Taverne`, `Cabane_Alchimiste` et `Forge` dépassent 14 000 triangles au LOD0 ; une seule instance de chacun suffit.
- Collisions non testées dans Godot (boîtes ; le chaudron et les meubles ont une boîte ou un cylindre).

## Lumières à lucioles (catégorie `lumieres`, 11 modèles)

Mobilier lumineux d'intérieur : cages de ronces, bocaux, orbes magiques. Aucune fleur.

| Fichier | Usage | Origine |
|---|---|---|
| Lumiere_Applique_Cage, Lumiere_Mur_Bocal | mur | point de fixation ; plaque contre z = 0, la lampe sort vers +Z |
| Lumiere_Guirlande_Lianes | mur (1,5 m) | milieu, à hauteur des crochets |
| Lumiere_Lustre | plafond | crochet ; l'objet pend vers −Y |
| Lumiere_Poteau_Arc, Lumiere_Poteau_Totem | sol (≈2 m) | pied, y = 0 (collision cylindre fournie) |
| Lumiere_Bocal_Table, _Lanterne_Table, _Orbe_Table, _Branche_Table | table | base, y = 0 |
| Lumiere_Nuee (24), Lumiere_Nuee_Grande (64) | libre, animées | sol ; la nuée flotte autour de 0,55 m (petite) / 0,7 m (grande) |

**Lucioles et perles de lumière** : meshes `_fire`, matériau `Braise` (non éclairé). Dans Godot, activez l'émission/bloom (WorldEnvironment → Glow) ; pour les faire pulser, animez `emission_energy_multiplier` ou la couleur du matériau, comme pour le chevalier.

**Nœuds de lumière** : chaque GLB contient des nœuds vides `<id>_Light0…` avec `extras.light = { color, energy, range }`. À l'import, créez un `OmniLight3D` sur chacun (`light_color`, `light_energy`, `omni_range`). Pensez à limiter le nombre d'OmniLight3D actives par pièce (~8) et à désactiver leurs ombres.

### Nuées animées (`Lumiere_Nuee`, `Lumiere_Nuee_Grande`)

- Une luciole = un nœud `Luciole_00…` (meshes `_fire` + `_corps`), animé par le clip **`Vol`** (position + échelle, 30 images/s) : 8 s pour la petite nuée, 12 s pour la grande.
- **Boucle parfaite** : toutes les fréquences sont des multiples entiers de 1/durée et la dernière image est identique à la première. Dans Godot, mettez l'animation en *Loop Mode = Linear* (ou activez-la à l'import) ; ne choisissez pas *Ping-pong*.
- **Boucle propre à chaque luciole** : chacune a sa trajectoire (trois oscillations par axe, fondamentale de 1×, 2× ou 3×, donc un cycle de 8, 4 ou 2,7 s) et son rythme de clignotement (pulsation d'échelle).
- **Nuée groupée** : l'amplitude de chaque trajectoire est bornée, et un léger balancement commun déplace toute la nuée. Vitesse de pointe ≈ 1,6 m/s (petite) et 4 m/s (grande).
- Pas de LOD (24 / 64 nœuds de 40 triangles). Pour varier, instanciez la même scène avec un décalage de départ aléatoire (`AnimationPlayer.seek`) et une rotation Y différente.
- Les lucioles des cages et des bocaux restent statiques (maillage fusionné) : pour elles, faites boucler une `Lumiere_Nuee` réduite à l'intérieur ou demandez-moi des variantes animées.
