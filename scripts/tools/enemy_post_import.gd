@tool
extends EditorScenePostImport
## Post-import step for the enemy GLB files (assets/enemies/).
## - Idle and Walk loop; Attack, Attack_Fast, Hit, Taunt and Death play once.
## - LOD meshes (<Name>_LODn[_<part>]) get visibility ranges with a cross-fade.
## - Materials become editable: vertex colors as albedo, double-sided; the glow
##   materials (Lueur_*) are unlit and brighter than white, so the glow of the
##   environment makes the eyes, the heart and the blade shine.

const LOOPING_ANIMATIONS: PackedStringArray = ["Idle", "Walk"]
## Start and end distance of each LOD in metres (0 = no limit).
const LOD_BEGIN: Array = [0.0, 14.0, 34.0]
const LOD_END: Array = [14.0, 34.0, 0.0]
const FADE_MARGIN := 1.5
const LOD_MESH_PATTERN := "_LOD([0-2])(_|$)"
const GLOW_PREFIX := "Lueur"
const GLOW_BRIGHTNESS := 2.6


func _post_import(scene: Node) -> Object:
	var player := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player != null:
		for anim_name in player.get_animation_list():
			var anim := player.get_animation(anim_name)
			anim.loop_mode = (
				Animation.LOOP_LINEAR if anim_name in LOOPING_ANIMATIONS else Animation.LOOP_NONE
			)
	var regex := RegEx.create_from_string(LOD_MESH_PATTERN)
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		var found := regex.search(String(mesh_instance.name))
		if found == null:
			continue
		var lod := found.get_string(1).to_int()
		mesh_instance.visibility_range_begin = LOD_BEGIN[lod]
		mesh_instance.visibility_range_end = LOD_END[lod]
		mesh_instance.visibility_range_begin_margin = FADE_MARGIN if lod > 0 else 0.0
		mesh_instance.visibility_range_end_margin = FADE_MARGIN if lod < 2 else 0.0
		mesh_instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		_make_materials_editable(mesh_instance)
	return scene


func _make_materials_editable(mesh_instance: MeshInstance3D) -> void:
	if mesh_instance.mesh == null:
		return
	for surface in mesh_instance.mesh.get_surface_count():
		var source := mesh_instance.get_active_material(surface) as StandardMaterial3D
		if source == null:
			continue
		var material := source.duplicate() as StandardMaterial3D
		material.vertex_color_use_as_albedo = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if source.resource_name.begins_with(GLOW_PREFIX):
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = Color(GLOW_BRIGHTNESS, GLOW_BRIGHTNESS, GLOW_BRIGHTNESS)
		mesh_instance.set_surface_override_material(surface, material)
