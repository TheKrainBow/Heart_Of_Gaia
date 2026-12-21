extends SceneTree
## Scripted client for trying a running server (see scripts/net/server_main.gd).
## godot --headless --path . -s res://tests/net_client.gd -- \
##   --address 127.0.0.1 --room Test --name Alice --create|--join --hero Archer
##   [--version 1.2.0] [--forest]
## Connects, enters the room, takes the hero, moves for a few seconds and prints what
## it sees (roster, the other players' states and events), then quits.

var _net  # The Net autoload (see server_main.gd on why it is not named directly)
var _hero := ""
var _seen_states := 0
var _seen_knights := 0
var _last_knights: Array = []
var _last_health := -1
var _seen_events: PackedStringArray = []


func _initialize() -> void:
	await process_frame
	_net = root.get_node("Net")
	var args := OS.get_cmdline_user_args()
	var room := _arg(args, "--room", "Test")
	var player_name := _arg(args, "--name", "Bot")
	_hero = _arg(args, "--hero", "")
	_net.server_address = _arg(args, "--address", "127.0.0.1")
	_net.game_version = _arg(args, "--version", _net.game_version)
	_net.room_entered.connect(func(r: String) -> void: print("ENTERED ", r))
	_net.room_failed.connect(
		func(m: String) -> void:
			print("FAILED ", m)
			quit(2)
	)
	_net.hero_claimed.connect(func(h: String) -> void: print("CLAIMED ", h))
	_net.hero_refused.connect(func(h: String, m: String) -> void: print("REFUSED ", h, ": ", m))
	_net.roster_changed.connect(func() -> void: print("ROSTER ", _net.roster))
	_net.state_received.connect(
		func(_id: int, _p: Vector3, _v: Vector3, _y: float, _pi: float, _f: int) -> void:
			_seen_states += 1
	)
	_net.knights_received.connect(
		func(snapshots: Array, health: int) -> void:
			_seen_knights += 1
			_last_knights = snapshots
			_last_health = health
	)
	_net.hit_received.connect(func(from: Vector3) -> void: print("HIT from ", from))
	_net.event_received.connect(
		func(id: int, kind: String, data: Variant) -> void:
			print("EVENT from ", id, ": ", kind, " ", data)
	)
	_net.rooms_listed.connect(
		func(rooms: Array) -> void:
			print("ROOMS ", rooms)
			quit(0)
	)
	if "--list" in args:
		_net.fetch_rooms()
		return
	if "--create" in args:
		_net.create_room(room, player_name)
	else:
		_net.join_room(room, player_name)
	_net.room_entered.connect(_after_enter)
	_net.hero_claimed.connect(_on_claimed)


func _after_enter(_room: String) -> void:
	if not _hero.is_empty():
		_net.claim_hero(_hero)
	if "--village" in OS.get_cmdline_user_args():
		await create_timer(float(_arg(OS.get_cmdline_user_args(), "--ticks", "40")) * 0.1).timeout
		quit(0)
		return
	for i in int(_arg(OS.get_cmdline_user_args(), "--ticks", "40")):
		await create_timer(0.1).timeout
		_net.send_state(
			Vector3(i * 0.1, 1.0, -46.0 if "--forest" in OS.get_cmdline_user_args() else 8.0),
			Vector3(1, 0, 0),
			0.0,
			0.0,
			_net.FLAG_ON_FLOOR
		)
		if i == 20:
			_net.send_event("air_jump")
	print("STATES SEEN ", _seen_states)
	print(
		"KNIGHTS SEEN ",
		_seen_knights,
		" first ",
		_last_knights.front() if not _last_knights.is_empty() else []
	)
	print("TEAM HEALTH ", _last_health)
	print("CLOCK OFFSET ", _net.server_time() - Time.get_ticks_msec() / 1000.0)
	quit(0)


## With --village the bot goes on to play in the village (the real player scene).
func _on_claimed(hero: String) -> void:
	if not "--village" in OS.get_cmdline_user_args():
		return
	root.get_node("Game").selected_hero = hero
	change_scene_to_file("res://scenes/world/village.tscn")


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback
