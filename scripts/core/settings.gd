extends Node
## Player settings (autoload), saved in user://settings.cfg: shadows, terrain and
## hero quality, LOD distance and volumes.
## Graphics settings are applied to every GeometryInstance3D and Light3D, the ones
## already in the tree and each node added later (levels and heroes are built at
## load), so scenes and generators need no knowledge of them. The original value of
## what a setting overrides is kept in node metadata.

signal changed

const SoundBank := preload("res://scripts/audio/sound_bank.gd")
const SAVE_PATH := "user://settings.cfg"
const QUALITY_NAMES: PackedStringArray = ["Basse", "Moyenne", "Haute"]
## Per-instance mesh LOD bias by quality (higher keeps the detailed mesh longer).
const MESH_LOD_BIAS: Array = [0.4, 1.0, 1.6]
## Share of the ground cover that is drawn, by terrain quality.
const GROUND_DENSITY: Array = [0.3, 0.65, 1.0]
const LOD_SCALE_RANGE := Vector2(0.5, 4.0)
const HERO_MESH_PATTERN := "^(Gardien|Archer|Tambour)_LOD[0-2]_"
const META_LOD := &"settings_lod_base"
const META_SHADOW := &"settings_shadow_base"

var shadows := true
var terrain_quality := 2
var hero_quality := 2
## Multiplier of every LOD switch distance. 1 is the distance the assets were
## authored for, which swaps the meshes too early in play.
var lod_scale := 2.0
## Volumes, linear 0..1.
var volume_master := 0.8
var volume_sfx := 1.0
var volume_ambience := 1.0
## Online play: remembered between launches.
var player_name := "Joueur"
var server_address := "127.0.0.1"
var room_name := ""

var _hero_regex := RegEx.create_from_string(HERO_MESH_PATTERN)
var _apply_queued := false


func _ready() -> void:
	_create_bus(SoundBank.BUS_SFX)
	_create_bus(SoundBank.BUS_AMBIENCE)
	load_settings()
	apply()
	get_tree().node_added.connect(_on_node_added)


## Ground cover density factor for the current terrain quality.
func ground_density() -> float:
	return GROUND_DENSITY[terrain_quality]


## Re-applies every setting to the running game and saves it. Several calls in one
## frame (a slider drag) are merged into one pass over the tree.
func apply_later() -> void:
	if _apply_queued:
		return
	_apply_queued = true
	_apply_deferred.call_deferred()


func apply() -> void:
	apply_volumes()
	RenderingServer.global_shader_parameter_set(&"terrain_quality", terrain_quality)
	var root := get_tree().root
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		_tune_geometry(node as GeometryInstance3D)
	for node in root.find_children("*", "Light3D", true, false):
		_tune_light(node as Light3D)
	changed.emit()


func save_settings() -> void:
	var file := ConfigFile.new()
	file.set_value("graphics", "shadows", shadows)
	file.set_value("graphics", "terrain_quality", terrain_quality)
	file.set_value("graphics", "hero_quality", hero_quality)
	file.set_value("graphics", "lod_scale", lod_scale)
	file.set_value("audio", "master", volume_master)
	file.set_value("audio", "sfx", volume_sfx)
	file.set_value("audio", "ambience", volume_ambience)
	file.set_value("network", "player_name", player_name)
	file.set_value("network", "server_address", server_address)
	file.set_value("network", "room_name", room_name)
	file.save(SAVE_PATH)


func load_settings() -> void:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		return
	shadows = bool(file.get_value("graphics", "shadows", shadows))
	terrain_quality = clampi(int(file.get_value("graphics", "terrain_quality", 2)), 0, 2)
	hero_quality = clampi(int(file.get_value("graphics", "hero_quality", 2)), 0, 2)
	lod_scale = clampf(
		float(file.get_value("graphics", "lod_scale", lod_scale)),
		LOD_SCALE_RANGE.x,
		LOD_SCALE_RANGE.y
	)
	volume_master = clampf(float(file.get_value("audio", "master", volume_master)), 0.0, 1.0)
	volume_sfx = clampf(float(file.get_value("audio", "sfx", volume_sfx)), 0.0, 1.0)
	volume_ambience = clampf(float(file.get_value("audio", "ambience", volume_ambience)), 0.0, 1.0)
	player_name = str(file.get_value("network", "player_name", player_name))
	server_address = str(file.get_value("network", "server_address", server_address))
	room_name = str(file.get_value("network", "room_name", room_name))


func _apply_deferred() -> void:
	_apply_queued = false
	apply()
	save_settings()


func _on_node_added(node: Node) -> void:
	var geometry := node as GeometryInstance3D
	if geometry != null:
		_tune_geometry(geometry)
		return
	var light := node as Light3D
	if light != null:
		_tune_light(light)


func _tune_light(light: Light3D) -> void:
	if not light.has_meta(META_SHADOW):
		light.set_meta(META_SHADOW, light.shadow_enabled)
	light.shadow_enabled = shadows and bool(light.get_meta(META_SHADOW))


func _tune_geometry(geometry: GeometryInstance3D) -> void:
	var hero := _is_hero_mesh(geometry)
	var quality := hero_quality if hero else terrain_quality
	geometry.lod_bias = MESH_LOD_BIAS[quality]
	if not geometry.has_meta(META_LOD):
		var ranged := geometry.visibility_range_begin > 0.0 or geometry.visibility_range_end > 0.0
		(
			geometry
			. set_meta(
				META_LOD,
				(
					PackedFloat32Array(
						[
							geometry.visibility_range_begin,
							geometry.visibility_range_end,
							geometry.visibility_range_begin_margin,
							geometry.visibility_range_end_margin,
						]
					)
					if ranged
					else PackedFloat32Array()
				)
			)
		)
	var base: PackedFloat32Array = geometry.get_meta(META_LOD)
	if base.is_empty():
		return
	geometry.visibility_range_begin = base[0] * lod_scale
	geometry.visibility_range_end = base[1] * lod_scale
	geometry.visibility_range_begin_margin = base[2] * lod_scale
	geometry.visibility_range_end_margin = base[3] * lod_scale
	# Low hero quality skips the most detailed mesh: LOD1 takes over from the start.
	if hero and hero_quality == 0:
		var level := _hero_lod_level(geometry)
		geometry.visible = level != 0
		if level == 1:
			geometry.visibility_range_begin = 0.0
			geometry.visibility_range_begin_margin = 0.0
	elif hero:
		geometry.visible = true


## Heroes and every skinned character (villagers): meshes on a skeleton.
func _is_hero_mesh(geometry: GeometryInstance3D) -> bool:
	return geometry.get_parent() is Skeleton3D or _hero_regex.search(String(geometry.name)) != null


func _hero_lod_level(geometry: GeometryInstance3D) -> int:
	var mesh_name := String(geometry.name)
	var at := mesh_name.find("_LOD")
	return mesh_name.substr(at + 4, 1).to_int() if at >= 0 else 0


func apply_volumes() -> void:
	_set_bus_volume(&"Master", volume_master)
	_set_bus_volume(SoundBank.BUS_SFX, volume_sfx)
	_set_bus_volume(SoundBank.BUS_AMBIENCE, volume_ambience)


func _set_bus_volume(bus_name: StringName, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_mute(index, linear <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.001)))


func _create_bus(bus_name: StringName) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, &"Master")
