@tool
extends EditorScenePostImport
## Post-import step for the hero GLB files (setup_lods equivalent).
## - Idle and Walk loop, Action and Hit play once.
## - LOD meshes (<Hero>_LODn_<part>) get visibility ranges with a cross-fade.
## - Materials become editable: vertex colors as albedo, double-sided.
## - Roots, thorns and leaves hanging loose at the feet are removed.
## - Archer only: the bow string gets its own bone so it can be drawn, and the
##   arrow modelled in the right hand is hidden in every imported animation.

const LOOPING_ANIMATIONS: PackedStringArray = ["Idle", "Walk"]

## Start distance of each LOD in metres (index = LOD level).
const LOD_BEGIN: Array = [0.0, 12.0, 35.0]
## End distance of each LOD in metres; 0 means no upper limit.
const LOD_END: Array = [12.0, 35.0, 0.0]
const FADE_MARGIN := 1.5
const LOD_MESH_PATTERN := "^(Gardien|Archer|Tambour)_LOD([0-2])_(bark|cloth|foliage)$"

## Archer: bone added at the middle of the bow string. Moving it pulls the string
## into a V; the vertices of the string are re-weighted between "bow" and it.
const BOW_BONE := "bow"
const BOWSTRING_BONE := "bowstring"
## Distance (metres, horizontal) from the tip-to-tip line under which a bow vertex
## belongs to the string.
const STRING_RADIUS := 0.02
## Archer: the arrow modelled in the hand is skinned to hand_R; scaling that bone
## to almost nothing hides it. 0 exactly would make the bone basis singular.
const ARROW_BONE := "hand_R"
const ARROW_HIDDEN_SCALE := 0.001

## Loose pieces reaching below this height (metres, the ankles are at 0.07) are
## foot decorations; see _remove_loose_foot_pieces().
const FOOT_ZONE_TOP := 0.065
const LEG_BONES: PackedStringArray = ["thigh_L", "shin_L", "foot_L", "thigh_R", "shin_R", "foot_R"]


func _post_import(scene: Node) -> Object:
	_configure_animations(scene)
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		_remove_loose_foot_pieces(node as MeshInstance3D)
	var skeleton := scene.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton != null and skeleton.find_bone(BOW_BONE) >= 0:
		_add_bowstring_bone(scene, skeleton)
		_hide_arrow_in_animations(scene)
	_configure_meshes(scene)
	return scene


func _configure_animations(root: Node) -> void:
	var player := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		push_warning("hero_post_import: no AnimationPlayer found in %s" % root.name)
		return
	for anim_name in player.get_animation_list():
		var anim := player.get_animation(anim_name)
		if anim_name in LOOPING_ANIMATIONS:
			anim.loop_mode = Animation.LOOP_LINEAR
		else:
			anim.loop_mode = Animation.LOOP_NONE


func _hide_arrow_in_animations(root: Node) -> void:
	var player := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		return
	for anim_name in player.get_animation_list():
		var anim := player.get_animation(anim_name)
		if anim.get_track_count() == 0:
			continue
		# Same skeleton path as the existing bone tracks, other bone.
		var skeleton_path := String(anim.track_get_path(0)).get_slice(":", 0)
		var path := NodePath("%s:%s" % [skeleton_path, ARROW_BONE])
		if anim.find_track(path, Animation.TYPE_SCALE_3D) >= 0:
			continue
		var track := anim.add_track(Animation.TYPE_SCALE_3D)
		anim.track_set_path(track, path)
		anim.scale_track_insert_key(track, 0.0, Vector3.ONE * ARROW_HIDDEN_SCALE)


func _add_bowstring_bone(root: Node, skeleton: Skeleton3D) -> void:
	if skeleton.find_bone(BOWSTRING_BONE) >= 0:
		return
	var bow := skeleton.find_bone(BOW_BONE)
	var meshes: Array[MeshInstance3D] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).skin != null:
			meshes.append(node)
	var tips := _find_bow_tips(meshes)
	if tips.is_empty():
		push_warning("hero_post_import: bow found but no bow string")
		return
	var top: Vector3 = tips[0]
	var bottom: Vector3 = tips[1]

	var bone := skeleton.get_bone_count()
	skeleton.add_bone(BOWSTRING_BONE)
	skeleton.set_bone_parent(bone, bow)
	var bow_rest := _global_rest(skeleton, bow)
	skeleton.set_bone_rest(
		bone, Transform3D(Basis(), bow_rest.affine_inverse() * ((top + bottom) * 0.5))
	)
	skeleton.reset_bone_pose(bone)
	var string_rest := _global_rest(skeleton, bone)

	var skins_done := {}
	for mesh_instance in meshes:
		var skin := mesh_instance.skin
		if not skins_done.has(skin):
			skin.add_named_bind(BOWSTRING_BONE, string_rest.affine_inverse())
			skins_done[skin] = true
		_reweight_string(mesh_instance, top, bottom)


## The two bow tips (highest and lowest vertex skinned to the bow) of the mesh
## with the most bow vertices, or [] when there is none.
func _find_bow_tips(meshes: Array[MeshInstance3D]) -> Array:
	var best: Array = []
	var best_count := 0
	for mesh_instance in meshes:
		var bind := _bind_index(mesh_instance.skin, BOW_BONE)
		if bind < 0:
			continue
		var arrays := mesh_instance.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / verts.size()
		var count := 0
		var top := Vector3(0, -INF, 0)
		var bottom := Vector3(0, INF, 0)
		for v in verts.size():
			if _main_bone(bones, weights, v, per) != bind:
				continue
			count += 1
			if verts[v].y > top.y:
				top = verts[v]
			if verts[v].y < bottom.y:
				bottom = verts[v]
		if count > best_count:
			best_count = count
			best = [top, bottom]
	return best


func _reweight_string(mesh_instance: MeshInstance3D, top: Vector3, bottom: Vector3) -> void:
	var skin := mesh_instance.skin
	var bow_bind := _bind_index(skin, BOW_BONE)
	var string_bind := _bind_index(skin, BOWSTRING_BONE)
	var source := mesh_instance.mesh as ArrayMesh
	if bow_bind < 0 or source == null:
		return
	var line := Vector2(top.x, top.z).lerp(Vector2(bottom.x, bottom.z), 0.5)
	var reweight := func(arrays: Array) -> Variant:
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / verts.size()
		var changed := false
		for v in verts.size():
			var p := verts[v]
			if p.y <= bottom.y or p.y >= top.y:
				continue
			if Vector2(p.x, p.z).distance_to(line) > STRING_RADIUS:
				continue
			if _main_bone(bones, weights, v, per) != bow_bind:
				continue
			# 1 at the middle of the string, 0 at the tips: the string bends into a V.
			var along := inverse_lerp(bottom.y, top.y, p.y)
			var pull := 1.0 - absf(along * 2.0 - 1.0)
			for k in per:
				bones[v * per + k] = 0
				weights[v * per + k] = 0.0
			bones[v * per] = bow_bind
			weights[v * per] = 1.0 - pull
			bones[v * per + 1] = string_bind
			weights[v * per + 1] = pull
			changed = true
		if not changed:
			return null
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		return PackedByteArray()
	_rebuild_mesh(mesh_instance, reweight)


## Removes the loose pieces modelled at the feet: roots hanging into the ground,
## thorns and leaves around the soles. A piece is a connected island of the mesh
## reaching the foot zone that is not anchored along one limb: its vertices
## follow a single bone, or bones of both legs. Toes, heels and leg vines follow
## at least two bones of the same leg (shin and foot, thigh and shin) and stay.
func _remove_loose_foot_pieces(mesh_instance: MeshInstance3D) -> void:
	var skin := mesh_instance.skin
	if skin == null or mesh_instance.mesh == null:
		return
	var remove := func(arrays: Array) -> Variant:
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		if indices.is_empty() or bones.is_empty():
			return null
		var per := bones.size() / verts.size()
		var island := _islands(verts, indices)
		var lowest := {}
		var bone_sets := {}
		for v in verts.size():
			var id := island[v]
			lowest[id] = minf(lowest.get(id, INF), verts[v].y)
			if not bone_sets.has(id):
				bone_sets[id] = {}
			var bone_name := String(skin.get_bind_name(_main_bone(bones, weights, v, per)))
			bone_sets[id][bone_name] = true
		var loose := {}
		for id in lowest:
			if lowest[id] < FOOT_ZONE_TOP and _is_loose(bone_sets[id].keys()):
				loose[id] = true
		if loose.is_empty():
			return null
		var drop := PackedByteArray()
		drop.resize(verts.size())
		for v in verts.size():
			drop[v] = 1 if loose.has(island[v]) else 0
		return drop
	_rebuild_mesh(mesh_instance, remove)


## True for the bones of a piece that does not follow one limb (see above).
static func _is_loose(bone_names: Array) -> bool:
	if bone_names.size() == 1:
		return String(bone_names[0]) in LEG_BONES
	var sides := {}
	for bone_name in bone_names:
		if not String(bone_name) in LEG_BONES:
			return false
		sides[String(bone_name).right(1)] = true
	return sides.size() > 1


## Island id of every vertex: vertices linked by triangles or at the same position.
static func _islands(verts: PackedVector3Array, indices: PackedInt32Array) -> PackedInt32Array:
	var parent := PackedInt32Array()
	parent.resize(verts.size())
	for v in verts.size():
		parent[v] = v
	var by_position := {}
	for v in verts.size():
		var key := verts[v].snappedf(0.0005)
		if by_position.has(key):
			_union(parent, v, by_position[key])
		else:
			by_position[key] = v
	for t in range(0, indices.size(), 3):
		_union(parent, indices[t], indices[t + 1])
		_union(parent, indices[t], indices[t + 2])
	for v in verts.size():
		parent[v] = _find(parent, v)
	return parent


static func _find(parent: PackedInt32Array, v: int) -> int:
	while parent[v] != v:
		parent[v] = parent[parent[v]]
		v = parent[v]
	return v


static func _union(parent: PackedInt32Array, a: int, b: int) -> void:
	parent[_find(parent, a)] = _find(parent, b)


## Rebuilds every surface of the mesh through edit(arrays), which changes the
## arrays in place and returns null (surface unchanged) or a mask of vertices
## whose triangles must go (an empty mask keeps them all). Automatic LODs follow.
func _rebuild_mesh(mesh_instance: MeshInstance3D, edit: Callable) -> void:
	var source := mesh_instance.mesh as ArrayMesh
	if source == null:
		return
	var rebuilt := ArrayMesh.new()
	var changed := false
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var lods := _surface_lods(source, surface)
		var drop: Variant = edit.call(arrays)
		if drop != null:
			changed = true
			if not (drop as PackedByteArray).is_empty():
				arrays[Mesh.ARRAY_INDEX] = _kept_triangles(arrays[Mesh.ARRAY_INDEX], drop)
				for edge in lods:
					lods[edge] = _kept_triangles(lods[edge], drop)
		var flags := source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		rebuilt.add_surface_from_arrays(
			source.surface_get_primitive_type(surface), arrays, [], lods, flags
		)
		rebuilt.surface_set_material(surface, source.surface_get_material(surface))
		rebuilt.surface_set_name(surface, source.surface_get_name(surface))
	if changed:
		mesh_instance.mesh = rebuilt


static func _kept_triangles(indices: PackedInt32Array, drop: PackedByteArray) -> PackedInt32Array:
	var kept := PackedInt32Array()
	for t in range(0, indices.size(), 3):
		if drop[indices[t]] or drop[indices[t + 1]] or drop[indices[t + 2]]:
			continue
		kept.append_array([indices[t], indices[t + 1], indices[t + 2]])
	return kept


## Automatic LODs of a surface, as add_surface_from_arrays expects them.
func _surface_lods(mesh: ArrayMesh, surface: int) -> Dictionary:
	var data := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	var wide: bool = data.get("vertex_count", 0) > 0xFFFF
	var lods := {}
	for lod in data.get("lods", []):
		var bytes: PackedByteArray = lod["index_data"]
		var indices := PackedInt32Array()
		if wide:
			indices = bytes.to_int32_array()
		else:
			indices.resize(bytes.size() / 2)
			for i in indices.size():
				indices[i] = bytes.decode_u16(i * 2)
		lods[lod["edge_length"]] = indices
	return lods


## Rest transform of bone in skeleton space. Computed from the local rests:
## get_bone_global_rest() can return stale values during the import.
func _global_rest(skeleton: Skeleton3D, bone: int) -> Transform3D:
	var result := Transform3D()
	while bone >= 0:
		result = skeleton.get_bone_rest(bone) * result
		bone = skeleton.get_bone_parent(bone)
	return result


func _bind_index(skin: Skin, bone_name: String) -> int:
	for bind in skin.get_bind_count():
		if skin.get_bind_name(bind) == StringName(bone_name):
			return bind
	return -1


func _main_bone(bones: PackedInt32Array, weights: PackedFloat32Array, vertex: int, per: int) -> int:
	var best := -1
	var best_weight := -1.0
	for k in per:
		if weights[vertex * per + k] > best_weight:
			best_weight = weights[vertex * per + k]
			best = bones[vertex * per + k]
	return best


func _configure_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		_configure_lod_mesh(node as MeshInstance3D)
	for child in node.get_children():
		_configure_meshes(child)


func _configure_lod_mesh(mesh_instance: MeshInstance3D) -> void:
	var regex := RegEx.create_from_string(LOD_MESH_PATTERN)
	var found := regex.search(String(mesh_instance.name))
	if found == null:
		return
	var lod := found.get_string(2).to_int()
	mesh_instance.visibility_range_begin = LOD_BEGIN[lod]
	mesh_instance.visibility_range_end = LOD_END[lod]
	mesh_instance.visibility_range_begin_margin = FADE_MARGIN if lod > 0 else 0.0
	mesh_instance.visibility_range_end_margin = FADE_MARGIN if lod < 2 else 0.0
	mesh_instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_make_materials_editable(mesh_instance)


func _make_materials_editable(mesh_instance: MeshInstance3D) -> void:
	if mesh_instance.mesh == null:
		return
	for surface in range(mesh_instance.mesh.get_surface_count()):
		var source := mesh_instance.get_active_material(surface) as StandardMaterial3D
		if source == null:
			continue
		var material := source.duplicate() as StandardMaterial3D
		material.vertex_color_use_as_albedo = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh_instance.set_surface_override_material(surface, material)
