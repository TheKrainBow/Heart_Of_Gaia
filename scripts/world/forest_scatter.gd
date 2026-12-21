@tool
extends Node3D
## Fills the forest around the hand-placed landmarks with the decor kit
## (assets/world/): trees and props as scene instances (with their collisions),
## ground cover as MultiMesh chunks (no collision), paving stones along the trail.
## The layout depends only on layout_seed: the game and the editor show the same
## forest. Generated nodes are not saved with the scene, they are rebuilt on load.

const KIT_PATH := "res://assets/world/%s.glb"
const HECTARE := 10000.0
## Trees, largest first: asset id, free radius around it (m), count per hectare.
const TREES: Array = [
	["Arbre_Ronce_Grand", 3.0, 70.0],
	["Saule_Ronce", 3.0, 15.0],
	["Arbre_Ronce_Moyen", 2.5, 80.0],
	["Arbre_Mort", 2.2, 15.0],
	["Arbre_Ronce_Jeune", 1.5, 70.0],
	["Arbre_Mort_Petit", 1.2, 20.0],
	["Tronc_Debout_Mort", 1.2, 15.0],
]
## Props, same columns as TREES.
const PROPS: Array = [
	["Rocher_L", 3.0, 1.5],
	["Tronc_Tombe", 3.0, 2.5],
	["Tronc_Creux", 2.6, 1.5],
	["Buisson_Ronce_G", 2.2, 8.0],
	["Souche_Grande", 1.8, 3.0],
	["Rocher_M", 1.4, 10.0],
	["Buisson_Ronce_P", 1.1, 14.0],
	["Souche_Petite", 1.0, 6.0],
]
## Small props the characters walk over: no collision (the knights got stuck on them).
const NO_COLLISION: PackedStringArray = ["Rocher_M", "Souche_Petite"]
## Ground cover: asset id, count per hectare.
const GROUND: Array = [
	["Touffe_Epines", 700.0],
	["Tapis_Feuilles", 500.0],
	["Mousse_Monticule", 300.0],
	["Brindilles", 200.0],
	["Touffe_Haute", 160.0],
	["Rocher_S", 150.0],
	["Ronces_Sol", 100.0],
]
const PAVING_ID := "Dalles_Chemin"
## Side of a ground cover chunk (m): one MultiMesh per asset, LOD and chunk.
const GROUND_CHUNK := 16.0
## Ground cover: LOD0 up to the first distance, LOD1 up to the second, then hidden.
const GROUND_LOD_END: Array = [24.0, 60.0]
const FADE_MARGIN := 2.0
## Occupancy grid cell (m) and largest free radius looked up around a point.
const CELL := 8.0
const MAX_RADIUS := 10.0
const SCALE_RANGE := Vector2(0.85, 1.2)

## Same seed, same forest.
@export var layout_seed: int = 7
## Half side of the scattered square (m).
@export var half_size: float = 100.0
## Half side of the walkable square (m); beyond it the forest gets denser.
@export var play_half_size: float = 78.0
@export var border_density: float = 2.0
## Scatter only inside this radius (m) instead of the whole square; 0 = the square.
@export var forest_radius: float = 0.0
## Multiplier of the number of trees and props (1 = the forest level's density).
@export var density_scale: float = 1.0
## Hand-placed decor: nothing is scattered on it (each child gets a free radius from its size).
@export var landmarks: Node3D
## Open areas, one Vector3 each: x, z, radius (m). No trees or props, sparse ground cover.
@export var clearings: PackedVector3Array = PackedVector3Array()
## Trail: kept clear and paved with stones.
@export var trail: Path3D
@export var trail_width: float = 2.5
## Distance between paving stones along the trail (m).
@export var paving_step: float = 6.0
@export_tool_button("Régénérer la forêt") var regenerate_action: Callable = regenerate

var _generated: Node3D
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
## Vector2i cell -> Array of Vector3(x, z, free radius).
var _occupied := {}
## Vector3(x, z, radius) of each landmark: no ground cover inside.
var _landmark_circles: Array[Vector3] = []
var _scenes := {}


func _ready() -> void:
	regenerate()
	var settings := get_node_or_null("/root/Settings")
	if settings != null and not Engine.is_editor_hint():
		settings.changed.connect(_apply_density)


## Number of scattered trees, props and ground cover instances.
func counts() -> Dictionary:
	var result := {"trees": 0, "props": 0, "ground": 0}
	if _generated == null:
		return result
	result["trees"] = _generated.get_node("Trees").get_child_count()
	result["props"] = _generated.get_node("Props").get_child_count()
	for chunk in _generated.get_node("Ground").get_children():
		var multimesh := (chunk as MultiMeshInstance3D).multimesh
		if String(chunk.name).ends_with("_LOD0"):
			result["ground"] += multimesh.instance_count
	return result


func regenerate() -> void:
	if _generated != null:
		_generated.free()
	_generated = Node3D.new()
	_generated.name = "Generated"
	# No owner: the generated nodes are never saved into the scene file.
	add_child(_generated)
	for group in ["Paving", "Trees", "Props", "Ground"]:
		var node := Node3D.new()
		node.name = group
		_generated.add_child(node)
	_rng.seed = layout_seed
	_noise.seed = layout_seed
	_noise.frequency = 0.03
	_occupied.clear()
	_landmark_circles.clear()
	_occupy_landmarks()
	_pave_trail()
	_scatter_instances(TREES, _generated.get_node("Trees"))
	_scatter_instances(PROPS, _generated.get_node("Props"))
	_scatter_ground()
	_apply_density()


## Draws only a share of the ground cover on low terrain quality. The instances of a
## chunk are in random order, so the first ones are a fair sample.
func _apply_density() -> void:
	var settings := get_node_or_null("/root/Settings")
	var density: float = 1.0 if settings == null else settings.ground_density()
	if _generated == null:
		return
	for chunk in _generated.get_node("Ground").get_children():
		var multimesh := (chunk as MultiMeshInstance3D).multimesh
		multimesh.visible_instance_count = ceili(multimesh.instance_count * density)


func _scene(id: String) -> PackedScene:
	if not _scenes.has(id):
		_scenes[id] = load(KIT_PATH % id)
	return _scenes[id]


func _occupy_landmarks() -> void:
	if landmarks == null:
		return
	for child in landmarks.get_children():
		var box := AABB()
		var first := true
		for node in (child as Node).find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := node as MeshInstance3D
			if mesh_instance.visibility_range_begin > 0.0:
				continue
			var part := mesh_instance.global_transform * mesh_instance.get_aabb()
			box = part if first else box.merge(part)
			first = false
		if first:
			continue
		var centre := to_local(box.get_center())
		var circle := Vector3(centre.x, centre.z, maxf(box.size.x, box.size.z) * 0.5)
		_landmark_circles.append(circle)
		_occupy(Vector2(circle.x, circle.y), circle.z)


func _occupy(point: Vector2, radius: float) -> void:
	var cell := Vector2i(floori(point.x / CELL), floori(point.y / CELL))
	if not _occupied.has(cell):
		_occupied[cell] = []
	_occupied[cell].append(Vector3(point.x, point.y, radius))


func _is_free(point: Vector2, radius: float) -> bool:
	var reach := ceili((radius + MAX_RADIUS) / CELL)
	var cell := Vector2i(floori(point.x / CELL), floori(point.y / CELL))
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			for other: Vector3 in _occupied.get(cell + Vector2i(dx, dz), []):
				if point.distance_to(Vector2(other.x, other.y)) < radius + other.z:
					return false
	return true


func _in_clearing(point: Vector2, margin: float) -> bool:
	for clearing in clearings:
		if point.distance_to(Vector2(clearing.x, clearing.y)) < clearing.z + margin:
			return true
	return false


func _on_landmark(point: Vector2) -> bool:
	for circle in _landmark_circles:
		if point.distance_to(Vector2(circle.x, circle.y)) < circle.z:
			return true
	return false


func _trail_distance(point: Vector2) -> float:
	if trail == null or trail.curve == null or trail.curve.point_count < 2:
		return INF
	var local := trail.to_local(to_global(Vector3(point.x, 0.0, point.y)))
	var closest := to_local(trail.to_global(trail.curve.get_closest_point(local)))
	return point.distance_to(Vector2(closest.x, closest.z))


## Relative density at a point: patches from the noise, denser outside the walkable area.
func _density(point: Vector2) -> float:
	var value := clampf(0.75 + _noise.get_noise_2dv(point), 0.15, 1.5)
	if absf(point.x) > play_half_size or absf(point.y) > play_half_size:
		value *= border_density
	return value


func _random_point() -> Vector2:
	var point := Vector2(
		_rng.randf_range(-half_size, half_size), _rng.randf_range(-half_size, half_size)
	)
	if forest_radius > 0.0:
		# Rejection sampling inside the disc (the density stays the same).
		var tries := 0
		while point.length() > forest_radius and tries < 20:
			point = Vector2(
				_rng.randf_range(-half_size, half_size), _rng.randf_range(-half_size, half_size)
			)
			tries += 1
	return point


func _area_ha() -> float:
	if forest_radius > 0.0:
		return PI * forest_radius * forest_radius / HECTARE
	return pow(half_size * 2.0, 2.0) / HECTARE


func _random_transform(point: Vector2) -> Transform3D:
	var basis := Basis(Vector3.UP, _rng.randf() * TAU)
	basis = basis.scaled(Vector3.ONE * _rng.randf_range(SCALE_RANGE.x, SCALE_RANGE.y))
	return Transform3D(basis, Vector3(point.x, 0.0, point.y))


func _pave_trail() -> void:
	if trail == null or trail.curve == null or trail.curve.point_count < 2:
		return
	var curve := trail.curve
	var length := curve.get_baked_length()
	var offset := paving_step * 0.5
	while offset < length:
		var here := to_local(trail.to_global(curve.sample_baked(offset)))
		var ahead := to_local(trail.to_global(curve.sample_baked(minf(offset + 0.5, length))))
		offset += paving_step
		# A few stones are missing: an old trail.
		if _rng.randf() < 0.15:
			continue
		var direction := ahead - here
		var yaw := atan2(direction.x, direction.z) + _rng.randf_range(-0.15, 0.15)
		var stones := _scene(PAVING_ID).instantiate() as Node3D
		stones.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(here.x, 0.0, here.z))
		_generated.get_node("Paving").add_child(stones)


func _scatter_instances(entries: Array, parent: Node) -> void:
	var max_density := border_density * 1.5
	for entry in entries:
		var id: String = entry[0]
		var radius: float = entry[1]
		var candidates := int(entry[2] * _area_ha() * max_density * density_scale)
		for i in candidates:
			var point := _random_point()
			if _rng.randf() * max_density > _density(point):
				continue
			if _in_clearing(point, radius * 0.5) or _trail_distance(point) < trail_width + radius:
				continue
			if not _is_free(point, radius):
				continue
			_occupy(point, radius)
			var instance := _scene(id).instantiate() as Node3D
			if id in NO_COLLISION:
				for body in instance.find_children("*", "CollisionObject3D", true, false):
					body.free()
			instance.transform = _random_transform(point)
			parent.add_child(instance)


func _scatter_ground() -> void:
	for entry in GROUND:
		var id: String = entry[0]
		var chunks := {}
		for i in int(entry[1] * _area_ha()):
			var point := _random_point()
			var keep := clampf(0.5 + _noise.get_noise_2dv(point * 1.7), 0.2, 1.0)
			if _in_clearing(point, 0.0):
				keep *= 0.35
			if _trail_distance(point) < trail_width * 0.6 or _on_landmark(point):
				keep = 0.0
			if _rng.randf() >= keep:
				continue
			var cell := Vector2i(floori(point.x / GROUND_CHUNK), floori(point.y / GROUND_CHUNK))
			if not chunks.has(cell):
				chunks[cell] = []
			chunks[cell].append(_random_transform(point))
		_build_ground_chunks(id, chunks)


## One MultiMeshInstance3D per LOD and chunk, centred on the chunk so that the
## visibility range (measured to the centre of its bounds) matches the chunk.
func _build_ground_chunks(id: String, chunks: Dictionary) -> void:
	var lods := _lod_meshes(id)
	var parent := _generated.get_node("Ground")
	for cell: Vector2i in chunks:
		var centre := Vector3((cell.x + 0.5) * GROUND_CHUNK, 0.0, (cell.y + 0.5) * GROUND_CHUNK)
		var transforms: Array = chunks[cell]
		for lod in lods.size():
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = lods[lod]["mesh"]
			multimesh.instance_count = transforms.size()
			for i in transforms.size():
				var placed: Transform3D = transforms[i]
				multimesh.set_instance_transform(i, placed.translated(-centre))
			var chunk := MultiMeshInstance3D.new()
			chunk.name = "%s_%d_%d_LOD%d" % [id, cell.x, cell.y, lod]
			chunk.multimesh = multimesh
			chunk.position = centre
			chunk.cast_shadow = (
				lods[lod]["shadow"] if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
			chunk.visibility_range_begin = 0.0 if lod == 0 else GROUND_LOD_END[lod - 1]
			chunk.visibility_range_begin_margin = 0.0 if lod == 0 else FADE_MARGIN
			chunk.visibility_range_end = GROUND_LOD_END[lod]
			chunk.visibility_range_end_margin = FADE_MARGIN
			chunk.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			parent.add_child(chunk)


## LOD0 and LOD1 of an asset, each merged into one mesh: [{mesh, shadow}, ...].
func _lod_meshes(id: String) -> Array:
	var source := _scene(id).instantiate()
	var result := []
	for lod in GROUND_LOD_END.size():
		var merged := ArrayMesh.new()
		var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for node in source.find_children("%s_LOD%d_*" % [id, lod], "MeshInstance3D", true, false):
			var part := (node as MeshInstance3D).mesh
			shadow = (node as MeshInstance3D).cast_shadow
			for surface in part.get_surface_count():
				merged.add_surface_from_arrays(
					Mesh.PRIMITIVE_TRIANGLES, part.surface_get_arrays(surface)
				)
				merged.surface_set_material(
					merged.get_surface_count() - 1, part.surface_get_material(surface)
				)
		result.append({"mesh": merged, "shadow": shadow})
	source.free()
	return result
