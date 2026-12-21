@tool
extends Node3D
## The spawn village, from which the runs start: a plaza around a campfire, the
## drum stage, houses, four workshops (the forge, the tavern, the mage's and the
## alchemist's cabins, each with its special villager inside) and a tall palisade
## with the gate of the runs to the north. Every piece comes from the village kits
## (assets/world/). The forest scatter reads the children as landmarks, so this
## node must come before it in the scene. The invisible wall runs along the fence;
## the dense forest outside is only to look at.
## Generated nodes are not saved with the scene, they are rebuilt on load. The
## villagers (special ones inside the workshops) only exist in the running game.

const KIT_PATH := "res://assets/world/%s.glb"
const CampfireScript := preload("res://scripts/vfx/campfire.gd")
const NpcScript := preload("res://scripts/npcs/npc.gd")

## Uniform scale of each building shell: they all reach the height of the mage's cabin,
## the tavern (the heart of the village) a quarter higher.
const BUILDING_SCALE := {
	"Taverne": 2.1,
	"Cabane_Mage": 1.6,
	"Cabane_Alchimiste": 1.62,
	"Forge": 1.5,
	"Cabane_Ronde": 1.78,
	"Grenier": 2.5,
	"Appentis_Atelier": 3.0,
	"Maison_Commune": 2.2,
}
## Furniture is a bit bigger than in the kit, to fill the bigger rooms.
const PROP_SCALE := 1.3
## Props nobody should bump into.
const NO_COLLISION: PackedStringArray = ["Pile_Livres", "Tapis_Tisse", "Panier_Tisse"]
## Doorways fitted to the visible door (kit units): x range left free in the front wall.
## Firefly lights are made a bit stronger and wider than the kit says.
const GLOW_ENERGY := 0.9
const GLOW_RANGE := 1.3
## Material of the lit parts of the kit (embers, flames, windows).
const GLOW_MATERIAL := "res://assets/world/materials/braise.tres"
const DOORS := {"Cabane_Mage": {"gap": [-1.1, -0.1]}}

## Where the buildings face, unless a piece gives its own yaw.
const PLAZA := Vector3(0.0, 0.0, 2.0)
## Radius of the palisade (m), from the village centre.
const PALISADE_RADIUS := 40.0
## Widths of the palisade pieces (m).
const PALISADE_STEP := 3.1
const GATE_HALF_WIDTH := 2.25
## Radius (m) of the invisible wall that ends the forest beyond the gate, and its pieces.
const FOREST_LIMIT := 98.0
const FOREST_SEGMENTS := 40
## The fence is taller than the kit piece (stretched upward) and the invisible wall
## above it is 20 m high: nobody gets over, with or without the air jump.
const FENCE_HEIGHT_SCALE := 1.6
const WALL_HEIGHT := 20.0
## Few props, on purpose: the atmosphere makes the place, not the clutter.
## Pieces: [asset id, x, z], then optionally yaw in degrees (faces the plaza when
## absent or null) and height. Doors of the buildings are on their +Z side.
const PIECES: Array = [
	# Plaza: fire, cooking pot, seats, a table, the well.
	["Feu_Camp", 0.0, 2.0, 0.0],
	["Trepied_Marmite", 0.0, 2.0, 0.0],
	["Tapis_Tisse", -3.5, 6.0, 20.0],
	["Banc_Tronc", 3.6, 2.2],
	["Banc_Tronc", -3.6, 2.2],
	["Banc_Tronc", 0.2, 5.8],
	["Table_Longue", 9.0, 8.0, 90.0],
	["Puits", 12.0, -2.0],
	["Lanterne_Poteau", 6.5, 0.5, 90.0],
	["Lanterne_Poteau", -6.5, 4.0, -90.0],
	["Lanterne_Poteau", 0.0, 10.0, 180.0],
	# Drum stage, in the north of the plaza.
	["Estrade_Rythme", 0.0, -14.0, 0.0],
	["Tambour_Pierre", 0.0, -14.0, 0.0, 0.38],
	["Lanterne_Poteau", 5.5, -10.0, 0.0],
	["Lanterne_Poteau", -5.5, -10.0, 180.0],
	["Guirlande_Fanions", -10.0, -16.0, 0.0],
	["Guirlande_Fanions", 10.0, -16.0, 0.0],
	# Workshop corner, archery corner, gardens, supplies.
	["Billot_Hache", -9.5, -19.5, 30.0],
	["Tas_Bois", -3.5, -26.5, 70.0],
	["Ratelier_Armes", -17.0, 22.5],
	["Cible_Tir", -11.5, 25.5],
	["Potager", 8.0, 27.0, 0.0],
	["Potager", 26.5, -6.5, 90.0],
	["Tonneau", -2.5, -19.5, 0.0],
	["Tonneau", -1.7, -20.2, 40.0],
	["Caisses_Sacs", 5.0, -21.0, 15.0],
	["Jarres", 24.0, 3.5, 20.0],
	["Tonneau", 14.5, 15.5, 0.0],
	# The gate of the runs: flags, sign and lanterns.
	["Panneau_Direction", 4.5, -33.5],
	["Banniere", -6.0, -35.0, 0.0],
	["Banniere", 6.5, -35.5, 0.0],
	["Lanterne_Poteau", -4.5, -35.0, 0.0],
	["Lanterne_Poteau", 3.0, -35.0, 180.0],
	# Firefly lights: posts around the plaza and along the paths, swarms in between.
	["Lumiere_Poteau_Arc", 8.5, 11.0, 0.0],
	["Lumiere_Poteau_Totem", -8.5, 11.0, 0.0],
	["Lumiere_Poteau_Arc", 11.5, -3.5, 0.0],
	["Lumiere_Poteau_Totem", -11.5, -2.5, 0.0],
	["Lumiere_Poteau_Arc", -6.0, -11.0, 0.0],
	["Lumiere_Poteau_Totem", 7.0, -11.5, 0.0],
	["Lumiere_Poteau_Arc", 3.0, -24.0, 0.0],
	["Lumiere_Poteau_Totem", -3.5, -28.0, 0.0],
	["Lumiere_Poteau_Arc", 0.0, 17.0, 0.0],
	["Lumiere_Poteau_Totem", 17.0, 5.0, 0.0],
	["Lumiere_Poteau_Arc", -17.0, 6.0, 0.0],
	["Lumiere_Nuee_Grande", 0.0, 5.5, 0.0],
	["Lumiere_Nuee_Grande", -13.0, 14.0, 0.0],
	["Lumiere_Nuee_Grande", 13.5, 15.0, 0.0],
	["Lumiere_Nuee_Grande", 6.0, -17.0, 0.0],
	["Lumiere_Nuee_Grande", -9.0, -19.0, 0.0],
	["Lumiere_Nuee", 4.0, -30.0, 0.0],
	["Lumiere_Nuee", -5.5, -5.0, 0.0],
	["Lumiere_Nuee", 14.0, -9.0, 0.0],
	["Lumiere_Nuee", -15.0, -12.0, 0.0],
	["Lumiere_Nuee", 11.0, 5.5, 0.0],
	["Lumiere_Nuee", -11.0, 3.5, 0.0],
	["Lumiere_Nuee", 22.0, 12.0, 0.0],
	["Lumiere_Nuee", -24.0, 4.0, 0.0],
]
## Buildings on a ring around the plaza: [id, angle (degrees, 0 = north, clockwise),
## distance from the plaza (m), props, villager]. Props: [id, x, z, yaw] in metres in
## the building's own frame (+Z is the door), they are drawn PROP_SCALE times bigger
## than in the kit. Villager: {id, at, light, lights} or null; the villager's id is
## in npc_catalog.gd, `at` and the light positions are in metres too.
const BUILDINGS: Array = [
	[
		"Maison_Commune",
		172.0,
		28.0,
		[
			["Table_Longue", 4.6, -2.6, 0.0],
			["Table_Longue", -5.4, -2.6, 0.0],
			["Banc_Tronc", 4.6, -1.2, 0.0],
			["Banc_Tronc", -5.4, -1.2, 0.0],
			["Banniere", 0.0, -4.3, 0.0],
			["Ratelier_Armes", 7.4, 0.5, -90.0],
			["Tonneau", -8.0, -3.6, 0.0],
			["Tonneau", -7.0, -3.8, 40.0],
			["Caisses_Sacs", -8.0, 0.0, 90.0],
			["Tapis_Tisse", 0.5, 0.0, 0.0],
			["Lumiere_Lustre", -4.0, 0.0, 0.0, 4.2],
			["Lumiere_Lustre", 4.0, 0.0, 0.0, 4.2],
			["Lumiere_Applique_Cage", -6.0, -4.3, 0.0, 2.3],
			["Lumiere_Applique_Cage", 6.0, -4.3, 0.0, 2.3],
			["Lumiere_Nuee", 0.5, 2.0, 0.0],
		],
		null,
	],
	[
		"Cabane_Ronde",
		66.0,
		28.0,
		[
			["Tapis_Tisse", 0.0, 0.0, 0.0],
			["Banc_Tronc", -1.8, -2.0, 0.0],
			["Jarres", 2.0, -2.0, 30.0],
			["Panier_Tisse", -2.4, 1.2, 0.0],
			["Tonneau", 2.6, 0.2, 0.0],
			["Lumiere_Lustre", 0.0, 0.0, 0.0, 3.0],
			["Lumiere_Lanterne_Table", -1.8, -2.0, 0.0, 0.94],
		],
		null,
	],
	[
		"Cabane_Ronde",
		128.0,
		28.0,
		[
			["Tapis_Tisse", 0.0, 0.0, 0.0],
			["Table_Longue", 0.0, -2.2, 0.0],
			["Panier_Tisse", 2.4, 1.0, 0.0],
			["Jarres", -2.4, -0.4, 80.0],
			["Tas_Bois", 2.4, -0.6, 90.0],
			["Lumiere_Lustre", 0.0, 0.0, 0.0, 3.0],
			["Lumiere_Bocal_Table", 0.0, -2.2, 0.0, 1.3],
		],
		null,
	],
	["Grenier", 36.0, 29.0, [], null],
	[
		"Appentis_Atelier",
		340.0,
		29.0,
		[
			["Tas_Bois", -3.2, -0.2, 0.0],
			["Billot_Hache", 3.2, 0.6, 0.0],
			["Tonneau", 4.6, -1.6, 0.0],
			["Lumiere_Applique_Cage", 0.0, -2.3, 0.0, 2.2],
			["Lumiere_Poteau_Arc", 5.0, 1.5, 0.0],
		],
		null,
	],
	[
		"Taverne",
		250.0,
		27.0,
		[
			["Taverne_Comptoir", 0.0, -3.9, 0.0],
			["Taverne_Comptoir", 4.6, -3.9, 0.0],
			["Tonneau", -3.0, -4.3, 0.0],
			["Tonneau", -3.9, -4.1, 30.0],
			["Taverne_Table", -4.8, 0.0, 0.0],
			["Taverne_Table", 4.8, 1.0, 0.0],
			["Taverne_Table", -4.8, 3.0, 0.0],
			["Taverne_Table", 5.8, 3.4, 0.0],
			["Taverne_Chaise", -4.8, 1.1, 180.0],
			["Taverne_Chaise", -4.8, -1.1, 0.0],
			["Taverne_Chaise", -4.8, 4.1, 180.0],
			["Taverne_Chaise", -4.8, 1.9, 0.0],
			["Taverne_Tabouret", 4.8, 2.3, 0.0],
			["Taverne_Tabouret", 3.7, 1.0, 0.0],
			["Taverne_Tabouret", 5.8, 4.6, 0.0],
			["Taverne_Tabouret", 4.7, 3.4, 0.0],
			["Banc_Tronc", -6.6, 1.6, 90.0],
			["Tapis_Tisse", 0.0, 0.5, 0.0],
			["Taverne_Enseigne", -5.4, 8.8, 0.0],
			["Lumiere_Lustre", -3.5, 0.5, 0.0, 4.6],
			["Lumiere_Lustre", 3.5, 0.5, 0.0, 4.6],
			["Lumiere_Lustre", 0.0, 3.5, 0.0, 4.6],
			["Lumiere_Applique_Cage", -3.0, -4.9, 0.0, 2.4],
			["Lumiere_Applique_Cage", 7.0, -4.9, 0.0, 2.4],
			["Lumiere_Mur_Bocal", -7.1, -2.5, 90.0, 2.2],
			["Lumiere_Mur_Bocal", 7.1, 0.5, -90.0, 2.2],
			["Lumiere_Mur_Bocal", -7.1, 3.0, 90.0, 2.2],
			["Lumiere_Bocal_Table", -4.8, 0.0, 0.0, 1.26],
			["Lumiere_Lanterne_Table", 4.8, 1.0, 0.0, 1.26],
			["Lumiere_Orbe_Table", -4.8, 3.0, 0.0, 1.26],
			["Lumiere_Branche_Table", 5.8, 3.4, 0.0, 1.26],
			["Lumiere_Guirlande_Lianes", 0.0, -4.9, 0.0, 3.8],
			["Lumiere_Nuee", 2.0, 2.5, 0.0],
		],
		{
			"id": "tavernier",
			"at": Vector3(2.3, 0.0, -2.6),
			"light": Color(1.0, 0.6, 0.3),
			"lights": [Vector3(-3.5, 3.4, 0.5), Vector3(3.5, 3.4, 0.5), Vector3(0.0, 3.2, -3.0)],
			"energy": 2.7,
			"range": 10.0,
		},
	],
	[
		"Cabane_Mage",
		305.0,
		28.0,
		[
			["Bibliotheque", -1.6, -1.9, 0.0],
			["Bibliotheque", -2.5, 0.6, 90.0],
			["Bureau_Savant", 1.8, -1.2, 0.0],
			["Pile_Livres", 2.3, 1.2, 20.0],
			["Pile_Livres", -0.6, 1.3, -30.0],
			["Pile_Livres", -0.9, -0.3, 70.0],
			["Telescope", 2.4, 1.8, 40.0],
			["Tapis_Tisse", 0.2, 0.0, 0.0],
			["Lumiere_Lustre", 0.0, 0.2, 0.0, 3.5],
			["Lumiere_Orbe_Table", 1.5, -1.2, 0.0, 1.6],
			["Lumiere_Applique_Cage", 1.5, -2.6, 0.0, 2.4],
			["Lumiere_Mur_Bocal", 3.1, 0.8, -90.0, 2.2],
			["Lumiere_Nuee", -0.5, 1.0, 0.0],
		],
		{
			"id": "mage",
			"at": Vector3(0.4, 0.0, -0.8),
			"light": Color(0.5, 0.68, 1.0),
			"lights": [Vector3(0.0, 3.0, -0.5), Vector3(0.0, 2.6, 1.8)],
			"energy": 2.3,
			"range": 8.0,
		},
	],
	[
		"Cabane_Alchimiste",
		212.0,
		28.0,
		[
			["Etagere_Potions", -1.2, -2.3, 0.0],
			["Etagere_Potions", 1.3, -2.3, 0.0],
			["Chaudron", 2.0, -0.6, 0.0],
			["Table_Alchimie", -2.0, 0.3, 90.0],
			["Jarres", -2.2, -1.5, 0.0],
			["Tonneau", 2.3, 1.8, 0.0],
			["Panier_Tisse", -2.2, 1.7, 0.0],
			["Lumiere_Lustre", 0.0, 0.0, 0.0, 3.3],
			["Lumiere_Branche_Table", -2.0, 0.3, 0.0, 1.56],
			["Lumiere_Mur_Bocal", -2.8, -0.8, 90.0, 2.2],
			["Lumiere_Mur_Bocal", 2.8, 0.5, -90.0, 2.2],
			["Lumiere_Nuee", 0.5, 1.5, 0.0],
		],
		{
			"id": "alchimiste",
			"at": Vector3(0.2, 0.0, 0.5),
			"light": Color(0.5, 1.0, 0.55),
			"lights": [Vector3(0.0, 3.0, -0.3), Vector3(0.0, 2.6, 1.8)],
			"energy": 2.3,
			"range": 8.0,
		},
	],
	[
		"Forge",
		98.0,
		28.0,
		[
			["Ratelier_Armes", 2.3, -2.6, 0.0],
			["Tas_Bois", -3.4, 1.4, 90.0],
			["Tonneau", 3.6, 1.2, 0.0],
			["Caisses_Sacs", 3.4, 2.6, 0.0],
			["Soufflet", -2.3, 0.2, 0.0],
			["Lumiere_Applique_Cage", 0.0, -2.9, 0.0, 2.4],
			["Lumiere_Lanterne_Table", 3.4, 2.6, 0.0, 1.8],
			["Lumiere_Poteau_Totem", -4.2, 2.8, 0.0],
		],
		{
			"id": "forgeron",
			"at": Vector3(0.9, 0.0, 1.4),
			"light": Color(1.0, 0.5, 0.2),
			"lights": [Vector3(-1.0, 2.8, -0.8), Vector3(1.5, 2.6, 1.8)],
			"energy": 2.7,
			"range": 9.0,
		},
	],
]

var _scenes := {}
## Braise material without wind, for the lit parts of the buildings.
var _still_glow: ShaderMaterial
## Places where villagers like to go (Marker3D nodes in the group "village_poi").
var _pois: Array[Marker3D] = []

## Footprints of the buildings, where the grass does not grow (see GrassField.set_holes).
var _hole_boxes: Array[Vector4] = []
var _hole_depths: Array[float] = []


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		child.free()
	_pois.clear()
	_hole_boxes.clear()
	_hole_depths.clear()
	for piece: Array in PIECES:
		_place(piece)
	for building: Array in BUILDINGS:
		_place_building(building)
	_add_plaza_pois()
	_build_palisade()
	_build_forest_bounds()
	var grass := get_parent().get_node_or_null("GrassField")
	if grass != null and grass.has_method("set_holes"):
		grass.set_holes(_hole_boxes, _hole_depths)


func _place(piece: Array) -> void:
	var id: String = piece[0]
	var at := Vector3(piece[1], piece[4] if piece.size() > 4 else 0.0, piece[2])
	var yaw := 0.0
	if piece.size() > 3 and piece[3] != null:
		yaw = deg_to_rad(piece[3])
	else:
		yaw = _yaw_toward(at, PLAZA)
	var instance := _instance(id)
	if instance == null:
		return
	instance.name = "%s_%d" % [id, get_child_count()]
	instance.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	add_child(instance)
	_add_effect(instance, id)


## The lit parts of a building shell (windows, hearth) share the flames' material, which
## sways the vertices with the wind: windows that move look like a bug. Still glow.
func _freeze_glow(shell: Node) -> void:
	if _still_glow == null:
		_still_glow = (load(GLOW_MATERIAL) as ShaderMaterial).duplicate() as ShaderMaterial
		_still_glow.set_shader_parameter("wind_strength", 0.0)
	for node in shell.find_children("*_fire", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = _still_glow


## A building facing the plaza, its furniture and, for a workshop, its villager and lights.
## The building node itself is not scaled: only its shell is, so that furniture, villager
## and lights are placed in metres.
func _place_building(entry: Array) -> void:
	var id: String = entry[0]
	var angle := deg_to_rad(entry[1])
	var at := PLAZA + Vector3(sin(angle), 0.0, -cos(angle)) * float(entry[2])
	var shell := _instance(id)
	if shell == null:
		return
	var factor := float(BUILDING_SCALE.get(id, 1.0))
	var building := Node3D.new()
	building.name = "%s_%d" % [id, get_child_count()]
	building.transform = Transform3D(Basis(Vector3.UP, _yaw_toward(at, PLAZA)), at)
	add_child(building)
	shell.name = "Shell"
	shell.scale = Vector3.ONE * factor
	building.add_child(shell)
	_freeze_glow(shell)
	_add_roof_collision(shell, id)
	_add_grass_hole(shell, building, factor)
	_open_door(shell, id)
	for prop: Array in entry[3]:
		var piece := _instance(prop[0])
		if piece == null:
			continue
		var height: float = prop[4] if prop.size() > 4 else 0.0
		if prop[0] == "Lumiere_Lustre":
			height = _ceiling_height(shell, id, factor, prop[1], prop[2], height)
		piece.transform = Transform3D(
			Basis(Vector3.UP, deg_to_rad(prop[3])).scaled(Vector3.ONE * PROP_SCALE),
			Vector3(prop[1], height, prop[2])
		)
		if prop[0] in NO_COLLISION:
			for body in piece.find_children("*", "CollisionObject3D", true, false):
				body.free()
		if String(prop[0]).begins_with("Lumiere_"):
			_add_glow(piece, PROP_SCALE)
		building.add_child(piece)
	# Villagers walk to the door of each building now and then.
	_add_poi(building.transform * Vector3(0.0, 0.0, 3.2 * factor + 1.5), "door_%s" % id)
	var villager: Variant = entry[4]
	if villager == null or Engine.is_editor_hint():
		return
	var info: Dictionary = villager
	var npc := NpcScript.new()
	npc.npc_id = info["id"]
	npc.name = "Npc_%s" % info["id"]
	building.add_child(npc)
	npc.global_position = building.global_transform * Vector3(info["at"])
	for light_at: Vector3 in info["lights"]:
		var light := OmniLight3D.new()
		light.name = "Light"
		light.light_color = info["light"]
		light.omni_range = info["range"]
		light.light_energy = info["energy"]
		light.omni_attenuation = 1.1
		light.position = light_at
		building.add_child(light)


## No grass inside the building: remembers its footprint, a little smaller than the walls.
func _add_grass_hole(shell: Node3D, building: Node3D, factor: float) -> void:
	var box := AABB()
	var first := true
	for node in shell.find_children("*_LOD0_bark", "MeshInstance3D", true, false):
		var part := (node as MeshInstance3D).get_aabb()
		box = part if first else box.merge(part)
		first = false
	if first:
		return
	var centre := building.transform * (box.get_center() * factor)
	_hole_boxes.append(Vector4(centre.x, centre.z, building.rotation.y, box.size.x * factor * 0.5))
	_hole_depths.append(box.size.z * factor * 0.5)


## Height of the ceiling above a point of the room (m), found by shooting a ray up through
## the roof of the shell; `fallback` when it hits nothing.
func _ceiling_height(
	shell: Node3D, id: String, factor: float, x: float, z: float, fallback: float
) -> float:
	var best := INF
	for part in ["foliage", "bark"]:
		var node := shell.find_child("%s_LOD0_%s" % [id, part], true, false) as MeshInstance3D
		if node == null or node.mesh == null:
			continue
		var hit := node.mesh.generate_triangle_mesh().intersect_ray(
			Vector3(x / factor, 1.2, z / factor), Vector3.UP
		)
		if not hit.is_empty():
			best = minf(best, (hit["position"] as Vector3).y)
	if best == INF:
		return fallback
	return best * factor - 0.05


## The thatch of a roof is solid too (convex hull of the foliage mesh of the best LOD).
func _add_roof_collision(shell: Node3D, id: String) -> void:
	var roof := shell.find_child("%s_LOD0_foliage" % id, true, false) as MeshInstance3D
	if roof == null or roof.mesh == null:
		return
	var body := StaticBody3D.new()
	body.name = "Roof"
	var shape := CollisionShape3D.new()
	shape.shape = roof.mesh.create_convex_shape(true, false)
	body.add_child(shape)
	roof.add_child(body)


## Turns the light markers of a firefly light model (nodes <id>_Light0.. with the colour,
## energy and range in their glTF extras) into omni lights, and makes the swarms fly.
func _add_glow(piece: Node3D, factor: float) -> void:
	for marker in piece.find_children("*_Light*", "Node3D", true, false):
		var extras: Variant = marker.get_meta("extras", null)
		if not extras is Dictionary or not extras.has("light"):
			continue
		var data: Dictionary = extras["light"]
		var light := OmniLight3D.new()
		light.light_color = Color.html(str(data.get("color", "#ffd86a")))
		light.light_energy = float(data.get("energy", 2.0)) * GLOW_ENERGY
		light.omni_range = float(data.get("range", 5.0)) * factor * GLOW_RANGE
		light.omni_attenuation = 1.2
		light.shadow_enabled = false
		marker.add_child(light)
	var player := piece.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player != null and player.has_animation(&"Vol"):
		var clip := player.get_animation(&"Vol")
		clip.loop_mode = Animation.LOOP_LINEAR
		player.play(&"Vol")
		if not Engine.is_editor_hint():
			player.seek(randf() * clip.length, true)


## Doors the hero could not squeeze through: the wall pieces beside the door are cut
## back and what blocks the doorway (a hanging cloth) is removed.
func _open_door(shell: Node3D, id: String) -> void:
	if not DOORS.has(id):
		return
	var gap: Array = DOORS[id]["gap"]
	for body in shell.find_children("*_Col*", "StaticBody3D", true, false):
		var shape := (body.get_child(0) as CollisionShape3D).shape as ConvexPolygonShape3D
		var points := shape.points
		var box := Rect2(Vector2(points[0].x, points[0].z), Vector2.ZERO)
		for point in points:
			box = box.expand(Vector2(point.x, point.z))
		if box.position.y < 1.4:
			continue
		if box.position.y >= 1.65:
			body.free()
			continue
		# The wall piece past the doorway (higher x) starts at gap[1], the other ends at gap[0].
		var beyond: bool = box.get_center().x > (gap[0] + gap[1]) * 0.5
		for i in points.size():
			if beyond and points[i].x <= box.position.x + 0.01:
				points[i].x = gap[1]
			elif not beyond and points[i].x >= box.end.x - 0.01:
				points[i].x = gap[0]
		shape.points = points


func _add_poi(at: Vector3, poi_name: String) -> void:
	var marker := Marker3D.new()
	marker.name = "Poi_%s" % poi_name
	marker.position = at
	add_child(marker)
	marker.add_to_group(&"village_poi")
	_pois.append(marker)


func _add_plaza_pois() -> void:
	for at: Vector3 in [
		Vector3(3.0, 0.0, 4.5),
		Vector3(-3.0, 0.0, 4.5),
		Vector3(0.0, 0.0, 7.5),
		Vector3(0.0, 0.0, -9.5),
		Vector3(9.5, 0.0, 0.0),
		Vector3(7.0, 0.0, 8.0),
		Vector3(-12.5, 0.0, 22.5),
		Vector3(8.0, 0.0, 23.5),
		Vector3(22.0, 0.0, -6.0),
		Vector3(-4.0, 0.0, -17.0),
	]:
		_add_poi(at, "plaza_%d" % _pois.size())


## Yaw that turns the +Z of a piece toward a point.
func _yaw_toward(from: Vector3, target: Vector3) -> float:
	return atan2(target.x - from.x, target.z - from.z)


func _instance(id: String) -> Node3D:
	if not _scenes.has(id):
		_scenes[id] = load(KIT_PATH % id)
	var packed := _scenes[id] as PackedScene
	if packed == null:
		push_warning("village: missing asset %s" % id)
		return null
	return packed.instantiate() as Node3D


## Light (and flames) of the fires and lanterns.
func _add_effect(instance: Node3D, id: String) -> void:
	var effect: Node3D
	if id == "Feu_Camp":
		effect = CampfireScript.new()
		effect.position = Vector3(0.0, 0.15, 0.0)
	elif id.begins_with("Lumiere_"):
		_add_glow(instance, 1.0)
	elif id == "Lanterne_Poteau":
		effect = CampfireScript.new()
		effect.flames = false
		effect.light_range = 7.0
		effect.light_energy = 1.4
		effect.flicker = 0.18
		effect.position = Vector3(0.62, 2.35, 0.0)
	if effect != null:
		effect.name = "Fire"
		instance.add_child(effect)


## The invisible wall around the forest, far beyond the gate: the playable forest ends here.
func _build_forest_bounds() -> void:
	var body := StaticBody3D.new()
	body.name = "ForestBounds"
	add_child(body)
	var width := TAU * FOREST_LIMIT / FOREST_SEGMENTS + 0.6
	for i in FOREST_SEGMENTS:
		var angle := TAU * (i + 0.5) / FOREST_SEGMENTS
		var at := Vector3(sin(angle), 0.0, -cos(angle)) * FOREST_LIMIT
		_add_wall(body, at, _yaw_toward(at, Vector3.ZERO), width)


## The palisade closes the whole circle except the gate, at the north (-Z). Each
## piece has an invisible wall along it, so the fence cannot be jumped over.
func _build_palisade() -> void:
	var body := StaticBody3D.new()
	body.name = "Bounds"
	add_child(body)
	var gate := _instance("Palissade_Porte")
	if gate != null:
		gate.name = "Gate"
		gate.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -PALISADE_RADIUS))
		add_child(gate)
	# The gate stays open: the trail leads through it into the forest.
	var gate_angle := (GATE_HALF_WIDTH + 0.15) / PALISADE_RADIUS
	var step := 2.0 * asin(PALISADE_STEP * 0.5 / PALISADE_RADIUS)
	var free := TAU - 2.0 * gate_angle
	var count := int(floor(free / step))
	var spacing := free / count
	for i in count:
		var arc := gate_angle + (i + 0.5) * spacing
		var at := Vector3(sin(arc), 0.0, -cos(arc)) * PALISADE_RADIUS
		var yaw := _yaw_toward(at, Vector3.ZERO)
		var piece := _instance("Palissade_3m")
		if piece == null:
			return
		piece.name = "Palisade_%d" % i
		piece.transform = Transform3D(
			Basis(Vector3.UP, yaw).scaled(Vector3(1.0, FENCE_HEIGHT_SCALE, 1.0)), at
		)
		add_child(piece)
		_add_wall(body, at, yaw, spacing * PALISADE_RADIUS + 0.3)


## An invisible wall along a piece of fence, from the ground to WALL_HEIGHT.
func _add_wall(body: StaticBody3D, at: Vector3, yaw: float, width: float) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, WALL_HEIGHT, 0.7)
	shape.shape = box
	shape.transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0.0, WALL_HEIGHT * 0.5, 0.0))
	body.add_child(shape)
