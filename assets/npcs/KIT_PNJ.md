# Habitants ronces : guide d'import (Godot 4)

10 PNJ riggés, un fichier GLB par habitant, même langage visuel que les héros (lianes, épines, tissu en lambeaux, sans fleurs).

| Fichier | Rôle | Triangles LOD0 / 1 / 2 | Hauteur | Clip `Action` |
|---|---|---|---|---|
| `Habitant_Forgeron.glb` | Forgeron (homme  marteau et tenailles) | 17 752 / 5 915 / 1 902 | 2.06 m | hammer |
| `Habitant_Mage.glb` | Mage (robe  chapeau pointu  bâton et grimoire) | 20 628 / 7 109 / 2 384 | 2.62 m | staff |
| `Habitant_Tavernier.glb` | Tavernier (corpulent  tablier  chope) | 21 080 / 6 973 / 2 148 | 1.9 m | mug |
| `Habitant_Alchimiste.glb` | Alchimiste (femme  lunettes  bandoulière de fioles) | 18 756 / 6 937 / 2 556 | 1.95 m | flask |
| `Habitant_Homme_Villageois.glb` | Villageois (homme  chapeau de paille  sac) | 18 042 / 6 283 / 2 098 | 2.02 m | wave |
| `Habitant_Homme_Ancien.glb` | Ancien (homme  longue barbe  canne) | 17 992 / 6 181 / 1 960 | 1.88 m | cane |
| `Habitant_Femme_Villageoise.glb` | Villageoise (femme  robe  foulard  panier) | 18 038 / 6 293 / 2 048 | 1.9 m | wave |
| `Habitant_Femme_Ancienne.glb` | Ancienne (femme  châle  canne) | 17 636 / 6 129 / 1 966 | 1.76 m | cane |
| `Habitant_Enfant_Garcon.glb` | Enfant (garçon  bonnet  épée en bois) | 16 172 / 5 533 / 1 700 | 1.38 m | play |
| `Habitant_Enfant_Fille.glb` | Enfant (fille  couettes  poupée) | 16 824 / 5 903 / 1 942 | 1.25 m | hop |

## Contenu de chaque GLB
- Trois groupes `<Nom>_LOD0`, `_LOD1`, `_LOD2` (SkinnedMesh), un seul squelette partagé.
- Matériaux : `Ecorce_ronces`, `Tissu`, `Feuillage` (couleurs dans les sommets, base blanche) et `Lueur` (non éclairé : orbe du mage, fioles, lunettes, tenailles chauffées). Prévoir une émission ou un bloom pour `Lueur`.
- Clips : `Idle` (2 s), `Walk` (1 s), `Talk` (2,4 s, gestes de conversation), `Action` (propre au rôle), `Hit` (0,6 s).
  - Forgeron : coup de marteau · Mage : incantation avec le bâton · Tavernier : lève la chope · Alchimiste : agite une fiole · Villageois/villageoise : salut de la main · Anciens : regard autour de soi · Enfants : jeu (épée en bois) et sautillements.
- Squelette : même hiérarchie que les héros (`root`, `hips`, `spine`, `chest`, `neck`, `head`, bras et jambes `_L`/`_R`), mise à l'échelle par PNJ. Os d'accessoires parentés aux mains : `hammer`, `tongs`, `staff`, `book`, `mug`, `flask_R`, `flask_L`, `cane`, `basket`, `toy`, `doll`.

## Import
1. Importer le GLB ; Godot crée la scène avec `Skeleton3D` et l'`AnimationPlayer`.
2. Dans l'import, marquer `Idle` et `Walk` en boucle (`loop_mode = Linear`). Les autres clips sont ponctuels (`Talk` peut boucler).
3. LOD : activer la visibilité par distance sur chaque nœud `_LODn` (`visibility_range_begin/end`, fondu `Self`). Distances conseillées : LOD0 jusqu'à 12 m, LOD1 jusqu'à 30 m, LOD2 au-delà. Au-delà de 60 m, masquer les PNJ.
4. Orientation : le PNJ regarde vers +Z. Origine au sol, entre les pieds.
5. Collision : prévoir une `CapsuleShape3D` (rayon 0,3 m ; hauteur 1,8 m pour un adulte, 1,2 m pour un enfant) sur un `CharacterBody3D` ou un `NavigationAgent3D` ; le GLB n'en contient pas.
6. Variations : tous les PNJ se mélangent bien avec des échelles de ±5 % sans déformer les accessoires.

## Points de vigilance
- Skinning et animations non testés dans Godot, seulement dans un visualiseur three.js : vérifier le premier import.
- Les PNJ n'ont ni visage animé ni doigts mobiles.
- Les accessoires liés aux mains (`mug`, `staff`…) suivent la main ; si tu veux les rendre amovibles, détache le mesh correspondant et attache-le à un `BoneAttachment3D`.
- Budget : de 16 000 à 21 000 triangles au LOD0 par PNJ ; pour une foule dense, n'afficher le LOD0 que pour les 5 à 8 PNJ les plus proches.
