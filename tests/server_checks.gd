extends RefCounted
## Checks of the enemies as a server runs them (room_arena.gd) and as a client shows them
## (knight_puppet.gd), without a network: the arena is called directly.

const ARENA := preload("res://scripts/net/room_arena.gd")
const KNIGHT := preload("res://scripts/enemies/knight.gd")
const PUPPET := preload("res://scripts/enemies/knight_puppet.gd")
const SERVER_HERO := preload("res://scripts/net/server_hero.gd")

var root: Node
## Callable(condition: bool, message: String), the check of the test run.
var check: Callable


func _init(tree_root: Node, check_function: Callable) -> void:
	root = tree_root
	check = check_function


func _check(condition: bool, message: String) -> void:
	check.call(condition, message)


func _wait(seconds: float) -> void:
	await root.get_tree().create_timer(seconds).timeout


func check_all() -> void:
	print("Server")
	var net: Node = root.get_node("Net")
	var arena: Node3D = ARENA.new()
	arena.room_key = "test"
	arena.position = Vector3(1000.0, 0.0, 0.0)
	root.add_child(arena)
	await _wait(0.1)
	var solids := arena.find_children("*", "CollisionObject3D", true, false).size()
	_check(solids > 100, "server: the trees and the palisade are solid (%d)" % solids)
	var knights: Array = arena.knights()
	_check(knights.size() == 7, "server: the arena has its knights (%d)" % knights.size())
	_check(knights[0].role == KNIGHT.Role.SERVER, "server: the knights are the server's")
	_check(knights[0].find_child("AnimationPlayer", true, false) == null, "server: no model")
	arena.add_hero(7, "Gardien")
	arena.add_hero(8, "Archer")
	arena.move_hero(7, Vector3(4.0, 0.0, -46.0), Vector3.ZERO)
	arena.move_hero(8, Vector3(4.0, 0.0, -44.0), Vector3.ZERO)
	await _wait(1.5)
	var first: Node = knights[0]
	_check(first.state() != &"guard", "server: a knight wakes up near a hero (%s)" % first.state())
	await _wait(1.5)
	_check(first.state() != &"taunt", "server: the taunt ends by itself (%s)" % first.state())
	var snapshot: Array = arena.snapshot()
	var data: Array = snapshot[0]
	_check(snapshot.size() == 7 and data.size() == 7, "server: a snapshot per knight")
	_check(int(data[3]) == KNIGHT.STATES.find(first.state()), "server: the snapshot has its state")
	_check(
		absf(float(data[0]) - (first.global_position.x - 1000.0)) < 0.01,
		"server: positions are relative to the arena"
	)

	# The shield of the Gardien, on the clock of the server.
	var gardien: Node = arena.get_node("Heroes/Hero_7")
	gardien.parry_time = 10.0
	_check(gardien.guarding_at(10.2) and not gardien.guarding_at(10.6), "server: the shield")
	_check(not arena.get_node("Heroes/Hero_8").guarding_at(10.2), "server: only a Gardien guards")

	# A parry that reaches the server a little late still blocks the strike.
	first.set("_state", &"chase")
	first.set("_next_warn", 0.0)
	first.set("_target", gardien)
	first._begin_windup()
	arena.parry(7, first.strike_time() - 0.07)
	_check(first.get("_blocked_hits")[0], "server: a perfect parry blocks the strike")
	await _wait(0.1)

	# A shot of the Archer during the stun takes a life point, settled a little after.
	var now: float = net.server_time()
	first._stun(now)
	var aim_from: Vector3 = Vector3(
		first.global_position.x - 1000.0, 9.0, first.global_position.z + 0.5
	)
	var aim_to: Vector3 = first.global_position - arena.global_position + Vector3(0.0, 1.2, 0.0)
	arena.shot(8, now + 0.02, aim_from, (aim_to - aim_from).normalized())
	_check(first.global_position.y > -1.0, "server: the knights stand on the ground")
	_check(first.hp == 3, "server: the shot is not settled at once")
	await _wait(0.5)
	_check(first.hp == 2, "server: a shot during the stun costs a life point (%d)" % first.hp)
	arena.shot(7, now + 0.02, aim_from, (aim_to - aim_from).normalized())
	_check(arena.get("_shots").is_empty(), "server: only the Archer shoots")
	_check_aggro(arena)
	arena.remove_hero(8)
	_check(arena.get_node_or_null("Heroes/Hero_8") == null, "server: a hero leaves the arena")
	root.remove_child(arena)
	arena.free()
	check_puppet()
	check_kindness()


## A client shows what the snapshots say.
func check_puppet() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var puppet: CharacterBody3D = PUPPET.new()
	puppet.role = KNIGHT.Role.PUPPET
	holder.add_child(puppet)
	puppet.apply_snapshot([1.0, -2.0, 0.5, KNIGHT.STATES.find(&"chase"), 3, -10.0, 0])
	_check(puppet.position.distance_to(Vector3(1.0, 0.05, -2.0)) < 0.01, "puppet: placed")
	_check(not puppet.is_in_group(&"enemy"), "puppet: not an enemy of the local game")
	puppet.apply_snapshot([1.0, -2.0, 0.5, KNIGHT.STATES.find(&"stun"), 2, -10.0, 0])
	_check(puppet.hp == 2 and puppet.state() == &"stun", "puppet: life points and state")
	puppet.apply_snapshot([1.0, -2.0, 0.5, KNIGHT.STATES.find(&"dead"), 0, -10.0, 0])
	_check(puppet.state() == &"dead", "puppet: falls when the server says so")
	holder.queue_free()
	var guard := SERVER_HERO.new()
	_check(guard.hero() == guard, "server hero: is its own shield")
	guard.free()


## A slow connection is forgiven: a parry a little late or early is still perfect.
func check_kindness() -> void:
	_check(KNIGHT.verdict(0.1) == &"late", "kindness: 0.1 s late is late for a fast player")
	_check(KNIGHT.verdict(0.1, 0.08) == &"perfect", "kindness: forgiven to a slow one")
	_check(KNIGHT.verdict(-0.4, 0.08) == &"early", "kindness: but not by much")


## The Gardien takes most of the aggro: four knights fight him, the others rush the Archer.
func _check_aggro(arena: Node3D) -> void:
	for i in 6:
		var extra: CharacterBody3D = KNIGHT.new()
		extra.role = KNIGHT.Role.SERVER
		extra.heroes_root = arena.get_node("Heroes")
		arena.knights()[0].get_parent().add_child(extra)
		extra.global_position = (
			arena.get_node("Heroes/Hero_7").global_position + Vector3(2.0 + i, 0, 0)
		)
	var on_gardien := 0
	var on_archer := 0
	for knight in arena.knights():
		knight.set("_state", &"chase")
		knight.set("_target", null)
		knight.set("_target_until", -10.0)
	for knight in arena.knights():
		knight._update_target()
		if knight.target() == arena.get_node("Heroes/Hero_7"):
			on_gardien += 1
		elif knight.target() == arena.get_node("Heroes/Hero_8"):
			on_archer += 1
	_check(on_gardien == 4, "aggro: four knights fight the Gardien (%d)" % on_gardien)
	_check(on_archer > 0, "aggro: the others rush the Archer (%d)" % on_archer)
	_check(arena.health() <= 7, "team: the arena counts the hearts")
	arena.lose_heart()
	_check(arena.health() == 6 or arena.health() == 0, "team: a blow takes a heart")
