extends Node3D
## The stretch of world where the knights of one room fight (server only): a flat ground, the
## heroes of the room (server_hero.gd, placed where the players say they are) and the
## knights of the forest, simulated here. The clients only display them: they send their
## parries and shots, and receive the knights (snapshots, 20 times a second) and their blows.
## The trees and rocks of the forest do not exist here: the knights walk through them.

const ForestEnemies := preload("res://scripts/world/forest_enemies.gd")
const Knight := preload("res://scripts/enemies/knight.gd")
const ServerHero := preload("res://scripts/net/server_hero.gd")
## Seconds between two snapshots of the knights.
const SEND_INTERVAL := 0.05
## How long (s) after its time a strike is settled: a parry reaches the server after it was
## started (the network), and still counts.
const HIT_GRACE := 0.15
## A shot is settled this long (s) after its time, once the strikes it depends on are settled.
const SHOT_DELAY := HIT_GRACE + 0.1
const FLOOR_SIZE := Vector3(400.0, 1.0, 400.0)

## Key of the room in Net.
var room_key := ""

var _heroes: Node3D
var _forest: Node3D
var _since := 0.0
## Shots waiting to be settled: [time, origin, direction], origin in world coordinates.
var _shots: Array = []


func _ready() -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	ground.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = FLOOR_SIZE
	shape.shape = box
	shape.position = Vector3(0.0, -FLOOR_SIZE.y / 2.0, -60.0)
	ground.add_child(shape)
	add_child(ground)
	_heroes = Node3D.new()
	_heroes.name = "Heroes"
	add_child(_heroes)
	_forest = ForestEnemies.new()
	_forest.role = Knight.Role.SERVER
	_forest.heroes_root = _heroes
	_forest.hit_grace = HIT_GRACE
	add_child(_forest)


func add_hero(id: int, hero_name: String) -> void:
	remove_hero(id)
	var hero := ServerHero.new()
	hero.name = "Hero_%d" % id
	hero.peer_id = id
	hero.hero_name = hero_name
	hero.arena = self
	_heroes.add_child(hero)
	hero.global_position = global_position + Vector3(0.0, 0.0, 12.0)


func remove_hero(id: int) -> void:
	var hero := _heroes.get_node_or_null("Hero_%d" % id)
	if hero != null:
		_heroes.remove_child(hero)
		hero.queue_free()


## The player id says where its hero is (in the coordinates of its own game).
func move_hero(id: int, position: Vector3, _velocity: Vector3) -> void:
	var hero := _heroes.get_node_or_null("Hero_%d" % id) as Node3D
	if hero != null and position.is_finite():
		hero.global_position = global_position + position


## The Gardien of player id started a parry at `time`.
func parry(id: int, time: float) -> void:
	var hero := _heroes.get_node_or_null("Hero_%d" % id)
	if hero == null or hero.hero_name != "Gardien":
		return
	hero.parry_time = time
	for knight in _forest.get_children():
		knight.judge_parry(time)


## The Archer of player id lets go of an arrow at `time`, from `origin` along `direction`
## (in the coordinates of its own game).
func shot(id: int, time: float, origin: Vector3, direction: Vector3) -> void:
	var hero := _heroes.get_node_or_null("Hero_%d" % id)
	if hero == null or hero.hero_name != "Archer":
		return
	_shots.append([time, global_position + origin, direction])


func knights() -> Array:
	return _forest.get_children()


func _physics_process(delta: float) -> void:
	var net: Node = get_node("/root/Net")
	var now: float = net.server_time()
	while not _shots.is_empty() and now >= float(_shots[0][0]) + SHOT_DELAY:
		var pending: Array = _shots.pop_front()
		for knight in _forest.get_children():
			knight.shot_at(pending[1], pending[2], pending[0])
	_since += delta
	if _since >= SEND_INTERVAL:
		_since = 0.0
		net.send_knights(room_key, snapshot())


## The state of every knight, for the clients.
func snapshot() -> Array:
	var result: Array = []
	for knight in _forest.get_children():
		result.append(knight.snapshot(global_position))
	return result
