extends SceneTree
## Headless checks for the hero scenes.
## Run with: godot --headless --path . -s res://tests/run_tests.gd
## Exit code 0 when every check passes, 1 otherwise.

const HEROES := {
	"Gardien": "res://scenes/characters/gardien.tscn",
	"Archer": "res://scenes/characters/archer.tscn",
	"Barde": "res://scenes/characters/barde.tscn",
}
const REQUIRED_ANIMATIONS: PackedStringArray = ["Idle", "Walk", "Action", "Hit"]
const LOOPING_ANIMATIONS: PackedStringArray = [
	"Idle", "Walk", "moves/Run", "moves/AimHold", "moves/JumpFall"
]
## Hand-authored animations (library "moves") of each hero.
## Jump moves, every hero (running ones led by the left or the right leg).
const JUMP_MOVES: Array = [
	"JumpRise",
	"JumpDescend",
	"JumpFall",
	"JumpLand",
	"JumpRiseRunL",
	"JumpRiseRunR",
	"JumpDescendRunL",
	"JumpDescendRunR",
	"JumpLandRunL",
	"JumpLandRunR",
]
## The Gardien's air jump (a leap) reuses JumpRiseRunL.
const HERO_MOVES := {
	"Gardien": ["Run", "Parry"],
	"Archer": ["Run", "AimDraw", "AimHold", "Shoot", "JumpFlip"],
	"Barde": ["Run", "DrumHit", "JumpSpin"],
}
const AIR_RING := preload("res://scripts/vfx/air_ring.gd")
const SPIN_STREAKS := preload("res://scripts/vfx/spin_streaks.gd")
const SPEED_LINES := preload("res://scripts/vfx/speed_lines.gd")
const ARROW := preload("res://scripts/combat/arrow.gd")
const SOUND_BANK := preload("res://scripts/audio/sound_bank.gd")
const SOUND_FILES := preload("res://scripts/audio/sound_files.gd")
const PLAYGROUND := "res://scenes/world/playground.tscn"
const FOREST := "res://scenes/world/forest.tscn"
const VILLAGE := "res://scenes/world/village.tscn"
const HERO_SELECT := "res://scenes/ui/hero_select.tscn"
## Invisible walls of the forest, from its centre (m).
const FOREST_WALKABLE_HALF_SIZE := 78.5
const MIN_BONES := 19
## The archer has one bone more than the model: the bow string, added at import.
const MAX_BONES := 21
const LOD_END_METRES: Array = [12.0, 35.0, 0.0]
## Below this scale the arrow modelled in the archer's hand is hidden.
const ARROW_HIDDEN_BELOW := 0.01

var _failures := 0


func _initialize() -> void:
	for hero_name in HEROES:
		_check_hero(hero_name, HEROES[hero_name])
	await _check_archer_moves()
	await _check_gardien_parry()
	await _check_barde_drum()
	await _check_jump()
	await _check_air_jumps()
	await _check_player_moves()
	await _check_arrows()
	await _check_play_scenes()
	await _check_forest()
	await _check_village()
	await _check_settings_and_audio()
	await _check_net()
	# Let go of the sounds still playing, or quitting reports leaked streams.
	for player in root.get_node("Audio").get_children():
		(player as AudioStreamPlayer).stop()
		(player as AudioStreamPlayer).stream = null
	await _wait(0.3)
	if _failures == 0:
		print("ALL TESTS PASSED")
		quit(0)
	else:
		print("%d CHECK(S) FAILED" % _failures)
		quit(1)


## Start screen, playground and player: they load, and the player gets the chosen hero.
func _check_play_scenes() -> void:
	print("Play scenes")
	# The join page asks the server for rooms: never the real one from the tests.
	root.get_node("Net").server_address = "127.0.0.1:1"
	var menu := load(HERO_SELECT) as PackedScene
	var menu_instance: Node = menu.instantiate() if menu != null else null
	var title := load("res://scenes/ui/main_menu.tscn") as PackedScene
	var title_instance: Node = title.instantiate() if title != null else null
	_check(title_instance != null, "main menu scene instantiates")
	if title_instance != null:
		root.add_child(title_instance)
		await process_frame
		await process_frame
		_check(title_instance.page() == "home", "main menu: opens on the home page")
		# The real buttons, not just _show: a button bound too early once showed nothing.
		title_instance._host_button.pressed.emit()
		_check(title_instance.page() == "create", "main menu: Créer une salle opens its page")
		title_instance._show(title_instance._home)
		for button in title_instance.find_children("*", "Button", true, false):
			if (button as Button).text == "Rejoindre une salle":
				(button as Button).pressed.emit()
		_check(title_instance.page() == "join", "main menu: Rejoindre une salle opens its page")
		title_instance._show(title_instance._settings)
		_check(title_instance.page() == "settings", "main menu: settings page opens")
		title_instance._show(title_instance._join)
		_check(title_instance.page() == "join", "main menu: join page opens")
		root.remove_child(title_instance)
		title_instance.free()
	_check(menu_instance != null, "hero select scene instantiates")
	if menu_instance != null:
		root.add_child(menu_instance)
		await process_frame
		await process_frame
		var all_dark := true
		for hero_name in ["Gardien", "Archer", "Barde"]:
			all_dark = all_dark and menu_instance.light_weight(hero_name) == 0.0
		_check(all_dark, "hero select: no spotlight on any hero at first")
		menu_instance.hover("Archer")
		await _wait(0.6)
		_check(menu_instance.hovered_hero() == "Archer", "hero select: hovering picks the Archer")
		_check(
			menu_instance.light_weight("Archer") > 0.99, "hero select: hovered hero lit from above"
		)
		_check(
			(
				menu_instance.light_weight("Gardien") == 0.0
				and menu_instance.light_weight("Barde") == 0.0
			),
			"hero select: the others get no spotlight"
		)
		menu_instance.hover("Barde")
		await _wait(0.6)
		_check(
			menu_instance.light_weight("Archer") == 0.0,
			"hero select: light leaves the previous hero"
		)
		root.remove_child(menu_instance)
		menu_instance.free()

	var game = root.get_node("Game")
	game.selected_hero = "Archer"
	var playground := load(PLAYGROUND) as PackedScene
	_check(playground != null, "playground scene loads")
	if playground == null:
		return
	var level := playground.instantiate()
	root.add_child(level)
	# Nodes added during _initialize only get _ready on the next frame.
	await process_frame
	var player := level.find_child("Player", true, false) as CharacterBody3D
	_check(player != null, "playground contains a Player")
	if player != null:
		var visual := player.find_child("Visual", true, false)
		var hero: Node = null
		if visual != null and visual.get_child_count() > 0:
			hero = visual.get_child(0)
		_check(hero != null and hero.name == "Archer", "player loads the chosen hero (Archer)")
		_check(
			hero != null and hero.find_child("AnimationPlayer", true, false) != null,
			"chosen hero has an AnimationPlayer"
		)
	root.remove_child(level)
	level.free()
	game.selected_hero = game.DEFAULT_HERO


## Forest: the scatter fills it the same way every time, the landmarks stand inside
## the walls, and the player lands on the floor.
func _check_forest() -> void:
	print("Forest")
	var forest := load(FOREST) as PackedScene
	_check(forest != null, "forest scene loads")
	if forest == null:
		return
	var level := forest.instantiate()
	root.add_child(level)
	await process_frame
	var scatter := level.get_node("ForestScatter")
	var counts: Dictionary = scatter.counts()
	_check(counts["trees"] > 200, "forest has trees (%d)" % counts["trees"])
	_check(counts["props"] > 20, "forest has props (%d)" % counts["props"])
	_check(counts["ground"] > 1500, "forest has ground cover (%d)" % counts["ground"])
	scatter.regenerate()
	_check(scatter.counts() == counts, "same seed, same forest")
	var trees := level.find_child("Trees", true, false)
	var tree_bodies := trees.find_children("*", "StaticBody3D", true, false).size()
	_check(tree_bodies > 200, "trees have collisions (%d)" % tree_bodies)
	var outside: Array[String] = []
	for landmark: Node3D in level.get_node("Landmarks").get_children():
		for node in landmark.find_children("*_LOD0_*", "MeshInstance3D", true, false):
			var box := (
				(node as MeshInstance3D).global_transform * (node as MeshInstance3D).get_aabb()
			)
			var far := box.position.abs().max(box.end.abs())
			if maxf(far.x, far.z) > FOREST_WALKABLE_HALF_SIZE:
				outside.append(String(landmark.name))
				break
	_check(outside.is_empty(), "landmarks stand inside the walls %s" % [outside])
	var player := level.find_child("Player", true, false) as CharacterBody3D
	await _wait(0.8)
	var feet := player.global_position.y - 0.9
	_check(absf(feet) < 0.05, "player lands on the forest floor (feet at %.2f m)" % feet)
	root.remove_child(level)
	level.free()


## The LOD scale applied to a mesh by the Settings autoload (1 if it has not seen it yet).
func _lod_scale_of(mesh: MeshInstance3D) -> float:
	return root.get_node("Settings").lod_scale if mesh.has_meta(&"settings_lod_base") else 1.0


func _check_settings_and_audio() -> void:
	print("Settings and audio")
	var settings := root.get_node("Settings")
	var level := (load(FOREST) as PackedScene).instantiate()
	root.add_child(level)
	await process_frame
	var sun := level.get_node("Sun") as DirectionalLight3D
	_check(sun.shadow_enabled, "shadows on by default")
	settings.shadows = false
	settings.apply()
	_check(not sun.shadow_enabled, "shadows setting turns the sun shadows off")
	settings.shadows = true
	settings.apply()
	_check(sun.shadow_enabled, "shadows setting turns them back on")
	var lod_meshes := level.find_children("*_LOD1_*", "MeshInstance3D", true, false)
	_check(not lod_meshes.is_empty(), "forest has LOD1 meshes")
	var mesh := lod_meshes[0] as MeshInstance3D
	var before := mesh.visibility_range_begin
	settings.lod_scale = settings.lod_scale * 2.0
	settings.apply()
	_check(
		is_equal_approx(mesh.visibility_range_begin, before * 2.0),
		"LOD distance setting scales ranges"
	)
	settings.lod_scale = settings.lod_scale / 2.0
	settings.apply()
	_check(
		is_equal_approx(mesh.visibility_range_begin, before), "LOD distance setting restores ranges"
	)
	for bus_name in ["Effets", "Ambiance"]:
		_check(AudioServer.get_bus_index(bus_name) >= 0, "audio bus %s exists" % bus_name)

	var bank := SOUND_BANK.build_all()
	for sound in [&"step", &"jump", &"land", &"air_jump", &"bow", &"block", &"drum_hit"]:
		_check(bank.has(sound) and not bank[sound].is_empty(), "sound %s exists" % sound)
	var files := SOUND_FILES.load_all()
	for sound in [
		&"step",
		&"jump",
		&"land",
		&"air_jump",
		&"bow",
		&"nock",
		&"arrow_impact",
		&"block",
		&"drum_hit"
	]:
		_check(files.has(sound), "recorded sound %s loads" % sound)
	var starts_inside := true
	for sound in files:
		for variant in files[sound]:
			var length: float = (variant["stream"] as AudioStream).get_length()
			starts_inside = starts_inside and variant["start"] < length * 0.9
	_check(starts_inside, "recorded sounds start before their end")
	var loop := SOUND_BANK.drum_loop()
	_check(
		is_equal_approx(float(loop.loop_end) / loop.mix_rate, 60.0 / 65.0),
		"background drum loop lasts one beat at 65 BPM"
	)

	# The player starts the drum; the pause menu pauses the game.
	var conductor := root.get_node("Conductor")
	_check(conductor.is_running(), "background drum plays in the forest")
	var menu := level.find_child("PauseMenu", true, false)
	if menu == null:
		for child in level.find_child("Player", true, false).get_children():
			if child is CanvasLayer and child.has_method("toggle"):
				menu = child
	_check(menu != null, "player has a pause menu")
	if menu != null:
		menu.toggle()
		_check(paused and menu.is_open(), "Escape menu pauses the game")
		menu.toggle()
		_check(not paused and not menu.is_open(), "closing the menu resumes the game")
	root.remove_child(level)
	level.free()
	_check(not conductor.is_running(), "background drum stops when the level ends")


## Village: the hub of the runs. Pieces of the kit stand in it, dense forest around, and
## an invisible ring keeps the player inside.
func _check_village() -> void:
	print("Village")
	var packed := load(VILLAGE) as PackedScene
	_check(packed != null, "village scene loads")
	if packed == null:
		return
	var level := packed.instantiate()
	root.add_child(level)
	await process_frame
	var landmarks := level.get_node("Landmarks")
	var houses := landmarks.find_children("Cabane_*", "Node3D", false, false).size()
	_check(houses >= 3, "village has houses (%d)" % houses)
	_check(landmarks.get_node_or_null("Gate") != null, "village has the gate of the runs")
	var fires := level.find_children("Fire", "Node3D", true, false).size()
	_check(fires >= 5, "fire and lanterns give light (%d)" % fires)
	var counts: Dictionary = level.get_node("ForestScatter").counts()
	_check(counts["trees"] > 400, "dense forest around the village (%d trees)" % counts["trees"])
	await physics_frame
	await physics_frame
	var space := (level as Node3D).get_world_3d().direct_space_state
	for angle in [0.0, 1.3, 2.6, 3.9, 5.2]:
		var direction := Vector3(sin(angle), 0.0, cos(angle))
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(0.0, 1.0, 2.0), Vector3(0.0, 1.0, 2.0) + direction * 60.0
		)
		var hit := space.intersect_ray(query)
		_check(
			(
				(not hit.is_empty())
				and Vector3(hit["position"]).distance_to(Vector3(0.0, 1.0, 2.0)) < 45.0
			),
			"something blocks the way out of the village (direction %.1f)" % angle
		)
	var gate_query := PhysicsRayQueryParameters3D.create(
		Vector3(0.0, 1.0, -30.0), Vector3(0.0, 1.0, -60.0)
	)
	_check(space.intersect_ray(gate_query).is_empty(), "the gate is open: nothing blocks the trail")
	var guards := level.get_node("ForestEnemies").get_children()
	_check(guards.size() >= 4, "knights guard the forest beyond the gate (%d)" % guards.size())
	for guard in guards:
		_check(
			(
				(guard as Node3D).position.z < -45.0
				and guard.find_child("AnimationPlayer", true, false) != null
			),
			"%s stands in the forest, with its animations" % guard.name
		)
	await _check_knight_rhythm(level)
	var fence := landmarks.find_children("Palisade_*", "Node3D", false, false).size()
	_check(fence > 50, "a palisade closes the whole circle (%d pieces)" % fence)
	var wall_top := 0.0
	for shape in landmarks.get_node("Bounds").get_children():
		wall_top = maxf(
			wall_top,
			shape.position.y + ((shape as CollisionShape3D).shape as BoxShape3D).size.y * 0.5
		)
	_check(
		wall_top >= 15.0, "invisible walls along the fence are too tall to jump (%.0f m)" % wall_top
	)
	var specials := level.get_tree().get_nodes_in_group(&"npc_special")
	var special_ids: Array = specials.map(func(npc: Node) -> String: return npc.npc_id)
	special_ids.sort()
	_check(
		special_ids == ["alchimiste", "forgeron", "mage", "tavernier"],
		"the four workshops have their villager %s" % [special_ids]
	)
	var life := level.get_node("VillageLife")
	var waited := 0.0
	while not life.is_baked() and waited < 15.0:
		await _wait(0.25)
		waited += 0.25
	_check(life.is_baked(), "the navigation mesh of the village is baked (%.1f s)" % waited)
	_check(life.walkers().size() >= 8, "villagers walk around (%d)" % life.walkers().size())
	var children: Array = life.walkers().filter(func(npc: Node) -> bool: return npc.kind == "child")
	_check(not children.is_empty(), "children live in the village")
	if not children.is_empty():
		var anim: AnimationPlayer = children[0].find_child("AnimationPlayer", true, false)
		_check(anim != null and anim.has_animation(&"Wave"), "children can wave (coucou)")
		for clip in [&"Idle", &"Walk", &"Talk", &"Action"]:
			_check(anim != null and anim.has_animation(clip), "villagers have the clip %s" % clip)
	var last: Dictionary = {}
	var travelled: Dictionary = {}
	for npc in life.walkers():
		last[npc] = npc.global_position
		travelled[npc] = 0.0
	for _step in 40:
		await _wait(0.5)
		for npc in life.walkers():
			travelled[npc] += npc.global_position.distance_to(last[npc])
			last[npc] = npc.global_position
	var moved := 0
	var busy := 0
	for npc in life.walkers():
		if travelled[npc] > 1.0:
			moved += 1
		if npc.is_chatting() or npc.state() == &"walk":
			busy += 1
	_check(moved >= 3, "villagers move around the village (%d moved)" % moved)
	for npc in life.walkers():
		_check(
			Vector2(npc.global_position.x, npc.global_position.z).length() < 38.0,
			"%s stays inside the fence" % npc.name
		)
	var grass := level.get_node("GrassField")
	_check(grass.clump_count() > 3000, "grass grows everywhere (%d clumps)" % grass.clump_count())
	var settings := root.get_node("Settings")
	settings.terrain_quality = 0
	settings.apply()
	var low: int = grass.clump_count()
	settings.terrain_quality = 2
	settings.apply()
	_check(
		grass.clump_count() > low * 2,
		"terrain quality changes the grass amount (%d to %d)" % [low, grass.clump_count()]
	)
	var player := level.find_child("Player", true, false) as CharacterBody3D
	await _wait(0.8)
	_check(absf(player.global_position.y - 0.9) < 0.05, "player lands in the village")
	root.remove_child(level)
	level.free()


## Instantiates a hero scene in the tree and waits until its AnimationTree runs.
func _spawn_hero(path: String) -> Node3D:
	var hero := (load(path) as PackedScene).instantiate() as Node3D
	root.add_child(hero)
	await process_frame
	await process_frame
	return hero


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _arrow_scale(hero: Node3D) -> float:
	var skeleton := hero.find_child("Skeleton3D", true, false) as Skeleton3D
	return skeleton.get_bone_pose_scale(skeleton.find_bone("hand_R")).x


## Archer: no arrow by default; right click draws and holds; left click shoots.
func _check_archer_moves() -> void:
	print("Archer moves")
	var hero := await _spawn_hero(HEROES["Archer"])
	var skeleton := hero.find_child("Skeleton3D", true, false) as Skeleton3D
	var string_bone := skeleton.find_bone("bowstring")
	var string_rest := skeleton.get_bone_rest(string_bone).origin
	_check(hero.find_child("AnimationTree", true, false) != null, "archer has an AnimationTree")
	_check(_arrow_scale(hero) < ARROW_HIDDEN_BELOW, "no arrow in hand by default")

	hero.set_aiming(true)
	await _wait(0.8)
	_check(hero.aim_state() == "Hold", "aiming reaches Hold (found %s)" % hero.aim_state())
	_check(_arrow_scale(hero) > 0.9, "arrow in hand while aiming")
	var pulled := skeleton.get_bone_pose_position(string_bone).distance_to(string_rest)
	_check(pulled > 0.3, "bow string drawn while aiming (%.2f m)" % pulled)

	hero.primary_action()
	await _wait(0.1)
	_check(hero.aim_state() == "Shoot", "left click shoots (found %s)" % hero.aim_state())
	_check(_arrow_scale(hero) < ARROW_HIDDEN_BELOW, "arrow gone right after the shot")
	await _wait(0.9)
	_check(hero.aim_state() == "Hold", "next arrow nocked after the shot")

	hero.set_aiming(false)
	await _wait(0.4)
	_check(_arrow_scale(hero) < ARROW_HIDDEN_BELOW, "no arrow in hand after aiming")
	hero.queue_free()
	await process_frame


## Gardien: a parry guards for a limited time only, even if clicked again.
func _check_gardien_parry() -> void:
	print("Gardien parry")
	var hero := await _spawn_hero(HEROES["Gardien"])
	var skeleton := hero.find_child("Skeleton3D", true, false) as Skeleton3D
	var thigh := skeleton.find_bone("thigh_R")
	var idle_thigh := skeleton.get_bone_pose_rotation(thigh)
	_check(not hero.is_guarding(), "not guarding by default")
	hero.primary_action()
	await _wait(0.2)
	_check(hero.is_guarding(), "guarding during the parry")
	var stance := rad_to_deg(idle_thigh.angle_to(skeleton.get_bone_pose_rotation(thigh)))
	_check(stance > 10.0, "parry moves the legs too (thigh turned %.0f deg)" % stance)
	_check(hero.move_speed_scale() < 0.5, "hero nearly rooted while parrying")
	hero.primary_action()
	await _wait(0.6)
	_check(not hero.is_guarding(), "guard ends by itself (cannot be held)")
	_check(hero.move_speed_scale() == 1.0, "full speed back after the parry")
	hero.queue_free()
	await process_frame


## Barde: left click strikes the drum once.
func _check_barde_drum() -> void:
	print("Barde drum")
	var hero := await _spawn_hero(HEROES["Barde"])
	var hits := [0]
	hero.drum_hit.connect(func() -> void: hits[0] += 1)
	hero.primary_action()
	await _wait(0.1)
	_check(hero.is_gesture_playing(), "drum stroke plays")
	await _wait(0.5)
	_check(hits[0] == 1, "one drum hit per click (found %d)" % hits[0])
	hero.queue_free()
	await process_frame


## Jump: rise while going up, fall past the apex, landing on touching the ground.
func _check_jump() -> void:
	print("Jump")
	var hero := await _spawn_hero(HEROES["Barde"])
	hero.set_airborne(true, 6.0)
	_check(hero.air_state() == "rise", "jumping plays the rise (found %s)" % hero.air_state())
	_check(hero.jump_run_amount() < 0.01, "standing still: standing jump")
	await _wait(0.3)
	hero.set_airborne(true, -2.0)
	_check(
		hero.air_state() == "descend", "past the apex, the descent (found %s)" % hero.air_state()
	)
	await _wait(0.5)
	hero.set_airborne(true, -5.0)
	_check(hero.air_state() == "descend", "a plain jump stays in the descent")
	await _wait(0.6)
	hero.set_airborne(true, -9.0)
	_check(hero.air_state() == "fall", "long fall loop after 1 s (found %s)" % hero.air_state())
	hero.set_airborne(false, 0.0)
	# The one-shot request is taken at the next tree update.
	await process_frame
	await process_frame
	_check(hero.air_state() == "ground", "back on the ground")
	_check(hero.is_landing(), "landing plays")
	await _wait(0.5)
	hero.set_airborne(true, 6.0, 9.0)
	_check(hero.jump_run_amount() > 0.99, "sprinting: running jump")
	var first: String = hero.jump_front()
	hero.set_airborne(false, 0.0, 9.0)
	hero.set_airborne(true, 6.0, 9.0)
	_check(hero.jump_front() != first, "not running: the leading leg alternates")
	hero.set_airborne(false, 0.0, 0.0)
	# Stepping off a small bump: no fall shown before fall_delay.
	hero.set_airborne(true, 0.0)
	_check(hero.air_state() == "ground", "no fall for a tiny drop")
	hero.set_airborne(false, 0.0)
	hero.queue_free()
	await process_frame


## Air jump of each hero, checked halfway through its move, then after it.
## Archer: front flip (upside down). Gardien: forward leap, no turn, low. Barde:
## spin on itself (upright, turned around), higher, with speed streaks.
func _check_air_jumps() -> void:
	print("Air jumps")
	var archer := await _start_air_jump("Archer")
	var up: Vector3 = archer.transform.basis.y
	_check(archer.is_air_jumping() and up.y < -0.5, "Archer: mid-flip upside down (up %s)" % up)
	await _end_air_jump(archer)

	var gardien := await _start_air_jump("Gardien")
	_check(
		gardien.is_air_jumping() and gardien.transform.is_equal_approx(Transform3D.IDENTITY),
		"Gardien: leap without turning"
	)
	var gardien_speeds: Vector2 = gardien.air_jump_speeds()
	_check(gardien_speeds.x > gardien_speeds.y, "Gardien: leap more forward than up")
	await _end_air_jump(gardien)

	var barde := await _start_air_jump("Barde")
	up = barde.transform.basis.y
	var front: Vector3 = barde.transform.basis.z
	_check(
		barde.is_air_jumping() and up.y > 0.99 and front.z < 0.9,
		"Barde: spins upright around itself (front %s)" % front
	)
	_check(_count_children(barde, SPIN_STREAKS) == 1, "Barde: speed streaks while spinning")
	var archer_up: float = archer.air_jump_speeds().y
	_check(barde.air_jump_speeds().y > archer_up, "Barde: air jump higher than the Archer's")
	await _end_air_jump(barde)
	for hero in [archer, gardien, barde]:
		hero.queue_free()
	await process_frame


## Spawns hero_name, jumps, air jumps, and waits half its move.
func _start_air_jump(hero_name: String) -> Node3D:
	var hero := await _spawn_hero(HEROES[hero_name])
	hero.set_airborne(true, 6.0)
	await _wait(0.3)
	hero.air_jump()
	_check(
		hero.air_state() == "air_jump",
		"%s: air jump plays its move (found %s)" % [hero_name, hero.air_state()]
	)
	await _wait(hero.air_jump_duration * 0.5)
	return hero


## Waits for the end of the air jump; checks the descent, then a landing mid-move.
func _end_air_jump(hero: Node3D) -> void:
	await _wait(hero.air_jump_duration * 0.5 + 0.1)
	hero.set_airborne(true, -1.0)
	_check(not hero.is_air_jumping(), "%s: air jump ends by itself" % hero.name)
	_check(hero.transform.is_equal_approx(Transform3D.IDENTITY), "%s: upright after" % hero.name)
	_check(hero.air_state() == "descend", "%s: descent after the air jump" % hero.name)
	hero.air_jump()
	await _wait(0.1)
	hero.set_airborne(false, 0.0)
	_check(
		not hero.is_air_jumping() and hero.transform.is_equal_approx(Transform3D.IDENTITY),
		"%s: landing during the air jump puts the hero upright" % hero.name
	)


## Player in the playground: walks up a 0.5 m step; in the air, keeps its momentum
## and turns it with the move keys (air strafe) without gaining speed.
func _check_player_moves() -> void:
	print("Player moves")
	var level := (load(PLAYGROUND) as PackedScene).instantiate()
	root.add_child(level)
	await process_frame
	var player := level.find_child("Player", true, false) as CharacterBody3D
	# Step1: top at y 0.5, from x 3.5 to 6.5, z -4.5 to -1.5. The camera yaw is 0:
	# move_right goes toward +x.
	player.global_position = Vector3(1.5, 1.0, -3.0)
	await _wait(0.3)
	Input.action_press("move_right")
	await _wait(0.6)
	Input.action_release("move_right")
	await _wait(0.2)
	var feet := player.global_position.y - 0.9
	_check(absf(feet - 0.5) < 0.05, "walks up onto the 0.5 m step (feet at %.2f m)" % feet)

	# Thrown from above the ground so the first tick is already airborne.
	player.global_position = Vector3(-10.0, 3.0, 10.0)
	await physics_frame
	await physics_frame
	player.velocity = Vector3(0.0, 2.0, -5.5)
	await _wait(0.2)
	var coasting := Vector2(player.velocity.x, player.velocity.z).length()
	_check(coasting > 5.0, "keeps its momentum in the air (%.1f m/s)" % coasting)
	Input.action_press("move_right")
	await _wait(0.3)
	Input.action_release("move_right")
	var air := Vector2(player.velocity.x, player.velocity.z)
	_check(air.x > 2.0, "strafing in the air steers (%.1f m/s sideways)" % air.x)
	_check(air.length() < 5.6, "air strafe does not gain speed (%.1f m/s)" % air.length())

	# Air jump (the Gardien by default: a forward leap): once per time in the air,
	# with an air ring at the feet that moves along with them.
	player.global_position = Vector3(-10.0, 4.0, 10.0)
	player.velocity = Vector3.ZERO
	await _wait(0.15)
	var rings_before := _count_children(level, AIR_RING)
	_press_jump()
	await physics_frame
	await physics_frame
	var leap := Vector2(player.velocity.x, player.velocity.z).length()
	_check(player.velocity.y > 3.0, "jump in the air goes up (%.1f m/s)" % player.velocity.y)
	_check(leap > 5.0, "Gardien's air jump throws forward (%.1f m/s)" % leap)
	_check(_count_children(level, AIR_RING) == rings_before + 1, "air jump forms an air ring")
	var lines := _find_child_with_script(player, SPEED_LINES) as CPUParticles3D
	_check(lines != null and lines.emitting, "speed lines during the Gardien's leap")
	await _wait(0.1)
	var ring := _find_child_with_script(level, AIR_RING) as Node3D
	if ring != null:
		var offset := ring.global_position - player.global_position
		var apart := Vector2(offset.x, offset.z).length()
		# Ring moves per frame, body per physics tick: up to a tick apart (~0.2 m).
		_check(apart < 0.3, "air ring stays under the feet (%.2f m apart)" % apart)
	await _wait(0.1)
	var before_second := player.velocity.y
	_press_jump()
	await physics_frame
	await physics_frame
	_check(player.velocity.y < before_second, "only one air jump (%.1f m/s)" % player.velocity.y)
	await _wait(1.5)
	_check(player.is_on_floor(), "back on the ground")
	_check(_count_children(level, AIR_RING) == rings_before, "air ring fades away")
	_check(lines != null and not lines.emitting, "no speed lines once landed")

	# No speed lines when sprinting.
	player.global_position = Vector3(-10.0, 1.0, 10.0)
	player.velocity = Vector3.ZERO
	await _wait(0.2)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _wait(0.5)
	_check(lines != null and not lines.emitting, "no speed lines when sprinting")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	root.remove_child(level)
	level.free()


## Archer's arrows: the release is signalled; an arrow flies to its target and
## sticks into the scenery (the pillar), then stays there.
func _check_arrows() -> void:
	print("Arrows")
	var hero := await _spawn_hero(HEROES["Archer"])
	var released := [0]
	hero.arrow_released.connect(func() -> void: released[0] += 1)
	hero.set_aiming(true)
	await _wait(0.8)
	hero.primary_action()
	_check(released[0] == 1, "a shot releases one arrow (found %d)" % released[0])
	var origin: Vector3 = hero.arrow_origin()
	_check(origin.y > 0.8, "arrow leaves from the bow hand (%.2f m up)" % origin.y)
	hero.queue_free()

	var level := (load(PLAYGROUND) as PackedScene).instantiate()
	root.add_child(level)
	await process_frame
	# Pillar: 1.5 m wide box centred at (-6, 2, -6); its +z face is at z = -5.25.
	var target := Vector3(-6.0, 2.0, -5.25)
	var arrow := ARROW.new()
	arrow.velocity = ARROW.launch_velocity(Vector3(-6.0, 1.5, 8.0), target, 55.0, arrow.gravity)
	level.add_child(arrow)
	arrow.global_position = Vector3(-6.0, 1.5, 8.0)
	await _wait(0.6)
	_check(arrow.is_stuck(), "arrow sticks into the pillar")
	var miss := arrow.global_position.distance_to(target)
	_check(miss < 0.25, "arrow stuck where it was aimed (%.2f m off)" % miss)
	_check(arrow.global_position.z < -5.25, "the tip sinks into the pillar")
	_check(arrow.get_parent().name == "Pillar", "arrow follows the body it hit")
	var stuck_at := arrow.global_position
	await _wait(0.3)
	_check(arrow.global_position == stuck_at, "stuck arrow stays put")
	root.remove_child(level)
	level.free()


func _press_jump() -> void:
	var press := InputEventAction.new()
	press.action = "jump"
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventAction.new()
	release.action = "jump"
	Input.parse_input_event(release)


## Children of node running script.
func _count_children(node: Node, script: Script) -> int:
	var count := 0
	for child in node.get_children():
		if child.get_script() == script:
			count += 1
	return count


func _find_child_with_script(node: Node, script: Script) -> Node:
	for child in node.get_children():
		if child.get_script() == script:
			return child
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("  OK    ", message)
	else:
		print("  FAIL  ", message)
		_failures += 1


func _check_hero(hero_name: String, path: String) -> void:
	print("Hero: ", hero_name)
	var packed := load(path) as PackedScene
	_check(packed != null, "scene loads (%s)" % path)
	if packed == null:
		return

	var instance := packed.instantiate()
	root.add_child(instance)
	_check(instance != null, "scene instantiates")

	var player := instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_check(player != null, "AnimationPlayer present")
	if player != null:
		_check_animations(player)

	# _ready (which adds the library to the player) only runs next frame: read the export.
	var moves := instance.get("moves") as AnimationLibrary
	_check(moves != null, "moves library assigned")
	if moves != null:
		for anim_name in HERO_MOVES[hero_name] + JUMP_MOVES:
			var anim := moves.get_animation(anim_name) if moves.has_animation(anim_name) else null
			_check(anim != null, "move exists: %s" % anim_name)
			if anim != null:
				var looping: bool = ("moves/" + anim_name) in LOOPING_ANIMATIONS
				_check(
					(anim.loop_mode == Animation.LOOP_LINEAR) == looping,
					"move %s %s" % [anim_name, "loops" if looping else "plays once"]
				)

	var skeleton := instance.find_child("Skeleton3D", true, false) as Skeleton3D
	_check(skeleton != null, "Skeleton3D present")
	if skeleton != null:
		var bones := skeleton.get_bone_count()
		_check(
			bones >= MIN_BONES and bones <= MAX_BONES,
			"bone count in [%d, %d] (found %d)" % [MIN_BONES, MAX_BONES, bones]
		)
		if hero_name == "Archer":
			_check(skeleton.find_bone("bowstring") >= 0, "archer has a bowstring bone")

	var meshes: Array[MeshInstance3D] = []
	_collect_lod_meshes(instance, meshes)
	for lod in range(LOD_END_METRES.size()):
		var tag := "_LOD%d_" % lod
		var count := 0
		for mesh in meshes:
			if String(mesh.name).contains(tag):
				count += 1
				_check(
					is_equal_approx(
						mesh.visibility_range_end, LOD_END_METRES[lod] * _lod_scale_of(mesh)
					),
					(
						"%s visibility_range_end is %s x the LOD scale"
						% [mesh.name, LOD_END_METRES[lod]]
					)
				)
		_check(count > 0, "LOD%d has meshes (found %d)" % [lod, count])

	root.remove_child(instance)
	instance.free()


func _check_animations(player: AnimationPlayer) -> void:
	for anim_name in REQUIRED_ANIMATIONS:
		_check(player.has_animation(anim_name), "animation exists: %s" % anim_name)
		if not player.has_animation(anim_name):
			continue
		var expected := (
			Animation.LOOP_LINEAR if anim_name in LOOPING_ANIMATIONS else Animation.LOOP_NONE
		)
		_check(
			player.get_animation(anim_name).loop_mode == expected,
			(
				"loop mode of %s is %s"
				% [anim_name, "linear" if expected == Animation.LOOP_LINEAR else "none"]
			)
		)


func _collect_lod_meshes(node: Node, into: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and String(node.name).contains("_LOD"):
		into.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_lod_meshes(child, into)


## Online lobby and the other players' puppets (no server: an offline peer stands in).
func _check_net() -> void:
	print("Net")
	var net = root.get_node("Net")
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	net.room = "Test"
	net.roster = [
		{"id": 5, "name": "Alice", "hero": "Archer"},
		{"id": 6, "name": "Bob", "hero": ""},
	]
	var lobby := (load(HERO_SELECT) as PackedScene).instantiate()
	root.add_child(lobby)
	await process_frame
	_check(lobby._taken.get("Archer") == "Alice", "lobby: the Archer shows as taken by Alice")
	_check(not lobby._taken.has("Barde"), "lobby: the Barde is free")
	lobby.hover("Archer")
	lobby._select("Archer")
	await _wait(0.6)
	_check(lobby.light_weight("Archer") < 0.5, "lobby: a taken hero is only dimly lit")
	_check("Alice" in lobby._status_label.text, "lobby: choosing a taken hero says who has it")
	net.roster = [{"id": 5, "name": "Alice", "hero": ""}]
	net.roster_changed.emit()
	_check(lobby._taken.is_empty(), "lobby: a hero is free again once its player leaves")
	root.remove_child(lobby)
	lobby.free()

	var puppet := Node3D.new()
	puppet.set_script(load("res://scripts/net/remote_player.gd"))
	puppet.setup(5, "Alice", "Archer")
	root.add_child(puppet)
	await process_frame
	puppet.apply_state(Vector3(2, 1, 3), Vector3(5, 0, 0), 1.0, 0.0, net.FLAG_ON_FLOOR)
	await process_frame
	await _wait(0.5)
	_check(puppet.global_position.distance_to(Vector3(2.75, 1, 3)) < 1.0, "puppet: follows state")
	_check(
		absf(angle_difference(puppet.rotation.y, 1.0)) < 0.1, "puppet: faces the received direction"
	)
	_check(puppet.find_child("Skeleton3D", true, false) != null, "puppet: has its hero")
	puppet.apply_event("air_jump", null)
	puppet.apply_event("arrow", [Vector3(0, 1, 0), Vector3(0, 0, -10)])
	await process_frame
	root.remove_child(puppet)
	puppet.free()
	net.roster = [{"id": 5, "name": "Alice", "hero": "Archer"}]
	_check(net.missing_heroes() == PackedStringArray(["Gardien"]), "net: a Gardien is missing")
	net.roster.append({"id": 6, "name": "Bob", "hero": "Gardien"})
	_check(net.missing_heroes().is_empty(), "net: Gardien and Archer make a game")
	net.leave()
	_check(not net.in_room(), "net: leaving closes the room")


## The knight's attack pattern: red pulse, strike on the next drum, verdict on a parry.
func _check_knight_rhythm(level: Node) -> void:
	var knight_script := load("res://scripts/enemies/knight.gd")
	_check(
		knight_script.verdict(-0.4) == &"early",
		"a parry planted 0.4 s before the strike is too early"
	)
	_check(
		knight_script.verdict(-0.05) == &"perfect",
		"a parry planted just before the strike is perfect"
	)
	_check(knight_script.verdict(0.0) == &"perfect", "a parry planted on the strike is perfect")
	_check(
		knight_script.verdict(0.2) == &"late", "a parry planted 0.2 s after the strike is too late"
	)
	var knight: Node = level.get_node("ForestEnemies").get_child(0)
	_check_knight_swing_speed(knight)
	_check_knight_turns(knight, level.get_node("ForestEnemies").get_child(1))
	knight.set("_state", &"chase")
	knight._begin_windup()
	var beat: float = root.get_node("Conductor").beat_duration()
	_check(
		is_equal_approx(knight.strike_time() - knight.get("_warn_time"), beat),
		"the strike falls one drum after the red pulse"
	)
	_check(knight.get("_warn_time") >= knight.now(), "the red pulse waits for the next drum")
	_check(knight._red_pulse(0.05) > 0.99, "the red pulse is full right after its drum")
	_check(knight._red_pulse(-0.1) == 0.0, "no red pulse before its drum")
	# A parry planted right on the strike is perfect; the popup says so.
	knight.set("_clock", knight.strike_time() - 0.07)
	knight.set("_state", &"attack")
	knight.judge_parry()
	var shown := root.find_child("JudgementPopup", true, false)
	_check(shown != null and shown.text() == "Parfait!", "a well-timed parry shows Parfait!")
	knight.set("_judged", false)
	knight.set("_clock", knight.strike_time() - 0.6)
	knight.judge_parry()
	_check(shown.text() == "Trop tôt!", "a parry far before the strike shows Trop tôt!")
	knight.set("_judged", false)
	knight.set("_clock", knight.strike_time() + 0.2)
	knight.judge_parry()
	_check(shown.text() == "Trop tard!", "a parry after the strike shows Trop tard!")


## A swing never inherits the speed of the run before it.
func _check_knight_swing_speed(knight: Node) -> void:
	var anim := knight.find_child("AnimationPlayer", true, false) as AnimationPlayer
	knight._play(&"Walk", 3.0)
	knight._play(&"Attack", 1.0, true)
	_check(is_equal_approx(anim.speed_scale, 1.0), "the swing plays at normal speed after a run")


## Knights take turns: never two attacks at once, one drum between two strikes.
func _check_knight_turns(first: Node, second: Node) -> void:
	first.set("_state", &"chase")
	second.set("_state", &"chase")
	first.set("_struck", false)
	first._begin_windup()
	_check(first.is_attacking(), "a knight that warns is attacking")
	_check(second._others_busy(), "another knight waits while one prepares its strike")
	first.set("_struck", true)
	_check(not second._others_busy(), "the next knight may warn once the sword has fallen")
	second._begin_windup()
	var beat: float = root.get_node("Conductor").beat_duration()
	_check(
		second.get("_warn_time") >= first.strike_time() + beat - 0.001,
		"the next knight warns one drum after the strike"
	)
	_check(first._drum != null, "a knight carries its drum")
