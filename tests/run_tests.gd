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
const PLAYGROUND := "res://scenes/world/playground.tscn"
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
	if _failures == 0:
		print("ALL TESTS PASSED")
		quit(0)
	else:
		print("%d CHECK(S) FAILED" % _failures)
		quit(1)


## Start screen, playground and player: they load, and the player gets the chosen hero.
func _check_play_scenes() -> void:
	print("Play scenes")
	var menu := load("res://scenes/ui/main_menu.tscn") as PackedScene
	var menu_instance: Node = menu.instantiate() if menu != null else null
	_check(menu_instance != null, "main menu scene instantiates")
	if menu_instance != null:
		root.add_child(menu_instance)
		await process_frame
		await process_frame
		var all_dark := true
		for hero_name in ["Gardien", "Archer", "Barde"]:
			all_dark = all_dark and menu_instance.light_weight(hero_name) == 0.0
		_check(all_dark, "menu: every hero in the dark at first")
		menu_instance.hover("Archer")
		await _wait(0.6)
		_check(menu_instance.hovered_hero() == "Archer", "menu: hovering picks the Archer")
		_check(menu_instance.light_weight("Archer") > 0.99, "menu: hovered hero lit from above")
		_check(
			(
				menu_instance.light_weight("Gardien") == 0.0
				and menu_instance.light_weight("Barde") == 0.0
			),
			"menu: the others stay in the dark"
		)
		menu_instance.hover("Barde")
		await _wait(0.6)
		_check(menu_instance.light_weight("Archer") == 0.0, "menu: light leaves the previous hero")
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
					mesh.visibility_range_end == LOD_END_METRES[lod],
					"%s visibility_range_end is %s" % [mesh.name, LOD_END_METRES[lod]]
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
