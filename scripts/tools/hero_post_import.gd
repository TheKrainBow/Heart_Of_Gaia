@tool
extends EditorScenePostImport
## Post-import step for the hero GLB files (setup_lods equivalent).
## - Idle and Walk loop, Action and Hit play once.
## - LOD meshes (<Hero>_LODn_<part>) get visibility ranges with a cross-fade.
## - Materials become editable: vertex colors as albedo, double-sided.

const LOOPING_ANIMATIONS: PackedStringArray = ["Idle", "Walk"]

## Start distance of each LOD in metres (index = LOD level).
const LOD_BEGIN: Array = [0.0, 12.0, 35.0]
## End distance of each LOD in metres; 0 means no upper limit.
const LOD_END: Array = [12.0, 35.0, 0.0]
const FADE_MARGIN := 1.5
const LOD_MESH_PATTERN := "^(Gardien|Archer|Tambour)_LOD([0-2])_(bark|cloth|foliage)$"


func _post_import(scene: Node) -> Object:
	_configure_animations(scene)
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
