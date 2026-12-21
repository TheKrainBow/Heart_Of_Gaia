extends RefCounted
## The villagers: model, role and what the special ones offer. Models are in
## assets/npcs/ (one GLB each, skinned on the same skeleton layout as the heroes).

const MODEL_PATH := "res://assets/npcs/Habitant_%s.glb"

## id -> {model, label, title, kind, greet, lines, offers}
## kind: "special" (stays at its post, can be talked to), "adult" or "child"
## (walk around the village, talk to each other and look at the hero).
## greet: the clip played to greet the hero ("Wave" is built in code, see npc.gd).
const NPCS := {
	"forgeron":
	{
		"model": "Forgeron",
		"label": "Le forgeron",
		"title": "Maître forgeron",
		"kind": "special",
		"lines": ["Le feu est chaud et le fer docile. Qu'est-ce que je peux forger pour toi ?"],
		"offers": ["Armes : forgées et affûtées", "Armure : renforcée de racines et de fer"],
	},
	"mage":
	{
		"model": "Mage",
		"label": "Le mage",
		"title": "Mage du village",
		"kind": "special",
		"lines": ["Les étoiles ont parlé de toi. Approche, je ne mords pas."],
		"offers": ["Sorts : nouveaux gestes de magie", "Savoir : lire les runes des anciens"],
	},
	"tavernier":
	{
		"model": "Tavernier",
		"label": "Le tavernier",
		"title": "Tavernier",
		"kind": "special",
		"lines": ["Assieds-toi, mange, bois. On ne part pas en forêt le ventre vide."],
		"offers": ["Repas : de la force avant le départ", "Chope : un peu de courage"],
	},
	"alchimiste":
	{
		"model": "Alchimiste",
		"label": "L'alchimiste",
		"title": "Alchimiste",
		"kind": "special",
		"lines": ["Une goutte de ceci, trois feuilles de cela... Tu veux voir ?"],
		"offers": ["Potions : soin et endurance", "Élixirs : effets pour la durée d'un run"],
	},
	"villageois": {"model": "Homme_Villageois", "kind": "adult", "greet": "Action"},
	"villageoise": {"model": "Femme_Villageoise", "kind": "adult", "greet": "Action"},
	"ancien": {"model": "Homme_Ancien", "kind": "adult", "greet": "Wave"},
	"ancienne": {"model": "Femme_Ancienne", "kind": "adult", "greet": "Wave"},
	"garcon": {"model": "Enfant_Garcon", "kind": "child", "greet": "Wave"},
	"fille": {"model": "Enfant_Fille", "kind": "child", "greet": "Wave"},
}


static func info(npc_id: String) -> Dictionary:
	return NPCS.get(npc_id, NPCS["villageois"])


static func model_path(npc_id: String) -> String:
	return MODEL_PATH % info(npc_id)["model"]
