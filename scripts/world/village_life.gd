extends Node
## Makes the village live: bakes the navigation mesh of the walkable ground (from the
## colliders of the floor, the buildings and the fence, so villagers go around them),
## spawns the walking villagers, and makes pairs of them meet and talk (children
## play together). Place it after the Landmarks node in the scene.

signal ready_to_live

const NpcScript := preload("res://scripts/npcs/npc.gd")
## Who walks around the village.
const WANDERERS: PackedStringArray = [
	"villageois",
	"villageoise",
	"ancien",
	"ancienne",
	"villageois",
	"villageoise",
	"garcon",
	"fille",
	"garcon",
	"fille",
]
const SOURCE_GROUP := &"village_nav_source"
## Villagers stay within this distance of the plaza (m), inside the fence.
const WANDER_RADIUS := 30.0
## A chat starts between two free villagers closer than this (m).
const CHAT_DISTANCE := 24.0
const CHAT_PERIOD := 2.5

@export var plaza: Vector3 = Vector3(0.0, 0.0, 2.0)
## Nodes (relative to this one's parent) whose colliders make the walkable ground and
## the obstacles.
@export var source_nodes: PackedStringArray = ["Floor", "Landmarks"]
@export var spawn_walkers: bool = true

var _region: NavigationRegion3D
var _map: RID
var _walkers: Array[Node3D] = []
var _chat_clock := 0.0
var _baked := false


func _ready() -> void:
	add_to_group(&"village_life")
	_bake.call_deferred()


func _process(delta: float) -> void:
	if not _baked:
		return
	_chat_clock += delta
	if _chat_clock >= CHAT_PERIOD:
		_chat_clock = 0.0
		_try_chat()


func is_baked() -> bool:
	return _baked


func walkers() -> Array[Node3D]:
	return _walkers


## A place to walk to from a point: a place of the village or a random spot around
## the plaza, snapped to the walkable ground.
func random_destination(_from: Vector3) -> Vector3:
	var point: Vector3
	var places := get_tree().get_nodes_in_group(&"village_poi")
	if randf() < 0.55 and not places.is_empty():
		point = (places.pick_random() as Node3D).global_position
		point += Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5))
	else:
		var angle := randf() * TAU
		var radius := sqrt(randf()) * WANDER_RADIUS * 0.8
		point = plaza + Vector3(cos(angle), 0.0, sin(angle)) * radius
	return NavigationServer3D.map_get_closest_point(_map, point)


func _bake() -> void:
	var level := get_parent()
	for node_name in source_nodes:
		var node := level.get_node_or_null(node_name)
		if node != null:
			node.add_to_group(SOURCE_GROUP)
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	mesh.geometry_source_group_name = SOURCE_GROUP
	mesh.agent_radius = 0.5
	mesh.agent_height = 2.0
	mesh.agent_max_climb = 0.5
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.filter_baking_aabb = AABB(plaza + Vector3(-45.0, -1.0, -45.0), Vector3(90.0, 8.0, 90.0))
	_region = NavigationRegion3D.new()
	_region.navigation_mesh = mesh
	add_child(_region)
	_region.bake_finished.connect(_on_baked)
	_region.bake_navigation_mesh(true)


func _on_baked() -> void:
	_map = _region.get_navigation_map()
	# The navigation server takes the new mesh into the map at the next physics steps;
	# queries before that find nothing.
	for _i in 120:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_random_point(_map, 1, true) != Vector3.ZERO:
			break
	_baked = true
	if spawn_walkers:
		for npc_id in WANDERERS:
			_spawn(npc_id)
	for npc in get_tree().get_nodes_in_group(&"npc"):
		npc.set("nav_ready", true)
	ready_to_live.emit()


func _spawn(npc_id: String) -> void:
	var npc := NpcScript.new()
	npc.npc_id = npc_id
	npc.name = "Walker_%d" % _walkers.size()
	npc.position = random_destination(plaza)
	npc.rotation.y = randf() * TAU
	get_parent().add_child(npc)
	_walkers.append(npc)


## Two free villagers meet half way and chat (children: play).
func _try_chat() -> void:
	if randf() > 0.6:
		return
	var free: Array[Node3D] = []
	for npc in _walkers:
		if npc.is_free():
			free.append(npc)
	if free.size() < 2:
		return
	var first: Node3D = free.pick_random()
	var second: Node3D = null
	var best := CHAT_DISTANCE
	for npc in free:
		var distance := first.global_position.distance_to(npc.global_position)
		if npc != first and distance < best:
			best = distance
			second = npc
	if second == null:
		return
	var middle := (first.global_position + second.global_position) * 0.5
	middle = NavigationServer3D.map_get_closest_point(_map, middle)
	var across := second.global_position - first.global_position
	across.y = 0.0
	var side := across.normalized() * 0.6
	var kind := &"play" if first.kind == "child" and second.kind == "child" else &"talk"
	var length := randf_range(6.0, 12.0)
	first.start_chat(second, middle - side, length, kind)
	second.start_chat(first, middle + side, length, kind)
