extends Node3D
## Living set behind the menus: the village (plaza, campfire, houses, villagers,
## forest beyond the palisade) without its player, in a warmer and brighter light
## than the game, so that everything on screen can be seen.
## The world is the village scene as is, so any change to it shows in the menus.

const WORLD_SCENE := "res://scenes/world/village.tscn"

## Brightness of the menu compared to the game.
@export var ambient_energy: float = 1.0
@export var exposure: float = 1.1
@export var sun_energy: float = 1.2
## Soft warm light on the stage so that nobody stands in the dark.
@export var fill_energy: float = 1.6
@export var fill_position: Vector3 = Vector3(0.0, 3.2, 12.0)

## Ground rectangle (x, z in metres) between the camera and the heroes where no prop
## stands (empty = none). Props there are removed when the set is built.
@export var keep_clear: Rect2 = Rect2()
## Whether villagers walk around. Off when they would cross the view of the heroes.
@export var walkers: bool = true

var _world: Node3D


func _ready() -> void:
	_world = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	# No player in the menus: it would grab the mouse and the camera.
	var player := _world.get_node_or_null("Player")
	if player != null:
		_world.remove_child(player)
		player.free()
	var life := _world.get_node_or_null("VillageLife")
	if life != null:
		life.set("spawn_walkers", walkers)
	_brighten()
	add_child(_world)
	_clear_view()
	_add_fill_light()


func world() -> Node3D:
	return _world


## Frees the hand-placed props and the scattered ones standing in keep_clear.
func _clear_view() -> void:
	if not keep_clear.has_area():
		return
	for path in ["Landmarks", "ForestScatter/Generated/Props", "ForestScatter/Generated/Trees"]:
		var parent := _world.get_node_or_null(path)
		if parent == null:
			continue
		for child in parent.get_children():
			var prop := child as Node3D
			if prop == null or prop is Marker3D:
				continue
			var ground := Vector2(prop.global_position.x, prop.global_position.z)
			if keep_clear.has_point(ground):
				prop.free()


func _brighten() -> void:
	var environment_node := _world.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if environment_node != null and environment_node.environment != null:
		var environment := environment_node.environment.duplicate() as Environment
		environment.ambient_light_energy = ambient_energy
		environment.ambient_light_color = Color(0.62, 0.68, 0.62)
		environment.tonemap_exposure = exposure
		environment.background_energy_multiplier = 1.0
		# Clear air: the forest in the distance stays readable.
		environment.volumetric_fog_enabled = false
		environment.fog_density = 0.006
		environment.fog_sky_affect = 0.25
		environment.ssao_enabled = false
		environment.adjustment_saturation = 1.0
		environment_node.environment = environment
	var sun := _world.get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.light_energy = sun_energy
		sun.light_color = Color(1.0, 0.92, 0.78)


func _add_fill_light() -> void:
	var fill := OmniLight3D.new()
	fill.name = "FillLight"
	fill.position = fill_position
	fill.omni_range = 22.0
	fill.omni_attenuation = 0.8
	fill.light_color = Color(1.0, 0.86, 0.68)
	fill.light_energy = fill_energy
	fill.shadow_enabled = false
	add_child(fill)
