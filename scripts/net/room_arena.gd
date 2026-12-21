extends Node3D
## The stretch of world where the knights of one room fight (server only): a flat ground, the
## heroes of the room (server_hero.gd, placed where the players say they are) and the
## knights of the forest, simulated here. The clients only display them: they send their
## parries and shots, and receive the knights (snapshots, 20 times a second) and their blows.
## The village, its palisade, the trees and the rocks are here as for the clients: the knights
## bump into the same things.

const ForestEnemies := preload("res://scripts/world/forest_enemies.gd")
const Knight := preload("res://scripts/enemies/knight.gd")
const ServerHero := preload("res://scripts/net/server_hero.gd")
## Seconds between two snapshots of the knights.
const SEND_INTERVAL := 0.05
## How long (s) after its time a strike is settled: a parry reaches the server after it was
## started (the network), and still counts.
const HIT_GRACE := 0.08
## A shot is settled this long (s) after its time, once the strikes it depends on are settled.
const SHOT_DELAY := 0.35
## Seconds before the team gets its hearts back once it has none.
const REFILL_TIME := 5.0
const VILLAGE := "res://scenes/world/village.tscn"
## The parts of the village that are solid: the floor, and what builds the village and the forest
## (the same code and seed as the clients', so the knights bump into the same trees).
const SOLID_PARTS: PackedStringArray = ["Floor", "Trail", "Landmarks", "ForestScatter"]

## Key of the room in Net.
var room_key := ""

var _heroes: Node3D
var _forest: Node3D
var _since := 0.0
## The hearts the team shares, and when they come back after the last one.
var _health := 0
var _refill_at := INF
## Shots waiting to be settled: [time, origin, direction, forgiveness], origin in world coordinates.
var _shots: Array = []


func _ready() -> void:
	_health = get_node("/root/Net").TEAM_HEALTH
	_build_world()
	_heroes = Node3D.new()
	_heroes.name = "Heroes"
	add_child(_heroes)
	_forest = ForestEnemies.new()
	_forest.role = Knight.Role.SERVER
	_forest.heroes_root = _heroes
	_forest.hit_grace = HIT_GRACE
	add_child(_forest)


## The village of the clients, without the life of it: it is only there to be bumped into.
func _build_world() -> void:
	var world := (load(VILLAGE) as PackedScene).instantiate()
	for child in world.get_children():
		if not child.name in SOLID_PARTS:
			child.free()
	add_child(world)
	# Nothing of it needs to run (fires, banners): it is only there to be bumped into.
	# (The bodies must stay in the tree's process: a disabled node leaves the physics world.)
	for node in world.find_children("*", "", true, false):
		if node.get_script() != null:
			node.set_process(false)
			node.set_physics_process(false)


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
	var hero := _heroes.get_node_or_null("Hero_%d" % id)
	if hero != null and position.is_finite():
		hero.global_position = global_position + position
		var net: Node = get_node("/root/Net")
		hero.lag = net.lag_of(id)
		hero.forgive = minf(net.BASE_FORGIVENESS + hero.lag, net.MAX_FORGIVENESS)


## The Gardien of player id started a parry at `time`.
func parry(id: int, time: float) -> void:
	var hero := _heroes.get_node_or_null("Hero_%d" % id)
	if hero == null or hero.hero_name != "Gardien":
		return
	hero.parry_time = time
	for knight in _forest.get_children():
		if knight.target() == hero:
			knight.judge_parry(time, hero.forgive)


## The Archer of player id lets go of an arrow at `time`, from `origin` along `direction`
## (in the coordinates of its own game).
func shot(id: int, time: float, origin: Vector3, direction: Vector3) -> void:
	var hero := _heroes.get_node_or_null("Hero_%d" % id)
	if hero == null or hero.hero_name != "Archer":
		return
	_shots.append([time, global_position + origin, direction, hero.forgive])


## An enemy struck a hero: the team loses a heart. With none left they all come back a little
## later (there is no defeat yet).
func lose_heart() -> void:
	if _health <= 0:
		return
	_health -= 1
	if _health == 0:
		_refill_at = get_node("/root/Net").server_time() + REFILL_TIME


func health() -> int:
	return _health


func knights() -> Array:
	return _forest.get_children()


func _physics_process(delta: float) -> void:
	var net: Node = get_node("/root/Net")
	var now: float = net.server_time()
	while not _shots.is_empty() and now >= float(_shots[0][0]) + SHOT_DELAY:
		var pending: Array = _shots.pop_front()
		for knight in _forest.get_children():
			knight.shot_at(pending[1], pending[2], pending[0], pending[3])
	if _health == 0 and now >= _refill_at:
		_health = net.TEAM_HEALTH
	_since += delta
	if _since >= SEND_INTERVAL:
		_since = 0.0
		net.send_knights(room_key, snapshot(), _health)


## The state of every knight, for the clients.
func snapshot() -> Array:
	var result: Array = []
	for knight in _forest.get_children():
		result.append(knight.snapshot(global_position))
	return result
