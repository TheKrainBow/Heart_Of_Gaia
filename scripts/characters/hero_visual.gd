extends Node3D
## Visual root of a hero: builds and drives its AnimationTree. Layers, bottom to top:
## - locomotion: Idle / Walk / Run, time-scaled to the ground speed;
## - air: JumpRise, then JumpDescend past the apex, then JumpFall for long falls,
##   see set_airborne(). Rise, descend and land blend in their running variants
##   (the run goes on for two strides in the air) with the horizontal speed, led
##   by the leg that was not pushing off. The air jump plays the hero's own move,
##   see air_jump_kind and air_jump();
## - land: one-shot JumpLand when touching the ground again;
## - aim (upper body, optional): blended in while aiming, see _make_aim_layer();
## - gesture (upper body, or full body, see _gestures_full_body()): the hero's
##   one-shot moves (parry, drum hit...);
## - full body: one-shot Action / Hit.
## Hero scripts extend this one and implement primary_action().

const AimPitchModifier := preload("res://scripts/characters/aim_pitch_modifier.gd")
const SpinStreaks := preload("res://scripts/vfx/spin_streaks.gd")

## Library name of the hand-authored animations (assets/animations/<hero>.tres).
const MOVES := "moves"
## Bones driven by the upper-body layers; the legs and hips keep the locomotion.
const UPPER_BODY_BONES: PackedStringArray = [
	"spine",
	"chest",
	"neck",
	"head",
	"upperarm_L",
	"forearm_L",
	"hand_L",
	"upperarm_R",
	"forearm_R",
	"hand_R",
	"bow",
	"bowstring",
	"quiver",
	"shield",
	"stick",
	"drum",
]
const FULL_BODY_ANIMATIONS: PackedStringArray = ["Action", "Hit"]
const AIR_STATES: PackedStringArray = ["ground", "rise", "descend", "fall", "air_jump"]
## Animation (moves library) of each kind of air jump. The leap is the running
## jump's take-off, left leg first.
const AIR_JUMP_ANIMATIONS := {"flip": "JumpFlip", "leap": "JumpRiseRunL", "spin": "JumpSpin"}
## Rising faster than this (m/s) when leaving the ground: a jump, JumpRise plays.
const JUMP_SPEED := 1.0
## Near the apex (rising slower than this, m/s) the rise turns into the fall.
const APEX_SPEED := 1.5
## Run cycle phases (moves/Run) where each foot lands: from the left landing to
## the right landing, the left foot is the last one that pushed.
const RUN_LEFT_LANDS := 0.22
const RUN_RIGHT_LANDS := 0.72

@export var moves: AnimationLibrary
## Ground speeds (m/s) at which Walk and Run play at their authored pace.
@export var walk_reference_speed: float = 3.6
@export var run_reference_speed: float = 8.0
## Below this ground speed (m/s) the hero idles.
@export var idle_speed: float = 0.2
@export var aim_blend_time: float = 0.12
## Bones tilted with the camera pitch while aiming (empty: none).
@export var aim_pitch_bones: PackedStringArray = []
## Seconds airborne before a fall shows when not jumping (steps, small bumps).
@export var fall_delay: float = 0.12
## Horizontal speeds (m/s) between which a jump goes from standing to a running leap.
@export var standing_jump_speed: float = 1.0
@export var running_jump_speed: float = 8.0
## Seconds of descent after which the long-fall loop replaces JumpDescend.
@export var long_fall_time: float = 1.0
## Seconds airborne needed for JumpLand to play on touching the ground.
@export var land_min_air_time: float = 0.25

@export_group("Air jump")
## Move of the second jump, off a ring of air: flip (tucked front flip), leap (no
## turn, a running leap thrown forward) or spin (straight body turning around itself).
@export_enum("flip", "leap", "spin") var air_jump_kind: String = "flip"
## Vertical speed given by the air jump (m/s).
@export var air_jump_up_speed: float = 6.5
## Horizontal speed added along the move keys, or the facing without them (m/s).
@export var air_jump_forward_speed: float = 0.0
## Seconds of the move (its animation is time-scaled to match).
@export var air_jump_duration: float = 0.5
## Speed lines stream past the hero during the flight that follows the air jump.
@export var air_jump_speed_lines: bool = false
## Turns of the flip or the spin.
@export var air_jump_turns: float = 1.0
## Height above the feet of the point the flip turns around (metres): about the
## hips of the tucked body.
@export var flip_pivot_height: float = 0.95

var _player: AnimationPlayer
var _tree: AnimationTree
var _skeleton: Skeleton3D
var _pitch_modifier: SkeletonModifier3D
var _aiming := false
var _aim_weight := 0.0
var _has_aim_layer := false
var _has_gestures := false
## Seconds since leaving the ground; negative when grounded.
var _air_time := -1.0
var _air_state := "ground"
## Seconds since the current air state started.
var _air_state_time := 0.0
## Leg thrown forward first in a running jump: "L" or "R".
var _jump_front := "R"
## Seconds since the air jump started; negative when not air jumping.
var _air_jump_time := -1.0


func _ready() -> void:
	_player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skeleton = find_child("Skeleton3D", true, false) as Skeleton3D
	if _player == null or _skeleton == null:
		push_warning("hero_visual: no AnimationPlayer or Skeleton3D under %s" % name)
		return
	if moves != null and not _player.has_animation_library(MOVES):
		_player.add_animation_library(MOVES, moves)
	_build_tree()
	if not aim_pitch_bones.is_empty():
		_pitch_modifier = AimPitchModifier.new()
		_pitch_modifier.bone_names = aim_pitch_bones
		_pitch_modifier.influence = 0.0
		_skeleton.add_child(_pitch_modifier)


func _process(delta: float) -> void:
	if _tree == null:
		return
	var target := 1.0 if _aiming else 0.0
	_aim_weight = move_toward(_aim_weight, target, delta / maxf(aim_blend_time, 0.001))
	if _has_aim_layer:
		_tree.set("parameters/aim/blend_amount", _aim_weight)
	if _pitch_modifier != null:
		_pitch_modifier.influence = _aim_weight
	if _air_time >= 0.0:
		_air_time += delta
	_air_state_time += delta
	_update_air_jump(delta)


## Ground speed in m/s. backwards plays the walk in reverse (aiming while backing off).
func set_locomotion(speed: float, sprinting: bool, backwards: bool = false) -> void:
	if _tree == null:
		return
	var state := "idle"
	if speed > idle_speed:
		state = "run" if sprinting else "walk"
	if String(_tree.get("parameters/loco/current_state")) != state:
		_tree.set("parameters/loco/transition_request", state)
	var direction := -1.0 if backwards else 1.0
	_tree.set("parameters/walk_speed/scale", direction * speed / walk_reference_speed)
	_tree.set("parameters/run_speed/scale", speed / run_reference_speed)


## Called every physics tick. Speeds in m/s, vertical_speed positive going up.
## The horizontal speed on leaving the ground picks the jump (standing or running
## leap), the one on touching down picks the landing.
func set_airborne(airborne: bool, vertical_speed: float, horizontal_speed: float = 0.0) -> void:
	if _tree == null:
		return
	if not airborne:
		if _air_state != "ground" and _air_time >= land_min_air_time:
			_tree.set("parameters/land_anim/blend_amount", _run_amount(horizontal_speed))
			_tree.set("parameters/land/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_air_time = -1.0
		_set_air_state("ground")
		_stop_air_jump()
		return
	if _air_time < 0.0:
		_air_time = 0.0
		var run := _run_amount(horizontal_speed)
		_jump_front = _next_jump_front()
		for node in ["rise", "descend", "land_anim"]:
			_tree.set("parameters/%s_lead/transition_request" % node, _jump_front)
		_tree.set("parameters/rise/blend_amount", run)
		_tree.set("parameters/descend/blend_amount", run)
	if _air_state == "ground":
		if vertical_speed > JUMP_SPEED:
			_set_air_state("rise")
		elif _air_time > fall_delay:
			_set_air_state("descend")
	elif _air_state == "rise" and vertical_speed < APEX_SPEED:
		_set_air_state("descend")
	elif _air_state == "descend" and _air_state_time > long_fall_time:
		_set_air_state("fall")
	elif _air_state == "air_jump" and _air_jump_time < 0.0:
		_set_air_state("descend")


## Air jump: plays the move of air_jump_kind, then goes on with the descent.
func air_jump() -> void:
	if _tree == null:
		return
	if _air_time < 0.0:
		_air_time = 0.0
	var anim_name := "%s/%s" % [MOVES, AIR_JUMP_ANIMATIONS[air_jump_kind]]
	var length := 1.0
	if _player.has_animation(anim_name):
		length = _player.get_animation(anim_name).length
	_tree.set("parameters/air_jump/scale", length / maxf(air_jump_duration, 0.05))
	if air_jump_kind == "leap":
		# The descent goes on with the running leap, left leg first.
		_tree.set("parameters/descend/blend_amount", 1.0)
		for node in ["descend", "land_anim"]:
			_tree.set("parameters/%s_lead/transition_request" % node, "L")
	elif air_jump_kind == "spin":
		var streaks := SpinStreaks.new()
		streaks.lifetime = air_jump_duration
		add_child(streaks)
	_set_air_state("air_jump")
	_air_jump_time = 0.0


func is_air_jumping() -> bool:
	return _air_jump_time >= 0.0


## Horizontal speed added (x) and vertical speed (y) of the air jump, m/s.
func air_jump_speeds() -> Vector2:
	return Vector2(air_jump_forward_speed, air_jump_up_speed)


## Rotation of the flip (forward) or the spin (counterclockwise seen from above)
## in radians; 0 for the leap or when not air jumping.
func air_jump_angle() -> float:
	if _air_jump_time < 0.0 or air_jump_kind == "leap":
		return 0.0
	var t := clampf(_air_jump_time / maxf(air_jump_duration, 0.05), 0.0, 1.0)
	if air_jump_kind == "spin":
		# Thrown hard by the kick, slowing down as the body opens.
		return TAU * air_jump_turns * (1.0 - pow(1.0 - t, 2.0))
	# Flip: slow out of the kick, fastest tucked, slowing again as the body opens.
	return TAU * air_jump_turns * t - 0.6 * sin(TAU * t)


func _update_air_jump(delta: float) -> void:
	if _air_jump_time < 0.0:
		return
	_air_jump_time += delta
	if _air_jump_time >= air_jump_duration:
		_stop_air_jump()
		return
	if air_jump_kind == "spin":
		transform = Transform3D(Basis(Vector3.UP, air_jump_angle()), Vector3.ZERO)
	elif air_jump_kind == "flip":
		# The hero faces -Z: a negative turn around X sends the head forward and down.
		var turn := Basis(Vector3.RIGHT, -air_jump_angle())
		var pivot := Vector3(0.0, flip_pivot_height, 0.0)
		transform = Transform3D(turn, pivot - turn * pivot)


func _stop_air_jump() -> void:
	_air_jump_time = -1.0
	transform = Transform3D.IDENTITY


## 0 for a standing jump, 1 for a running leap, in between when walking.
func jump_run_amount() -> float:
	return float(_tree.get("parameters/rise/blend_amount")) if _tree != null else 0.0


## "L" or "R": the leg thrown forward first in a running jump.
func jump_front() -> String:
	return _jump_front


## Running: the leg that did not push off last leads. Otherwise legs alternate.
func _next_jump_front() -> String:
	if String(_tree.get("parameters/loco/current_state")) != "run":
		return "L" if _jump_front == "R" else "R"
	var length := maxf(float(_tree.get("parameters/run/current_length")), 0.001)
	var phase := fposmod(float(_tree.get("parameters/run/current_position")) / length, 1.0)
	var left_pushed := phase >= RUN_LEFT_LANDS and phase < RUN_RIGHT_LANDS
	return "R" if left_pushed else "L"


func _run_amount(horizontal_speed: float) -> float:
	return smoothstep(standing_jump_speed, running_jump_speed, horizontal_speed)


## "ground", "rise", "descend" or "fall".
func air_state() -> String:
	return _air_state


func is_landing() -> bool:
	return _tree != null and bool(_tree.get("parameters/land/active"))


## Factor applied to the player's move speed (a hero slows down during some moves).
func move_speed_scale() -> float:
	return 1.0


func set_aiming(aiming: bool) -> void:
	if aiming == _aiming:
		return
	_aiming = aiming
	_on_aiming_changed(aiming)


func is_aiming() -> bool:
	return _aiming


## Camera pitch in radians (positive: looking up), followed by aim_pitch_bones.
func set_aim_pitch(pitch: float) -> void:
	if _pitch_modifier != null:
		_pitch_modifier.pitch = pitch


## Left click. Overridden by each hero.
func primary_action() -> void:
	pass


## Plays a full-body one-shot (Action, Hit) over everything else.
func play_one_shot(anim_name: StringName) -> void:
	if _tree == null or not String(anim_name) in FULL_BODY_ANIMATIONS:
		return
	_tree.set("parameters/full_pick/transition_request", String(anim_name))
	_tree.set("parameters/full/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func is_gesture_playing() -> bool:
	return _has_gestures and bool(_tree.get("parameters/gesture/active"))


## Hook: upper-body node blended in while aiming, or null for none.
func _make_aim_layer() -> AnimationRootNode:
	return null


## Hook: names (in the moves library) of the one-shot upper-body gestures.
func _gesture_names() -> PackedStringArray:
	return PackedStringArray()


## Hook: true if the gestures drive the whole body (legs included), not only the
## upper body over the locomotion.
func _gestures_full_body() -> bool:
	return false


## Hook: called when aiming starts or stops.
func _on_aiming_changed(_aiming_now: bool) -> void:
	pass


## Plays one of _gesture_names() once on the upper body.
func _play_gesture(gesture: String) -> void:
	if not _has_gestures:
		return
	_tree.set("parameters/gesture_pick/transition_request", gesture)
	_tree.set("parameters/gesture/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _set_air_state(state: String) -> void:
	if state == _air_state:
		return
	_air_state = state
	_air_state_time = 0.0
	_tree.set("parameters/air/transition_request", state)


static func _moves_animation(anim_name: String) -> AnimationNodeAnimation:
	return _animation_node("%s/%s" % [MOVES, anim_name])


static func _animation_node(anim_name: String) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = StringName(anim_name)
	return node


static func _transition(inputs: PackedStringArray, xfade: float) -> AnimationNodeTransition:
	var node := AnimationNodeTransition.new()
	node.input_count = inputs.size()
	for i in inputs.size():
		node.set_input_name(i, inputs[i])
	node.xfade_time = xfade
	return node


func _upper_body_filter(node: AnimationNode) -> void:
	node.filter_enabled = true
	var prefix := String(_player.get_node(_player.root_node).get_path_to(_skeleton))
	for bone in UPPER_BODY_BONES:
		if _skeleton.find_bone(bone) >= 0:
			node.set_filter_path(NodePath("%s:%s" % [prefix, bone]), true)


## Blend2 node named node_name: anim_name, standing, to its running variants
## (anim_name + "RunL" / "RunR", picked by the transition node_name + "_lead").
static func _add_speed_blend(
	blend: AnimationNodeBlendTree, node_name: String, anim_name: String
) -> void:
	blend.add_node(node_name + "_stand", _moves_animation(anim_name))
	var lead := node_name + "_lead"
	blend.add_node(lead, _transition(["L", "R"], 0.0))
	for i in 2:
		var side := "L" if i == 0 else "R"
		blend.add_node(node_name + "_run" + side, _moves_animation(anim_name + "Run" + side))
		blend.connect_node(lead, i, node_name + "_run" + side)
	blend.add_node(node_name, AnimationNodeBlend2.new())
	blend.connect_node(node_name, 0, node_name + "_stand")
	blend.connect_node(node_name, 1, lead)


func _build_tree() -> void:
	var blend := AnimationNodeBlendTree.new()
	blend.add_node("idle", _animation_node("Idle"))
	blend.add_node("walk", _animation_node("Walk"))
	blend.add_node("walk_speed", AnimationNodeTimeScale.new())
	blend.connect_node("walk_speed", 0, "walk")
	blend.add_node("run", _moves_animation("Run"))
	blend.add_node("run_speed", AnimationNodeTimeScale.new())
	blend.connect_node("run_speed", 0, "run")
	blend.add_node("loco", _transition(["idle", "walk", "run"], 0.2))
	blend.connect_node("loco", 0, "idle")
	blend.connect_node("loco", 1, "walk_speed")
	blend.connect_node("loco", 2, "run_speed")

	_add_speed_blend(blend, "rise", "JumpRise")
	_add_speed_blend(blend, "descend", "JumpDescend")
	blend.add_node("fall", _moves_animation("JumpFall"))
	blend.add_node("air_jump_anim", _moves_animation(AIR_JUMP_ANIMATIONS[air_jump_kind]))
	blend.add_node("air_jump", AnimationNodeTimeScale.new())
	blend.connect_node("air_jump", 0, "air_jump_anim")
	blend.add_node("air", _transition(AIR_STATES, 0.18))
	blend.connect_node("air", 0, "loco")
	for i in range(1, AIR_STATES.size()):
		blend.connect_node("air", i, AIR_STATES[i])
	_add_speed_blend(blend, "land_anim", "JumpLand")
	var land := AnimationNodeOneShot.new()
	land.fadein_time = 0.04
	land.fadeout_time = 0.12
	blend.add_node("land", land)
	blend.connect_node("land", 0, "air")
	blend.connect_node("land", 1, "land_anim")
	var top := "land"

	var aim_layer := _make_aim_layer()
	_has_aim_layer = aim_layer != null
	if _has_aim_layer:
		var aim := AnimationNodeBlend2.new()
		_upper_body_filter(aim)
		blend.add_node("aim_layer", aim_layer)
		blend.add_node("aim", aim)
		blend.connect_node("aim", 0, top)
		blend.connect_node("aim", 1, "aim_layer")
		top = "aim"

	var gestures := _gesture_names()
	_has_gestures = not gestures.is_empty()
	if _has_gestures:
		blend.add_node("gesture_pick", _transition(gestures, 0.0))
		for i in gestures.size():
			blend.add_node(gestures[i], _moves_animation(gestures[i]))
			blend.connect_node("gesture_pick", i, gestures[i])
		var gesture := AnimationNodeOneShot.new()
		gesture.fadein_time = 0.05
		gesture.fadeout_time = 0.12
		if not _gestures_full_body():
			_upper_body_filter(gesture)
		blend.add_node("gesture", gesture)
		blend.connect_node("gesture", 0, top)
		blend.connect_node("gesture", 1, "gesture_pick")
		top = "gesture"

	blend.add_node("full_pick", _transition(FULL_BODY_ANIMATIONS, 0.0))
	for i in FULL_BODY_ANIMATIONS.size():
		blend.add_node(FULL_BODY_ANIMATIONS[i], _animation_node(FULL_BODY_ANIMATIONS[i]))
		blend.connect_node("full_pick", i, FULL_BODY_ANIMATIONS[i])
	var full := AnimationNodeOneShot.new()
	full.fadein_time = 0.08
	full.fadeout_time = 0.15
	blend.add_node("full", full)
	blend.connect_node("full", 0, top)
	blend.connect_node("full", 1, "full_pick")
	blend.connect_node("output", 0, "full")

	_tree = AnimationTree.new()
	_tree.name = "AnimationTree"
	_tree.tree_root = blend
	var model := _player.get_parent()
	model.add_child(_tree)
	_tree.root_node = _tree.get_path_to(_player.get_node(_player.root_node))
	_tree.anim_player = _tree.get_path_to(_player)
	_tree.active = true
	# Pose the skeleton now: the model's rest pose (arrow in hand) must not show for a
	# frame. The nested Transitions (loco inside air) take a few evaluations to settle
	# on their first state: 3 measured, the tests check the first frame.
	for _evaluation in 3:
		_tree.advance(0.0)
