extends SceneTree
## Builds the hand-authored hero animations and saves one AnimationLibrary per
## hero in assets/animations/. The GLB keep their own Idle / Walk / Action / Hit.
## Run it again after changing a pose here (edits made in the editor to the
## generated .tres files are overwritten):
##   godot --headless --path . -s res://scripts/tools/build_hero_animations.gd
##
## Poses are written in skeleton space (+Y up, the hero faces +Z, its left is +X)
## with IK, so props meet exactly: the nock on the bow string, the drumstick on
## the drum head. Measurements of the models are in metres, skeleton space.

const HeroRig := preload("res://scripts/tools/animation/hero_rig.gd")
const ArcherVisual := preload("res://scripts/characters/archer_visual.gd")
const GardienVisual := preload("res://scripts/characters/gardien_visual.gd")
const BardeVisual := preload("res://scripts/characters/barde_visual.gd")

const OUTPUT_DIR := "res://assets/animations/"
const MODELS := {
	"archer": "res://assets/characters/Esprit_Archer.glb",
	"gardien": "res://assets/characters/Esprit_Gardien_Bouclier.glb",
	"barde": "res://assets/characters/Esprit_Tambour.glb",
}
const RUN_LENGTH := 0.62

# --- Jump (all heroes) ---
const JUMP_RISE_LENGTH := 0.4
## Running jump: take-off to apex (the hero switches to the descent when rising
## slower than 1.5 m/s: about 0.46 s after a 6 m/s jump).
const JUMP_RISE_RUN_LENGTH := 0.46
## Apex to landing of a plain jump (6 m/s, standard gravity: about 0.6 s).
const JUMP_DESCEND_LENGTH := 0.6
const JUMP_FALL_LENGTH := 0.8
const JUMP_LAND_LENGTH := 0.34
const JUMP_LAND_RUN_LENGTH := 0.24
## Air jumps (the hero visual time-scales them to its air_jump_duration).
const JUMP_FLIP_LENGTH := 0.5
const JUMP_SPIN_LENGTH := 0.6
## Hands relative to the chest bone (chest frame) during a jump, [left, right].
const JUMP_HANDS := {
	"push": [Vector3(0.30, -0.34, -0.24), Vector3(-0.30, -0.34, -0.24)],
	"rise": [Vector3(0.36, 0.62, 0.26), Vector3(-0.36, 0.62, 0.26)],
	"tuck": [Vector3(0.76, 0.36, 0.06), Vector3(-0.76, 0.36, 0.06)],
	"lower": [Vector3(0.64, -0.06, 0.06), Vector3(-0.64, -0.06, 0.06)],
	"ready": [Vector3(0.42, -0.30, 0.12), Vector3(-0.42, -0.30, 0.12)],
	"fall": [Vector3(0.78, 0.08, 0.0), Vector3(-0.78, 0.08, 0.0)],
	"land": [Vector3(0.38, -0.06, 0.44), Vector3(-0.38, -0.06, 0.44)],
	# Running jump, left leg in front (mirrored for the right): the arms swing
	# against the legs, the right one high and forward at take-off.
	"run_push": [Vector3(0.30, -0.22, -0.30), Vector3(-0.20, 0.50, 0.32)],
	"run_leap": [Vector3(0.32, -0.16, -0.30), Vector3(-0.20, 0.48, 0.32)],
	"run_pass": [Vector3(0.34, -0.10, 0.05), Vector3(-0.30, 0.10, 0.10)],
	"run_apex": [Vector3(0.24, 0.20, 0.40), Vector3(-0.32, -0.18, -0.26)],
	"run_ready": [Vector3(0.36, -0.12, 0.30), Vector3(-0.36, -0.14, 0.20)],
	"run_land": [Vector3(0.34, -0.26, -0.06), Vector3(-0.34, -0.20, 0.26)],
}
## The Gardien's right hand carries the tower shield: it stays in front, low.
const GARDIEN_JUMP_SHIELD_HAND := {
	"push": Vector3(-0.30, -0.30, 0.32),
	"rise": Vector3(-0.30, -0.16, 0.40),
	"tuck": Vector3(-0.30, -0.10, 0.42),
	"lower": Vector3(-0.32, -0.16, 0.40),
	"ready": Vector3(-0.30, -0.22, 0.40),
	"fall": Vector3(-0.34, -0.18, 0.38),
	"land": Vector3(-0.30, -0.06, 0.44),
	"run_push": Vector3(-0.30, -0.16, 0.40),
	"run_leap": Vector3(-0.30, -0.12, 0.42),
	"run_pass": Vector3(-0.30, -0.14, 0.42),
	"run_apex": Vector3(-0.30, -0.10, 0.42),
	"run_ready": Vector3(-0.30, -0.22, 0.40),
	"run_land": Vector3(-0.30, -0.10, 0.44),
}

# --- Gardien parry (measured on Esprit_Gardien_Bouclier.glb) ---
## Hips height when braced behind the shield (rest: 1.0).
const GUARD_HIPS_HEIGHT := 0.77
## Feet in the guard: right (shield side) forward, left back, wide apart.
const GUARD_FOOT_R := Vector3(-0.24, 0.07, 0.24)
const GUARD_FOOT_L := Vector3(0.28, 0.07, -0.24)
## Shield bone in the guard: centred in front of the body, bottom edge near the ground.
const GUARD_SHIELD := Vector3(0.02, 1.04, 0.68)

# --- Archer (measured on Esprit_Archer.glb) ---
## Arrow modelled in the right hand (skinned to hand_R): rear end and direction.
const ARROW_NOCK := Vector3(-0.300, 1.122, -0.021)
const ARROW_DIRECTION := Vector3(0.131, -0.065, 0.989)
## Bow grip (left hand) when aiming, and nock-to-grip distance at full draw.
const BOW_GRIP := Vector3(-0.08, 1.45, 0.8)
const DRAW_LENGTH := 0.62
const BOW_CANT_DEGREES := 15.0
const ARCHER_SPINE_TWIST := -30.0
const ARCHER_CHEST_TWIST := -40.0
## Right hand (rest origin of hand_R) relative to the nock it pulls.
const DRAW_HAND_OFFSET := Vector3(-0.015, -0.035, -0.04)

# --- Barde (measured on Esprit_Tambour.glb) ---
## Centre of the upper drum head and its normal, rest pose.
const DRUM_HEAD := Vector3(0.315, 1.14, 0.39)
const DRUM_NORMAL := Vector3(0.0, 0.885, 0.465)
## Drumstick tip at rest.
const STICK_TIP := Vector3(0.438, 1.530, 0.611)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var ok := true
	for hero in MODELS:
		var model := (load(MODELS[hero]) as PackedScene).instantiate()
		root.add_child(model)
		var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
		var rig := HeroRig.new(skeleton, String(model.get_path_to(skeleton)))
		var library := AnimationLibrary.new()
		match hero:
			"archer":
				_build_archer(rig, library)
			"gardien":
				_build_gardien(rig, library)
			"barde":
				_build_barde(rig, library)
		var path: String = OUTPUT_DIR + hero + ".tres"
		var error := ResourceSaver.save(library, path)
		ok = ok and error == OK
		print("%s: %s (%s)" % [path, library.get_animation_list(), error_string(error)])
		model.queue_free()
	quit(0 if ok else 1)


# region Run cycle (all heroes)


## Periodic bump: 1 at center, fading over width (phases wrap around 1).
static func _bump(phase: float, center: float, width: float) -> float:
	var distance := fposmod(phase - center + 0.5, 1.0) - 0.5
	return exp(-pow(distance / width, 2.0))


## Running pose at phase in [0, 1). The left foot lands at 0.22, the right at 0.72.
## arms: swing amplitude (degrees) and base angles of each arm, see callers.
func _run_pose(phase: float, arms: Dictionary) -> Dictionary:
	var pose := HeroRig.new_pose()
	var wave := sin(TAU * phase)
	pose["pos"]["hips"] = Vector3(0.0, 0.94 - 0.035 * cos(2.0 * TAU * (phase - 0.47)), 0.0)
	pose["rot"]["hips"] = HeroRig.euler(6.0, -8.0 * wave, 2.0 * sin(TAU * (phase - 0.2)))
	pose["rot"]["spine"] = HeroRig.euler(6.0, 2.0 * wave, 0.0)
	pose["rot"]["chest"] = HeroRig.euler(4.0, 8.0 * wave, 0.0)
	pose["rot"]["head"] = HeroRig.euler(-12.0, -2.0 * wave, 0.0)
	for side in ["L", "R"]:
		var leg_phase := phase if side == "L" else fposmod(phase + 0.5, 1.0)
		var thigh := -40.0 * sin(TAU * leg_phase) - 14.0
		var shin := 15.0 + 95.0 * _bump(leg_phase, 0.0, 0.17) + 20.0 * _bump(leg_phase, 0.45, 0.1)
		# Foot flat on the ground in stance, toe down at push-off, up before landing.
		var toe := 30.0 * _bump(leg_phase, 0.82, 0.1) - 8.0 * _bump(leg_phase, 0.22, 0.06)
		pose["rot"]["thigh_" + side] = HeroRig.euler(thigh, 0.0, 0.0)
		pose["rot"]["shin_" + side] = HeroRig.euler(shin, 0.0, 0.0)
		pose["rot"]["foot_" + side] = HeroRig.euler(-(6.0 + thigh + shin) + toe, 0.0, 0.0)
	# Arms swing against the legs: right arm forward when the left leg is.
	for side in ["L", "R"]:
		var swing: float = arms["swing_" + side] * (wave if side == "L" else -wave)
		var base: Vector3 = arms["upper_" + side]
		pose["rot"]["upperarm_" + side] = HeroRig.euler(base.x + swing, base.y, base.z)
		# Elbow bends more when the arm swings forward (negative angles).
		var bend: float = arms["fore_" + side] + 0.3 * swing
		pose["rot"]["forearm_" + side] = HeroRig.euler(bend, 0.0, 0.0)
	return pose


# endregion
# region Jump (all heroes)


## JumpRise (push-off then knees tucked, held until the apex), JumpDescend (arms
## coming down with the body, legs reaching for the ground), JumpFall (loop, for
## long falls) and JumpLand (absorbs the impact, feet planted). hands: see JUMP_HANDS.
## shield: for the Gardien, GARDIEN_JUMP_SHIELD_HAND (the shield hand never swings).
func _build_jump(
	rig: HeroRig, library: AnimationLibrary, hands: Dictionary, shield: Dictionary = {}
) -> void:
	var push := _jump_pose([1.0, 4.0, 2.0, 2.0, -6.0], [6.0, 6.0, 40.0, -4.0, 10.0, 35.0])
	_jump_hands(rig, push, hands["push"])
	var rise := _jump_pose([1.0, 0.0, -3.0, -4.0, -8.0], [-50.0, 75.0, 15.0, -18.0, 40.0, 25.0])
	_jump_hands(rig, rise, hands["rise"])
	var tuck := _jump_pose([1.0, 8.0, 8.0, 6.0, -4.0], [-70.0, 110.0, 5.0, -42.0, 95.0, 10.0])
	_jump_hands(rig, tuck, hands["tuck"])
	library.add_animation(
		&"JumpRise",
		rig.build([[0.0, push], [0.13, rise], [JUMP_RISE_LENGTH, tuck]], JUMP_RISE_LENGTH, false)
	)

	var lower := _jump_pose([1.0, 5.0, 5.0, 4.0, 2.0], [-42.0, 66.0, 8.0, -22.0, 48.0, 12.0])
	_jump_hands(rig, lower, hands["lower"])
	var ready := _jump_pose([1.0, 2.0, 2.0, 2.0, 8.0], [-16.0, 24.0, 10.0, -6.0, 16.0, 12.0])
	_jump_hands(rig, ready, hands["ready"])
	library.add_animation(
		&"JumpDescend",
		rig.build(
			[[0.0, tuck], [0.3, lower], [JUMP_DESCEND_LENGTH, ready]], JUMP_DESCEND_LENGTH, false
		)
	)

	var fall := func(phase: float) -> Dictionary:
		var wave := sin(TAU * phase)
		var pose := _jump_pose(
			[1.0, 2.0, 3.0, 2.0, 8.0],
			[
				-30.0 + 6.0 * wave,
				42.0 + 10.0 * sin(TAU * (phase + 0.25)),
				12.0,
				-8.0 - 6.0 * wave,
				22.0 + 8.0 * wave,
				15.0
			]
		)
		# Arms out for balance, flailing in opposition.
		var flail := Vector3(0.0, 0.06 * wave, 0.06 * cos(TAU * phase))
		_jump_hands(rig, pose, [hands["fall"][0] + flail, hands["fall"][1] - flail])
		return pose
	library.add_animation(&"JumpFall", rig.build_cycle(JUMP_FALL_LENGTH, fall))

	var contact := _land_pose(rig, [0.97, 4.0, 2.0, 2.0, 4.0])
	_jump_hands(rig, contact, hands["ready"])
	var impact := _land_pose(rig, [0.76, 12.0, 14.0, 8.0, -16.0])
	_jump_hands(rig, impact, hands["land"])
	var recover := _land_pose(rig, [0.9, 5.0, 5.0, 3.0, -6.0])
	var drop := Vector3(0.0, -0.08, -0.08)
	_jump_hands(rig, recover, [hands["land"][0] + drop, hands["land"][1] + drop])
	var length := JUMP_LAND_LENGTH
	library.add_animation(
		&"JumpLand",
		rig.build(
			[[0.0, contact], [0.08, impact], [0.2, recover], [length, HeroRig.new_pose()]],
			length,
			false
		)
	)
	for front in ["L", "R"]:
		_build_running_jump(rig, library, front, shield)


## Start pose of the air jumps: legs kicking down on the air ring, arms thrown up.
func _air_kick_pose(rig: HeroRig) -> Dictionary:
	var kick := _jump_pose([1.0, 2.0, 0.0, -2.0, -8.0], [8.0, 4.0, 45.0, 8.0, 4.0, 45.0])
	_jump_hands(rig, kick, JUMP_HANDS["rise"])
	return kick


## End pose of the air jumps: the JumpDescend start pose (wide tuck).
func _air_open_pose(rig: HeroRig) -> Dictionary:
	var open := _jump_pose([1.0, 8.0, 8.0, 6.0, -4.0], [-70.0, 110.0, 5.0, -42.0, 95.0, 10.0])
	_jump_hands(rig, open, JUMP_HANDS["tuck"])
	return open


## JumpFlip (Archer's air jump): kick on the air ring, then knees pulled tight to
## the chest, hands on the shins, held while the hero visual turns the whole body
## one front flip; it opens again on the JumpDescend start pose.
func _build_flip(rig: HeroRig, library: AnimationLibrary) -> void:
	var ball := _jump_pose(
		[0.95, 20.0, 18.0, 14.0, 12.0], [-105.0, 130.0, 10.0, -105.0, 130.0, 10.0]
	)
	_grab_shins(rig, ball)
	var length := JUMP_FLIP_LENGTH
	var keys := [
		[0.0, _air_kick_pose(rig)],
		[0.1, ball],
		[length * 0.72, ball],
		[length, _air_open_pose(rig)]
	]
	library.add_animation(&"JumpFlip", rig.build(keys, length, false))


## Hands around the shins, below the knees.
func _grab_shins(rig: HeroRig, pose: Dictionary) -> void:
	var chest := rig.global_transform(pose, "chest")
	for i in 2:
		var side := "L" if i == 0 else "R"
		var out := 1.0 if i == 0 else -1.0
		var knee := rig.global_transform(pose, "shin_" + side).origin
		var ankle := rig.global_transform(pose, "foot_" + side).origin
		var target := knee.lerp(ankle, 0.35) + Vector3(0.07 * out, 0.0, 0.05)
		var pole := chest.basis * Vector3(out, -0.3, -0.6)
		rig.solve_limb(pose, "upperarm_" + side, "forearm_" + side, "hand_" + side, target, pole)


## JumpSpin (Barde's air jump): kick on the air ring, then the body straight and
## narrow, legs together, toes pointed, arms tight, while the hero visual turns it
## around itself; it opens again on the JumpDescend start pose.
func _build_spin(rig: HeroRig, library: AnimationLibrary) -> void:
	var straight := _jump_pose([1.0, 0.0, -2.0, -2.0, -4.0], [-6.0, 10.0, 50.0, -2.0, 6.0, 50.0])
	for side in ["L", "R"]:
		# Legs crossed a little: the knees close in.
		var inward := -3.0 if side == "L" else 3.0
		var thigh: Quaternion = straight["rot"]["thigh_" + side]
		straight["rot"]["thigh_" + side] = thigh * HeroRig.euler(0.0, 0.0, inward)
	_jump_hands(rig, straight, [Vector3(0.36, -0.26, 0.16), Vector3(-0.36, -0.26, 0.16)])
	var length := JUMP_SPIN_LENGTH
	var keys := [
		[0.0, _air_kick_pose(rig)],
		[0.1, straight],
		[length * 0.75, straight],
		[length, _air_open_pose(rig)],
	]
	library.add_animation(&"JumpSpin", rig.build(keys, length, false))


## Running variants, blended in by the hero with the speed at take-off: the run
## goes on in the air for two strides, about 0.35 s each (the run: 0.31 s). front
## is the leg thrown forward first (the one that was not pushing off): it reaches
## out, then sweeps back while the other leg folds under the body, heel up, passing
## under the hips at the apex and reaching the front early in the descent. That
## second leg then reaches for the ground and lands while the first one folds and
## comes back under the body to step ahead into the run. Saves JumpRiseRun<front>,
## JumpDescendRun<front> and JumpLandRun<front>.
func _build_running_jump(
	rig: HeroRig, library: AnimationLibrary, front: String, shield: Dictionary
) -> void:
	# [torso (see _jump_pose)], [front thigh, shin, toe, back thigh, shin, toe].
	var keys := {
		"run_push": [[1.0, 8.0, 8.0, 4.0, -10.0], [-72.0, 88.0, 5.0, 30.0, 14.0, 40.0]],
		"run_leap": [[1.0, 6.0, 8.0, 4.0, -10.0], [-70.0, 30.0, -4.0, 34.0, 40.0, 30.0]],
		"run_pass": [[1.0, 6.0, 8.0, 4.0, -8.0], [-50.0, 18.0, 0.0, -10.0, 115.0, 20.0]],
		"run_apex": [[1.0, 6.0, 8.0, 4.0, -8.0], [18.0, 45.0, 15.0, -72.0, 75.0, -4.0]],
		"run_ready": [[1.0, 4.0, 6.0, 3.0, 0.0], [-12.0, 95.0, 5.0, -32.0, 10.0, 0.0]],
		"run_absorb": [[0.9, 8.0, 8.0, 4.0, -8.0], [-40.0, 90.0, 0.0, -16.0, 42.0, 0.0]],
		"run_stride": [[0.94, 8.0, 6.0, 4.0, -10.0], [-36.0, 40.0, 0.0, 16.0, 22.0, 12.0]],
	}
	var hand_keys := {"run_absorb": "run_ready", "run_stride": "run_land"}
	var poses := {}
	for key in keys:
		var legs: Array = keys[key][1]
		if front == "R":
			legs = legs.slice(3) + legs.slice(0, 3)
		var pose := _jump_pose(keys[key][0], legs)
		var hands: Array = JUMP_HANDS[hand_keys.get(key, key)]
		if front == "R":
			hands = [_mirror(hands[1]), _mirror(hands[0])]
		if not shield.is_empty():
			hands = [hands[0], shield[hand_keys.get(key, key)]]
		_jump_hands(rig, pose, hands)
		poses[key] = pose
	var rise := [[0.0, poses["run_push"]], [0.2, poses["run_leap"]]]
	rise.append([JUMP_RISE_RUN_LENGTH, poses["run_pass"]])
	library.add_animation(
		StringName("JumpRiseRun" + front), rig.build(rise, JUMP_RISE_RUN_LENGTH, false)
	)
	var descend := [[0.0, poses["run_pass"]], [0.3, poses["run_apex"]]]
	descend.append([JUMP_DESCEND_LENGTH, poses["run_ready"]])
	library.add_animation(
		StringName("JumpDescendRun" + front), rig.build(descend, JUMP_DESCEND_LENGTH, false)
	)
	var length := JUMP_LAND_RUN_LENGTH
	var land := [[0.0, poses["run_ready"]], [0.08, poses["run_absorb"]]]
	land.append([length, poses["run_stride"]])
	library.add_animation(StringName("JumpLandRun" + front), rig.build(land, length, false))


## Same point on the other side of the body.
static func _mirror(point: Vector3) -> Vector3:
	return Vector3(-point.x, point.y, point.z)


## torso: [hips height, hips pitch, spine pitch, chest pitch, head pitch] (degrees,
## positive bends forward); legs: [thigh, shin, toe] left then right. Thigh
## negative brings the knee forward, shin bends the knee, toe points the foot down.
func _jump_pose(torso: Array, legs: Array) -> Dictionary:
	var pose := _jump_torso(torso)
	for i in 2:
		var side := "L" if i == 0 else "R"
		var thigh: float = legs[3 * i]
		var shin: float = legs[3 * i + 1]
		var toe: float = legs[3 * i + 2]
		# Knees slightly apart in the air.
		var spread := 4.0 if side == "L" else -4.0
		pose["rot"]["thigh_" + side] = HeroRig.euler(thigh, 0.0, spread)
		pose["rot"]["shin_" + side] = HeroRig.euler(shin, 0.0, 0.0)
		pose["rot"]["foot_" + side] = HeroRig.euler(-(torso[1] + thigh + shin) + toe, 0.0, 0.0)
	return pose


func _jump_torso(torso: Array) -> Dictionary:
	var pose := HeroRig.new_pose()
	pose["pos"]["hips"] = Vector3(0.0, torso[0], 0.0)
	pose["rot"]["hips"] = HeroRig.euler(torso[1], 0.0, 0.0)
	pose["rot"]["spine"] = HeroRig.euler(torso[2], 0.0, 0.0)
	pose["rot"]["chest"] = HeroRig.euler(torso[3], 0.0, 0.0)
	pose["rot"]["head"] = HeroRig.euler(torso[4], 0.0, 0.0)
	return pose


## Landing pose: torso as in _jump_pose, feet flat on the ground at rest (IK).
func _land_pose(rig: HeroRig, torso: Array) -> Dictionary:
	var pose := _jump_torso(torso)
	var rest := HeroRig.new_pose()
	for side in ["L", "R"]:
		var out := 1.0 if side == "L" else -1.0
		var foot := rig.global_transform(rest, "foot_" + side).origin + Vector3(0.03 * out, 0, 0)
		rig.solve_limb(
			pose, "thigh_" + side, "shin_" + side, "foot_" + side, foot, Vector3(0.2 * out, 0, 1)
		)
		rig.orient(pose, "foot_" + side, Basis())
	return pose


## Hands at chest-frame targets [left, right], elbows out and back.
func _jump_hands(rig: HeroRig, pose: Dictionary, targets: Array) -> void:
	var chest := rig.global_transform(pose, "chest")
	for i in 2:
		var side := "L" if i == 0 else "R"
		var out := 1.0 if i == 0 else -1.0
		var target: Vector3 = targets[i]
		var pole := chest.basis * Vector3(out, -0.3, -0.6)
		rig.solve_limb(
			pose, "upperarm_" + side, "forearm_" + side, "hand_" + side, chest * target, pole
		)


# endregion
# region Archer


func _build_archer(rig: HeroRig, library: AnimationLibrary) -> void:
	rig.default_scales = {"hand_R": ArcherVisual.ARROW_HIDDEN_SCALE}
	var arms := {
		"swing_L": 10.0,
		"upper_L": Vector3(8.0, 0.0, 4.0),
		"fore_L": -8.0,
		"swing_R": 38.0,
		"upper_R": Vector3(0.0, 0.0, -6.0),
		"fore_R": -55.0,
	}
	library.add_animation(
		&"Run",
		rig.build_cycle(RUN_LENGTH, func(phase: float) -> Dictionary: return _run_pose(phase, arms))
	)
	_build_jump(rig, library, JUMP_HANDS)
	_build_flip(rig, library)

	var rest := HeroRig.new_pose()
	var aim_full := _archer_aim(rig, 1.0, true)
	(
		library
		. add_animation(
			&"AimDraw",
			(
				rig
				. build(
					[
						[0.0, rest],
						[0.15, _archer_reach(rig, false, false)],
						[0.16, _archer_reach(rig, false, true)],
						[0.27, _archer_lift(rig)],
						[0.38, _archer_aim(rig, 0.0, true)],
						[0.55, aim_full],
					],
					0.55,
					false
				)
			)
		)
	)

	var breathe := aim_full.duplicate(true)
	breathe["rot"]["chest"] = HeroRig.euler(1.2, ARCHER_CHEST_TWIST + 0.8, 0.0)
	breathe["rot"]["spine"] = HeroRig.euler(0.5, ARCHER_SPINE_TWIST, 0.0)
	library.add_animation(
		&"AimHold", rig.build([[0.0, aim_full], [1.0, breathe], [2.0, aim_full]], 2.0, true)
	)

	var released := _archer_aim(rig, 1.0, false)
	var snap := _archer_release(rig, 0.03, 0.06, 4.0)
	var follow := _archer_release(rig, 0.0, 0.10, 6.0)
	var settle := _archer_release(rig, 0.0, 0.08, 0.0)
	settle["pos"]["hand_R"] = follow["pos"]["hand_R"]
	(
		library
		. add_animation(
			&"Shoot",
			(
				rig
				. build(
					[
						[0.0, released],
						[0.035, snap],
						[0.08, follow],
						[0.22, settle],
						[0.36, _archer_reach(rig, true, false)],
						[0.37, _archer_reach(rig, true, true)],
						[0.48, _archer_lift(rig)],
						[0.60, _archer_aim(rig, 0.0, true)],
						[0.75, aim_full],
					],
					0.75,
					false
				)
			)
		)
	)
	_check_archer(rig, aim_full)


func _archer_torso(pose: Dictionary, amount: float) -> void:
	pose["rot"]["spine"] = HeroRig.euler(0.0, ARCHER_SPINE_TWIST * amount, 0.0)
	pose["rot"]["chest"] = HeroRig.euler(0.0, ARCHER_CHEST_TWIST * amount, 0.0)
	pose["rot"]["neck"] = HeroRig.euler(0.0, 25.0 * amount, 0.0)
	pose["rot"]["head"] = HeroRig.euler(-3.0 * amount, 35.0 * amount, 0.0)


## Bow basis when aiming: the string straight behind the grip, slightly canted.
func _bow_basis(rig: HeroRig) -> Basis:
	var string_offset := rig.rest_origin("bowstring")
	var yaw := atan(-string_offset.x / string_offset.z)
	return Basis(Vector3.BACK, deg_to_rad(BOW_CANT_DEGREES)) * Basis(Vector3.UP, yaw)


## Bow raised at BOW_GRIP, bow arm out. raise in [0, 1] lowers it toward the body.
func _archer_bow_arm(rig: HeroRig, pose: Dictionary, raise: float) -> void:
	var rest_hand := rig.global_transform(HeroRig.new_pose(), "hand_L").origin
	var grip := rest_hand.lerp(BOW_GRIP, raise)
	rig.solve_limb(pose, "upperarm_L", "forearm_L", "hand_L", grip, Vector3(1.0, -0.6, 0.0))
	var bow := _bow_basis(rig)
	rig.orient(pose, "hand_L", bow)
	rig.orient(pose, "bow", bow)


func _arrow_anchor(rig: HeroRig) -> Vector3:
	return ARROW_NOCK - rig.global_transform(HeroRig.new_pose(), "hand_R").origin


## Places the arrow (hand_R) with its nock on nock, pointing along direction.
func _place_arrow(rig: HeroRig, pose: Dictionary, nock: Vector3, direction: Vector3) -> void:
	var arrow := HeroRig.turn(ARROW_DIRECTION, direction)
	rig.place(pose, "hand_R", arrow, _arrow_anchor(rig), nock)


## String midpoint at rest when the bow is raised (where the arrow is nocked).
func _string_rest(rig: HeroRig, pose: Dictionary) -> Vector3:
	return rig.global_transform(pose, "bow") * rig.rest_origin("bowstring")


## Aiming pose. draw: 0 = arrow nocked on the resting string, 1 = full draw.
func _archer_aim(rig: HeroRig, draw: float, arrow_visible: bool) -> Dictionary:
	var pose := HeroRig.new_pose()
	_archer_torso(pose, 1.0)
	_archer_bow_arm(rig, pose, 1.0)
	var string_rest := _string_rest(rig, pose)
	var drawn := Vector3(string_rest.x, string_rest.y, BOW_GRIP.z - DRAW_LENGTH)
	var nock := string_rest.lerp(drawn, draw)
	if draw > 0.0:
		rig.place(pose, "bowstring", rig.global_transform(pose, "bow").basis, Vector3.ZERO, nock)
	var elbow := Vector3(-0.4, 0.15, -1.0)
	rig.solve_limb(pose, "upperarm_R", "forearm_R", "hand_R", nock + DRAW_HAND_OFFSET, elbow)
	_place_arrow(rig, pose, nock, Vector3.BACK)
	pose["scale"]["hand_R"] = 1.0 if arrow_visible else ArcherVisual.ARROW_HIDDEN_SCALE
	return pose


## Right hand behind the shoulder, taking an arrow from the quiver.
## aiming: torso already turned and bow up (reload between two shots).
func _archer_reach(rig: HeroRig, aiming: bool, arrow_visible: bool) -> Dictionary:
	var pose := HeroRig.new_pose()
	_archer_torso(pose, 1.0 if aiming else 0.45)
	_archer_bow_arm(rig, pose, 1.0 if aiming else 0.5)
	var chest := rig.global_transform(pose, "chest")
	var hand := chest * Vector3(-0.17, 0.42, -0.22)
	var elbow := chest.basis * Vector3(-1.0, 0.5, 0.4)
	rig.solve_limb(pose, "upperarm_R", "forearm_R", "hand_R", hand, elbow)
	# Held by the nock, the arrow still points down into the quiver.
	_place_arrow(rig, pose, hand, chest.basis * Vector3(0.05, -0.9, -0.3))
	pose["scale"]["hand_R"] = 1.0 if arrow_visible else ArcherVisual.ARROW_HIDDEN_SCALE
	return pose


## Arrow brought over the right shoulder, pointing forward and up.
func _archer_lift(rig: HeroRig) -> Dictionary:
	var pose := HeroRig.new_pose()
	_archer_torso(pose, 1.0)
	_archer_bow_arm(rig, pose, 1.0)
	var chest := rig.global_transform(pose, "chest")
	var hand := chest * Vector3(-0.22, 0.4, 0.1)
	rig.solve_limb(pose, "upperarm_R", "forearm_R", "hand_R", hand, Vector3(-1.0, 0.3, -0.6))
	_place_arrow(rig, pose, hand, Vector3(-0.1, 0.45, 1.0))
	pose["scale"]["hand_R"] = 1.0
	return pose


## Just after the release: string past rest by overshoot, drawing hand thrown
## back by hand_back, bow top tipped forward by recoil degrees.
func _archer_release(rig: HeroRig, overshoot: float, hand_back: float, recoil: float) -> Dictionary:
	var pose := HeroRig.new_pose()
	_archer_torso(pose, 1.0)
	_archer_bow_arm(rig, pose, 1.0)
	var bow := Basis(Vector3.RIGHT, deg_to_rad(recoil)) * _bow_basis(rig)
	rig.orient(pose, "bow", bow)
	var string_rest := _string_rest(rig, pose)
	if overshoot > 0.0:
		rig.place(pose, "bowstring", bow, Vector3.ZERO, string_rest + Vector3(0, 0, overshoot))
	var drawn := Vector3(string_rest.x, string_rest.y, BOW_GRIP.z - DRAW_LENGTH)
	var hand := drawn + DRAW_HAND_OFFSET + Vector3(-0.5 * hand_back, 0.2 * hand_back, -hand_back)
	rig.solve_limb(pose, "upperarm_R", "forearm_R", "hand_R", hand, Vector3(-0.4, 0.15, -1.0))
	_place_arrow(rig, pose, hand, Vector3.BACK)
	pose["scale"]["hand_R"] = ArcherVisual.ARROW_HIDDEN_SCALE
	return pose


## Prints how far the props are from where they should meet at full draw.
func _check_archer(rig: HeroRig, pose: Dictionary) -> void:
	var nock := rig.global_transform(pose, "hand_R") * _arrow_anchor(rig)
	var string := rig.global_transform(pose, "bowstring").origin
	var grip := rig.global_transform(pose, "hand_L").origin
	var hand := rig.global_transform(pose, "forearm_R") * rig.rest_origin("hand_R")
	print(
		(
			"  archer: nock-string %.3f m, grip error %.3f m, hand-nock %.3f m"
			% [nock.distance_to(string), grip.distance_to(BOW_GRIP), hand.distance_to(nock)]
		)
	)


# endregion
# region Gardien


func _build_gardien(rig: HeroRig, library: AnimationLibrary) -> void:
	var arms := {
		"swing_L": 40.0,
		"upper_L": Vector3(0.0, 0.0, 6.0),
		"fore_L": -60.0,
		"swing_R": 6.0,
		"upper_R": Vector3(-12.0, 0.0, 0.0),
		"fore_R": -10.0,
	}
	library.add_animation(
		&"Run",
		rig.build_cycle(RUN_LENGTH, func(phase: float) -> Dictionary: return _run_pose(phase, arms))
	)
	var hands := {}
	for key in JUMP_HANDS:
		hands[key] = [JUMP_HANDS[key][0], GARDIEN_JUMP_SHIELD_HAND[key]]
	_build_jump(rig, library, hands, GARDIEN_JUMP_SHIELD_HAND)

	var rest := HeroRig.new_pose()
	# Bracing for the hit: dropped a bit lower, shield thrust out, then held.
	var brace := _gardien_guard(rig, 0.04, 0.05)
	var guard := _gardien_guard(rig, 0.0, 0.0)
	var hold := _gardien_guard(rig, 0.01, -0.01)
	var length := GardienVisual.PARRY_LENGTH
	(
		library
		. add_animation(
			&"Parry",
			(
				rig
				. build(
					[
						[0.0, rest],
						[GardienVisual.PARRY_GUARD_FROM, brace],
						[GardienVisual.PARRY_GUARD_FROM + 0.06, guard],
						[GardienVisual.PARRY_GUARD_TO, hold],
						[length, rest],
					],
					length,
					false
				)
			)
		)
	)


## Braced behind the planted shield: wide stance, shield foot forward, hips low,
## right shoulder into the shield, head tucked behind it, left hand bracing it.
## crouch lowers the hips further and push moves the shield forward (metres).
func _gardien_guard(rig: HeroRig, crouch: float, push: float) -> Dictionary:
	var pose := HeroRig.new_pose()
	pose["pos"]["hips"] = Vector3(0.0, GUARD_HIPS_HEIGHT - crouch, -0.08)
	pose["rot"]["hips"] = HeroRig.euler(8.0, 12.0, 0.0)
	rig.solve_limb(pose, "thigh_R", "shin_R", "foot_R", GUARD_FOOT_R, Vector3(-0.3, 0.0, 1.0))
	rig.orient(pose, "foot_R", Basis(Vector3.UP, deg_to_rad(-8.0)))
	rig.solve_limb(pose, "thigh_L", "shin_L", "foot_L", GUARD_FOOT_L, Vector3(0.5, 0.0, 1.0))
	rig.orient(pose, "foot_L", Basis(Vector3.UP, deg_to_rad(30.0)))
	pose["rot"]["spine"] = HeroRig.euler(14.0, 8.0, 0.0)
	pose["rot"]["chest"] = HeroRig.euler(10.0, 6.0, 0.0)
	# Chin down but the eyes still over the rim: the head turns back to the front.
	pose["rot"]["neck"] = HeroRig.euler(-10.0, -10.0, 0.0)
	pose["rot"]["head"] = HeroRig.euler(-8.0, -12.0, 0.0)
	var shield_target := GUARD_SHIELD + Vector3(0.0, 0.0, push)
	rig.solve_limb(
		pose, "upperarm_R", "forearm_R", "shield", shield_target, Vector3(-1.0, -0.6, -0.2)
	)
	rig.orient(pose, "shield", Basis(Vector3.RIGHT, deg_to_rad(4.0)))
	var brace_hand := Vector3(0.16, 1.1, 0.46 + push)
	rig.solve_limb(pose, "upperarm_L", "forearm_L", "hand_L", brace_hand, Vector3(1.0, -0.4, -0.3))
	var shield_error := rig.global_transform(pose, "shield").origin.distance_to(shield_target)
	if shield_error > 0.01:
		print("  gardien: shield misses its target by %.3f m" % shield_error)
	return pose


# endregion
# region Barde


func _build_barde(rig: HeroRig, library: AnimationLibrary) -> void:
	var arms := {
		"swing_L": 30.0,
		"upper_L": Vector3(0.0, 0.0, 0.0),
		"fore_L": -40.0,
		"swing_R": 35.0,
		"upper_R": Vector3(0.0, 0.0, -4.0),
		"fore_R": -55.0,
	}
	var run_pose := func(phase: float) -> Dictionary:
		var pose := _run_pose(phase, arms)
		pose["rot"]["drum"] = HeroRig.euler(4.0 * sin(2.0 * TAU * phase), 0.0, 0.0)
		return pose
	library.add_animation(&"Run", rig.build_cycle(RUN_LENGTH, run_pose))
	_build_jump(rig, library, JUMP_HANDS)
	_build_spin(rig, library)

	var rest := HeroRig.new_pose()
	var hit := BardeVisual.HIT_TIME
	var wind_up := _barde_strike(rig, Vector3(0.36, 1.66, 0.28), Vector3(0.1, 0.7, -0.7), 0.0)
	var strike := _barde_strike_contact(rig)
	var rebound := _barde_strike(rig, Vector3(0.30, 1.52, 0.40), Vector3(0.2, -0.5, -0.2), 5.0)
	var settle := _barde_strike(rig, Vector3(0.34, 1.45, 0.38), Vector3(0.1, 0.2, 0.6), -2.0)
	var length := BardeVisual.DRUM_HIT_LENGTH
	(
		library
		. add_animation(
			&"DrumHit",
			(
				rig
				. build(
					[
						[0.0, rest],
						[hit - 0.06, wind_up],
						[hit, strike],
						[hit + 0.04, rebound],
						[hit + 0.11, settle],
						[length, rest],
					],
					length,
					false
				)
			)
		)
	)


func _stick_anchor(rig: HeroRig) -> Vector3:
	return STICK_TIP - rig.global_transform(HeroRig.new_pose(), "hand_L").origin


## Torso turned toward the drum, left hand at hand, stick pointing along
## stick_direction; drum tilted by drum_kick degrees (reaction to the hit).
func _barde_strike(
	rig: HeroRig, hand: Vector3, stick_direction: Vector3, drum_kick: float
) -> Dictionary:
	var pose := HeroRig.new_pose()
	pose["rot"]["spine"] = HeroRig.euler(5.0, 0.0, -4.0)
	pose["rot"]["chest"] = HeroRig.euler(5.0, 8.0, -3.0)
	pose["rot"]["head"] = HeroRig.euler(16.0, 10.0, 0.0)
	pose["rot"]["drum"] = HeroRig.euler(drum_kick, 0.0, 0.0)
	rig.solve_limb(pose, "upperarm_L", "forearm_L", "hand_L", hand, Vector3(1.0, -0.3, -0.4))
	var anchor := _stick_anchor(rig)
	rig.orient(pose, "hand_L", HeroRig.turn(anchor, stick_direction))
	return pose


## Stick tip on the drum head: hand placed from the head along the stick.
func _barde_strike_contact(rig: HeroRig) -> Dictionary:
	var anchor := _stick_anchor(rig)
	var direction := Vector3(0.15, -0.95, -0.1).normalized()
	var hand := DRUM_HEAD + DRUM_NORMAL * 0.015 - direction * anchor.length()
	var pose := _barde_strike(rig, hand, direction, 0.0)
	var tip := rig.global_transform(pose, "hand_L") * anchor
	print("  barde: stick tip %.3f m from the drum head" % tip.distance_to(DRUM_HEAD))
	return pose

# endregion
