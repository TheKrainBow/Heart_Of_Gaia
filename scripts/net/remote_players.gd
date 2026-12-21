extends Node
## The other players of the room, in the village: keeps one RemotePlayer per player
## who has taken a hero, routes the packets of Net to them, and shows the room's name
## and size in a corner. Added by the local player (a plain Node, so the puppets are
## placed in world coordinates, not relative to the player).

const RemotePlayer := preload("res://scripts/net/remote_player.gd")
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"

var _puppets: Dictionary = {}
var _label: Label
## The level the player belongs to: where the puppets and their arrows live.
var _world: Node


func _ready() -> void:
	_world = get_parent().get_parent()
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(24.0, 18.0)
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_constant_override("outline_size", 6)
	_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.02, 0.9))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_label)
	Net.roster_changed.connect(_refresh)
	Net.state_received.connect(_on_state)
	Net.event_received.connect(_on_event)
	Net.hit_received.connect(_on_hit)
	Net.knights_received.connect(_on_knights)
	Net.connection_lost.connect(_on_connection_lost)
	_refresh()


## Ids of the players currently shown.
func puppet_ids() -> Array:
	return _puppets.keys()


func puppet(id: int) -> Node3D:
	return _puppets.get(id)


func _refresh() -> void:
	var present := {}
	var lines: PackedStringArray = [
		"Salle : %s  (%d/%d)" % [Net.room, Net.roster.size(), Net.MAX_PLAYERS]
	]
	for entry: Dictionary in Net.roster:
		var id: int = entry["id"]
		lines.append("  %s : %s" % [entry["name"], entry["hero"]])
		if id == Net.my_id() or entry["hero"] == "":
			continue
		present[id] = true
		if not _puppets.has(id):
			var puppet_node := RemotePlayer.new()
			puppet_node.setup(id, entry["name"], entry["hero"])
			_world.add_child.call_deferred(puppet_node)
			_puppets[id] = puppet_node
	for id: int in _puppets.keys():
		if not present.has(id):
			(_puppets[id] as Node).queue_free()
			_puppets.erase(id)
	var missing := Net.missing_heroes()
	if not missing.is_empty():
		lines.append("")
		lines.append("En attente de : %s" % ", ".join(missing))
	_label.text = "\n".join(lines)


func _on_state(
	id: int, position: Vector3, velocity: Vector3, yaw: float, pitch: float, flags: int
) -> void:
	if _puppets.has(id):
		_puppets[id].apply_state(position, velocity, yaw, pitch, flags)


func _on_event(id: int, kind: String, data: Variant) -> void:
	if _puppets.has(id):
		_puppets[id].apply_event(kind, data)


## The hearts the team has left, as the server counts them.
func _on_knights(_snapshots: Array, health: int) -> void:
	var player := get_parent()
	if player != null and player.has_method("set_team_health"):
		player.set_team_health(health)


## An enemy struck us (the server says so): our own player takes the blow.
func _on_hit(from: Vector3) -> void:
	var player := get_parent()
	if player != null and player.has_method("take_hit"):
		player.take_hit(from)


func _on_connection_lost() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(MAIN_MENU_SCENE)
