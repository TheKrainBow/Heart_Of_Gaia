extends Node
## Online play (autoload). One dedicated server (see server_main.gd) hosts any number
## of named rooms of up to MAX_PLAYERS players; the same script runs on the server and
## on the clients, so the RPCs line up.
##
## Client: create_room() / join_room() connect to the server and enter a room; the
## room's roster (who is there, which hero each one took) arrives in `roster` and the
## `roster_changed` signal. claim_hero() takes a hero (one player per hero); once it
## is confirmed the player goes to the village, sends its state with send_state() and
## its actions with send_event(); the others come back as `state_received` and
## `event_received`.
## Server: start_server() listens, the rooms live in memory and the server only relays:
## each client moves its own hero, nothing is simulated here.

## Someone entered or left the room, or took a hero.
signal roster_changed
## The server accepted create_room() / join_room().
signal room_entered(room: String)
## The connection or the room request failed; message is for the player.
signal room_failed(message: String)
## The open rooms: [{"name": String, "count": int, "heroes": [hero names taken]}].
signal rooms_listed(rooms: Array)
## claim_hero() answered: the hero is ours, or someone else was faster.
signal hero_claimed(hero: String)
signal hero_refused(hero: String, message: String)
## The connection to the server dropped while in a room.
signal connection_lost
signal state_received(
	peer_id: int, position: Vector3, velocity: Vector3, yaw: float, pitch: float, flags: int
)
signal event_received(peer_id: int, kind: String, data: Variant)

## The game server. Override with server_address (tests, a local server), or on the
## command line: godot -- --server host[:port].
const DEFAULT_SERVER := "gaia.maagosti.fr"
const DEFAULT_PORT := 7777
const MAX_PLAYERS := 3
const MAX_ROOMS := 20
const MAX_NAME_LENGTH := 16
const MAX_ROOM_LENGTH := 24
const CONNECT_TIMEOUT := 8.0
## The game's version, written next to the executable by the launcher's publishing
## (version.txt; for a server run from the sources, at the project root). Only the
## exact same version can join: the RPCs of another one do not line up. The exception
## is a build run from the sources (DEV_VERSION): it joins any server, so it can be
## tested against the live one (if the RPCs differ, its requests go unanswered).
const VERSION_FILE := "version.txt"
const DEV_VERSION := "dev"
## Seconds between two state packets sent by a player.
const SEND_INTERVAL := 0.05
## Bits of the state flags.
const FLAG_SPRINTING := 1
const FLAG_AIMING := 2
const FLAG_BACKWARDS := 4
const FLAG_ON_FLOOR := 8
## Heroes without which a game does not start (the minimum is two players).
const REQUIRED_HEROES: PackedStringArray = ["Gardien", "Archer"]
## Kinds of events a player can send (the server drops anything else).
const EVENT_KINDS: PackedStringArray = ["air_jump", "primary", "one_shot", "arrow"]

## True on the dedicated server.
var is_server := false
## This build's version ("dev" without version.txt); sent and checked at connection.
var game_version := _read_version()
## Where create_room() and join_room() connect to.
var server_address := DEFAULT_SERVER
## Name of the room we are in ("" when not in one) and its roster, in join order:
## [{"id": peer id, "name": player name, "hero": hero or "" while choosing}].
var room := ""
var roster: Array = []
## Shown once on the main menu after the connection was lost.
var notice := ""

# Client.
var _pending: Dictionary = {}
var _connect_timer: SceneTreeTimer
var _reply_timer: SceneTreeTimer
var _last_send := 0.0

# Server: room key -> {"name": String, "players": Array[int]}, and peer id ->
# {"name": String, "hero": String, "room": String (key)}.
var _rooms: Dictionary = {}
var _players: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	# Versions are compared in the authentication step, before any RPC: a peer that
	# never completes it (an older build, another version) is dropped after auth_timeout.
	var scene := multiplayer as SceneMultiplayer
	scene.auth_callback = _on_auth
	scene.peer_authenticating.connect(_on_peer_authenticating)
	var args := OS.get_cmdline_user_args()
	var at := args.find("--server")
	if at >= 0 and at + 1 < args.size():
		server_address = args[at + 1]


# --- Client ---------------------------------------------------------------------


## Connects to the server and creates the room (fails if the name is taken).
func create_room(room_name: String, player_name: String) -> void:
	_request(room_name, player_name, true)


## Connects to the server and joins the room (fails if it does not exist or is full).
func join_room(room_name: String, player_name: String) -> void:
	_request(room_name, player_name, false)


## Leaves the room and closes the connection (no effect when not connected).
func leave() -> void:
	_connect_timer = null
	_reply_timer = null
	_pending = {}
	room = ""
	roster = []
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_server = false
	_rooms.clear()
	_players.clear()


func in_room() -> bool:
	return not room.is_empty() and multiplayer.multiplayer_peer != null


func my_id() -> int:
	return multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 0


## Position of the local player in the roster (0 for the first to join): used to
## spread the players around the village spawn.
func my_slot() -> int:
	for i in roster.size():
		if int(roster[i]["id"]) == my_id():
			return i
	return 0


## Heroes a game needs and nobody has taken yet: it takes at least a Gardien and an Archer.
func missing_heroes() -> PackedStringArray:
	var missing: PackedStringArray = []
	for hero_name in REQUIRED_HEROES:
		if hero_owner(hero_name).is_empty():
			missing.append(hero_name)
	return missing


## Name of the player who took hero_name, or "" if it is free.
func hero_owner(hero_name: String) -> String:
	for entry: Dictionary in roster:
		if entry["hero"] == hero_name:
			return entry["name"]
	return ""


## Asks for hero_name; the answer is hero_claimed or hero_refused.
func claim_hero(hero_name: String) -> void:
	if in_room():
		_srv_claim.rpc_id(1, hero_name)


## Sends our state, at most SEND_INTERVAL apart (call it as often as you like).
func send_state(position: Vector3, velocity: Vector3, yaw: float, pitch: float, flags: int) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if not in_room() or now - _last_send < SEND_INTERVAL:
		return
	_last_send = now
	_srv_state.rpc_id(1, position, velocity, yaw, pitch, flags)


## Tells the other players of the room about an action (see EVENT_KINDS).
func send_event(kind: String, data: Variant = null) -> void:
	if in_room():
		_srv_event.rpc_id(1, kind, data)


func _request(room_name: String, player_name: String, create: bool) -> void:
	room_name = room_name.strip_edges()
	if room_name.is_empty():
		room_failed.emit("Entre le nom de la salle.")
		return
	var request := {"room": room_name, "name": player_name, "create": create}
	# Already connected (the room list was open): use the same connection.
	if _is_connected() and room.is_empty():
		_pending = request
		_send_pending()
	else:
		_connect(request)


## Asks the server for the open rooms (connecting first if needed); the answer is
## rooms_listed. Does nothing while a connection attempt is under way.
func fetch_rooms() -> void:
	if _is_connected():
		_srv_list.rpc_id(1)
	elif _pending.is_empty():
		_connect({"list": true})


## A server that runs another version of the game drops our requests without a word
## (the RPCs no longer match): tell the player instead of waiting for ever.
func _wait_for_reply() -> void:
	var timer := get_tree().create_timer(CONNECT_TIMEOUT)
	_reply_timer = timer
	timer.timeout.connect(
		func() -> void:
			if _reply_timer != timer:
				return
			_reply_timer = null
			_pending = {}
			room_failed.emit(
				"Le serveur ne répond pas : il n'a sans doute pas la même version du jeu."
			)
	)


## True once connected to the server (client side), in a room or not.
func _is_connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	# The default peer of a SceneTree is an offline one that reports being connected.
	return (
		peer is ENetMultiplayerPeer
		and not is_server
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
	)


## Opens the connection; request (a room request or {"list": true}) is sent once it is up.
func _connect(request: Dictionary) -> void:
	leave()
	var address := server_address.strip_edges()
	var host := address
	var port := DEFAULT_PORT
	if address.contains(":") and address.count(":") == 1:
		var parts := address.split(":")
		host = parts[0]
		port = int(parts[1])
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(host, port) != OK:
		room_failed.emit("Adresse invalide.")
		return
	multiplayer.multiplayer_peer = peer
	_pending = request
	var timer := get_tree().create_timer(CONNECT_TIMEOUT)
	_connect_timer = timer
	timer.timeout.connect(
		func() -> void:
			if _connect_timer == timer:
				_on_connection_failed()
	)


func _on_connected() -> void:
	_connect_timer = null
	_send_pending()


func _send_pending() -> void:
	_wait_for_reply()
	if _pending.has("room"):
		_srv_enter.rpc_id(1, _pending["create"], _pending["room"], _pending["name"])
	elif _pending.has("list"):
		_pending = {}
		_srv_list.rpc_id(1)


func _on_peer_authenticating(id: int) -> void:
	if not is_server:
		(multiplayer as SceneMultiplayer).send_auth(id, game_version.to_utf8_buffer())


## Server: a client's version, answered "ok" or with the server's version. Client: that
## answer.
func _on_auth(id: int, data: PackedByteArray) -> void:
	var scene := multiplayer as SceneMultiplayer
	var text := data.get_string_from_utf8()
	if is_server:
		if text == game_version or text == DEV_VERSION:
			scene.send_auth(id, "ok".to_utf8_buffer())
			scene.complete_auth(id)
		else:
			scene.send_auth(id, game_version.to_utf8_buffer())
			_log("%d refused: version %s" % [id, text.left(32)])
	elif text == "ok":
		scene.complete_auth(id)
	else:
		# Not from inside the callback: closing the peer there crashes the engine.
		_refused.call_deferred(text.left(32))


func _refused(server_version: String) -> void:
	leave()
	room_failed.emit(
		(
			"Le serveur est en version %s, ton jeu en %s : mets le jeu à jour avec le lanceur."
			% [server_version, game_version]
		)
	)


static func _read_version() -> String:
	var path := "res://" + VERSION_FILE
	if OS.has_feature("template"):
		path = OS.get_executable_path().get_base_dir().path_join(VERSION_FILE)
	if not FileAccess.file_exists(path):
		return DEV_VERSION
	var text := FileAccess.get_file_as_string(path).strip_edges()
	return text if not text.is_empty() else DEV_VERSION


func _on_connection_failed() -> void:
	leave()
	room_failed.emit("Connexion impossible. Vérifie l'adresse et que le serveur tourne.")


func _on_server_disconnected() -> void:
	var was_in_room := in_room()
	leave()
	if was_in_room:
		notice = "Connexion au serveur perdue."
		connection_lost.emit()


@rpc("authority", "call_remote", "reliable")
func _cli_enter_result(ok: bool, message: String, room_name: String) -> void:
	_reply_timer = null
	_pending = {}
	if not ok:
		room_failed.emit(message)
		return
	room = room_name
	room_entered.emit(room_name)


@rpc("authority", "call_remote", "reliable")
func _cli_rooms(rooms: Array) -> void:
	_reply_timer = null
	rooms_listed.emit(rooms)


@rpc("authority", "call_remote", "reliable")
func _cli_roster(new_roster: Array) -> void:
	roster = new_roster
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _cli_claim_result(ok: bool, hero_name: String, message: String) -> void:
	if ok:
		hero_claimed.emit(hero_name)
	else:
		hero_refused.emit(hero_name, message)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _cli_state(
	peer_id: int, position: Vector3, velocity: Vector3, yaw: float, pitch: float, flags: int
) -> void:
	state_received.emit(peer_id, position, velocity, yaw, pitch, flags)


@rpc("authority", "call_remote", "reliable")
func _cli_event(peer_id: int, kind: String, data: Variant) -> void:
	event_received.emit(peer_id, kind, data)


# --- Server ---------------------------------------------------------------------


## Listens on port. Returns OK, or the error of the server.
func start_server(port: int = DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, MAX_PLAYERS * MAX_ROOMS)
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	is_server = true
	_log("listening on port %d" % port)
	return OK


## Room keys currently open, with their player count (for tests and logs).
func room_summary() -> Dictionary:
	var summary := {}
	for key: String in _rooms:
		summary[_rooms[key]["name"]] = (_rooms[key]["players"] as Array).size()
	return summary


@rpc("any_peer", "call_remote", "reliable")
func _srv_list() -> void:
	if not is_server:
		return
	var rooms: Array = []
	for key: String in _rooms:
		var entry: Dictionary = _rooms[key]
		var heroes: Array = []
		for id: int in entry["players"]:
			if _players[id]["hero"] != "":
				heroes.append(_players[id]["hero"])
		rooms.append(
			{"name": entry["name"], "count": (entry["players"] as Array).size(), "heroes": heroes}
		)
	rooms.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0
	)
	_cli_rooms.rpc_id(multiplayer.get_remote_sender_id(), rooms)


@rpc("any_peer", "call_remote", "reliable")
func _srv_enter(create: bool, room_name: String, player_name: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if _players.has(id):
		return
	room_name = room_name.strip_edges().left(MAX_ROOM_LENGTH)
	player_name = player_name.strip_edges().left(MAX_NAME_LENGTH)
	if player_name.is_empty():
		player_name = "Joueur"
	var key := room_name.to_lower()
	var problem := _enter_problem(create, key, player_name)
	if not problem.is_empty():
		_cli_enter_result.rpc_id(id, false, problem, "")
		return
	if create:
		_rooms[key] = {"name": room_name, "players": []}
	var entry: Dictionary = _rooms[key]
	(entry["players"] as Array).append(id)
	_players[id] = {"name": player_name, "hero": "", "room": key}
	_log(
		"%s (%d) %s room '%s'" % [player_name, id, "created" if create else "joined", entry["name"]]
	)
	_cli_enter_result.rpc_id(id, true, "", entry["name"])
	_broadcast_roster(key)


## Why the player cannot create / join the room key ("" if they can).
func _enter_problem(create: bool, key: String, player_name: String) -> String:
	if key.is_empty():
		return "Nom de salle vide."
	if create:
		if _rooms.has(key):
			return "Une salle porte déjà ce nom."
		return "Le serveur est plein." if _rooms.size() >= MAX_ROOMS else ""
	return _join_problem(key, player_name)


## Why the player cannot join the existing room key ("" if they can).
func _join_problem(key: String, player_name: String) -> String:
	if not _rooms.has(key):
		return "Aucune salle ne porte ce nom."
	if (_rooms[key]["players"] as Array).size() >= MAX_PLAYERS:
		return "La salle est pleine (%d joueurs)." % MAX_PLAYERS
	for id: int in _rooms[key]["players"]:
		if str(_players[id]["name"]).to_lower() == player_name.to_lower():
			return "Un joueur de la salle porte déjà ce nom : choisis-en un autre."
	return ""


@rpc("any_peer", "call_remote", "reliable")
func _srv_claim(hero_name: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id):
		return
	var player: Dictionary = _players[id]
	if not hero_name in Game.HERO_SCENES:
		_cli_claim_result.rpc_id(id, false, hero_name, "Héros inconnu.")
		return
	if player["hero"] != "":
		_cli_claim_result.rpc_id(id, false, hero_name, "Tu as déjà choisi ton héros.")
		return
	for other_id: int in _rooms[player["room"]]["players"]:
		var other: Dictionary = _players[other_id]
		if other["hero"] == hero_name:
			_cli_claim_result.rpc_id(
				id, false, hero_name, "%s a déjà pris ce héros." % other["name"]
			)
			return
	player["hero"] = hero_name
	_log("%s (%d) took %s" % [player["name"], id, hero_name])
	_cli_claim_result.rpc_id(id, true, hero_name, "")
	_broadcast_roster(player["room"])


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _srv_state(position: Vector3, velocity: Vector3, yaw: float, pitch: float, flags: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id) or _players[id]["hero"] == "":
		return
	for other_id in _others(id):
		_cli_state.rpc_id(other_id, id, position, velocity, yaw, pitch, flags)


@rpc("any_peer", "call_remote", "reliable")
func _srv_event(kind: String, data: Variant) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _players.has(id) or not kind in EVENT_KINDS:
		return
	for other_id in _others(id):
		_cli_event.rpc_id(other_id, id, kind, data)


func _on_peer_disconnected(id: int) -> void:
	if not is_server or not _players.has(id):
		return
	var player: Dictionary = _players[id]
	var key: String = player["room"]
	_log("%s (%d) left" % [player["name"], id])
	_players.erase(id)
	(_rooms[key]["players"] as Array).erase(id)
	if (_rooms[key]["players"] as Array).is_empty():
		_log("room '%s' closed" % _rooms[key]["name"])
		_rooms.erase(key)
	else:
		_broadcast_roster(key)


## Ids of the other players of the sender's room.
func _others(id: int) -> Array:
	var result: Array = []
	for other_id: int in _rooms[_players[id]["room"]]["players"]:
		if other_id != id:
			result.append(other_id)
	return result


func _broadcast_roster(key: String) -> void:
	var list: Array = []
	for id: int in _rooms[key]["players"]:
		list.append({"id": id, "name": _players[id]["name"], "hero": _players[id]["hero"]})
	for id: int in _rooms[key]["players"]:
		_cli_roster.rpc_id(id, list)


func _log(text: String) -> void:
	print("[%s] %s" % [Time.get_time_string_from_system(), text])
