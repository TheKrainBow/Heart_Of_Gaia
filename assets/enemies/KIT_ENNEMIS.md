# Chevalier squelette possédé : guide d'import (Godot 4)

`Ennemi_Chevalier_Squelette.glb` : 3 LOD (`Chevalier_Squelette_LOD0/1/2`), squelette des héros mis à l'échelle (≈ 2,3 m avec l'épée), os supplémentaires `sword` (main droite), `fx_aura` (cœur, sur le torse) et `fx_eyes` (tête).
Clips : `Idle`, `Walk`, `Attack` (coup de taille par le haut), `Hit`, `Taunt` (cri d'aggro), `Death` (chute en arrière ; passer en `Loop = off` et rester sur la dernière image).

## Lueur violette (possession)
La lueur est dans trois matériaux non éclairés (`Lueur_Yeux`, `Lueur_Coeur`, `Lueur_Lame`), donc dans trois meshes séparés `..._LOD*_eyes`, `_heart`, `_blade` : yeux, cœur dans sa cage de ronces, rune de la lame.
- **Vivant** : laisser visible ; remplacer ces matériaux par un `StandardMaterial3D` à émission violette (≈ #b050ff, énergie 2 à 4) ou garder le matériau et activer le bloom/glow de l'environnement.
- **Mort** : au début de `Death`, masquer les nœuds `_eyes`, `_heart` et `_blade` (ou faire tomber l'émission à 0 en 0,5 s) et couper les effets.
- **Effets conseillés** : `GPUParticles3D` de brume violette sur `fx_aura` (via `BoneAttachment3D`), une `OmniLight3D` violette (portée ≈ 4 m, énergie ≈ 1,5, scintillement léger) sur `fx_aura`, et deux petites lumières ou sprites sur `fx_eyes`. Cela rend les ennemis repérables de loin.

## Points de vigilance
- Non testé dans Godot. Collision à ajouter côté moteur (capsule ≈ 0,35 m × 2,0 m) et zone d'attaque sur `sword`.
- Budget : ≈ 21 500 triangles au LOD0.

## Crâne

Le crâne n'est pas généré : c'est le modèle fourni (`Human_Skull.glb`), décimé à 6 000 / 2 800 / 1 200 triangles (LOD0 / LOD1 / LOD2), remis à l'échelle de la tête du chevalier, avec les couleurs de sa texture cuites dans les sommets (désaturées et assombries). La mâchoire est fermée et fait partie du même maillage. Les ronces, la mousse et la lueur des orbites (`Lueur`, à piloter côté moteur) sont ajoutées par-dessus. Vérifie la licence du modèle d'origine avant toute diffusion du jeu.

## Main et épée
La main droite est refermée sur la poignée : métacarpiens depuis le poignet, doigts enroulés autour du manche et pouce par-dessus. Ces os sont rattachés à l'os `hand_R` comme l'épée, donc main et épée bougent ensemble dans tous les clips.

## Lueur découpée + rythme (jeu de rythme)

- La lueur est maintenant en **trois meshes / trois matériaux** : `_eyes` (`Lueur_Yeux`), `_heart` (`Lueur_Coeur`), `_blade` (`Lueur_Lame`), tous non éclairés, violet cuit dans les sommets. On les pilote séparément (le cœur et les yeux battent sur les temps, la lame ne s'allume qu'en rouge).
- Nouveau clip **`Attack_Fast`** (0,6 s) à côté de `Attack` (1,1 s). Dans les deux, le **coup tombe à la moitié du clip** (0,55 s / 0,30 s) : on lance le clip *durée/2 avant* le pas 'a'. Le script le fait tout seul.
- `chevalier_rythme.gd` : script Godot 4 qui lit une grille en doubles-croches (`.` temps, `p` pulse rouge, `a` coup, `_` silence) à un BPM donné. À 65 BPM un pas dure 0,2308 s, et `.___p_p_a_a_.___` donne : pulse violet au temps 1, pulse rouge aux pas 4 et 6, coups aux pas 8 et 10, pulse violet au pas 12.
  - Pulse violet (sur chaque `.`) : attaque 40 ms, retombée ~130 ms, +60 % de luminosité, teinte inchangée.
  - Pulse rouge (sur chaque `p`) : montée 30 ms, plateau 80 ms, retombée ~110 ms. Yeux, cœur et lame passent au rouge vif (valeurs > 1 : activez le Glow HDR) et la lumière `OmniLight3D` facultative passe au rouge. Deux pulses à une croche d'écart restent distincts.
  - Phase d'attaque : du premier `p` au dernier `a` d'une série (au plus un silence entre deux), les **yeux restent rouges** sans repasser au violet, puis retour au violet 0,25 s après le dernier coup. Pour `.___p_p_a_a_.___` : rouges du pas 4 au pas 10 (+ 0,25 s).
  - Lame : rouge pendant toute la phase d'attaque, comme les yeux.
  - Pupilles : chaque œil a son os (`fx_eye_L`, `fx_eye_R`, origine au centre de l'œil, parent `head`). Le script les met à l'échelle : +15 % sur un pulse violet, +35 % sur un pulse rouge, retombée avec la lueur.
  - Signaux : `beat`, `telegraph`, `attack_hit` (instant exact du coup, pour le jugement et les dégâts).
  - Horloge : `AudioStreamPlayer` (avec compensation de latence) ou `set_song_time(t)`.
- Le viewer a un panneau « Rythme » (BPM et grille modifiables) qui joue exactement cette logique.
