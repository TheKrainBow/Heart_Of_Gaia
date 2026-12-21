@tool
extends EditorScenePostImport
## Post-import step for the decor kit GLB files (assets/world/).
## - LOD meshes (<Id>_LODn_<part>) get visibility ranges from manifest.json, with a cross-fade.
## - The kit materials are replaced by the shared ones in assets/world/materials/
##   (bark, foliage and cloth sway in the wind).
## - Ground cover does not cast shadows.
## Collision nodes (-convcolonly) become StaticBody3D shapes through Godot's own suffixes.

const MANIFEST_PATH := "res://assets/world/manifest.json"
const MATERIALS := {
	"Ecorce_ronces": "res://assets/world/materials/ecorce_ronces.tres",
	"Feuillage": "res://assets/world/materials/feuillage.tres",
	"Tissu": "res://assets/world/materials/tissu.tres",
	"Pierre": "res://assets/world/materials/pierre.tres",
	"Braise": "res://assets/world/materials/braise.tres",
}
const NO_SHADOW_ASSETS: PackedStringArray = [
	"Tapis_Feuilles", "Mousse_Monticule", "Touffe_Epines", "Touffe_Haute", "Brindilles"
]
## Fallback when an asset is missing from the manifest: [LOD0->LOD1, LOD1->LOD2] in metres.
const DEFAULT_LOD_DISTANCES: Array = [12.0, 32.0]
const FADE_MARGIN := 1.5
const LOD_MESH_PATTERN := "^(.+)_LOD([0-2])_[a-z]+$"


func _post_import(scene: Node) -> Object:
	var regex := RegEx.create_from_string(LOD_MESH_PATTERN)
	var lod_distances := _load_lod_distances()
	var materials := {}
	for key in MATERIALS:
		materials[key] = load(MATERIALS[key])
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		var found := regex.search(String(mesh_instance.name))
		if found == null:
			continue
		var asset_id := found.get_string(1)
		var lod := found.get_string(2).to_int()
		_set_lod_range(mesh_instance, lod, lod_distances.get(asset_id, DEFAULT_LOD_DISTANCES))
		_replace_materials(mesh_instance, materials)
		if asset_id in NO_SHADOW_ASSETS:
			mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return scene


## Asset id -> [LOD0->LOD1, LOD1->LOD2] distances, read from the kit manifest.
func _load_lod_distances() -> Dictionary:
	var result := {}
	var text := FileAccess.get_file_as_string(MANIFEST_PATH)
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		push_warning("world_post_import: cannot read %s" % MANIFEST_PATH)
		return result
	for asset in (data as Dictionary).get("assets", []):
		result[asset["id"]] = asset["lod_distances_m"]
	return result


func _set_lod_range(mesh_instance: MeshInstance3D, lod: int, distances: Array) -> void:
	var near := float(distances[0])
	var far := float(distances[1])
	var begin: Array = [0.0, near, far]
	var end: Array = [near, far, 0.0]
	mesh_instance.visibility_range_begin = begin[lod]
	mesh_instance.visibility_range_end = end[lod]
	mesh_instance.visibility_range_begin_margin = FADE_MARGIN if lod > 0 else 0.0
	mesh_instance.visibility_range_end_margin = FADE_MARGIN if lod < 2 else 0.0
	mesh_instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## Sets the shared material on the mesh itself, so that MultiMesh copies get it too.
func _replace_materials(mesh_instance: MeshInstance3D, materials: Dictionary) -> void:
	var mesh := mesh_instance.mesh
	if mesh == null:
		return
	for surface in mesh.get_surface_count():
		var source := mesh.surface_get_material(surface)
		if source != null and materials.has(source.resource_name):
			mesh.surface_set_material(surface, materials[source.resource_name])
