extends RefCounted
## Rest skeleton of a hero plus the maths used to author its animations in code:
## poses, forward kinematics, two-bone IK, prop placement, keyframing.
##
## Skeleton space: +Y up, the hero faces +Z, its left is +X. Every bone of these
## rigs has an identity rest rotation, so a pose rotation is the bone's local rotation.
##
## A pose is a Dictionary {"rot": {bone: Quaternion}, "pos": {bone: Vector3},
## "scale": {bone: float}}. Missing entries mean rest (or default_scales).

const CYCLE_SAMPLES := 20

var skeleton: Skeleton3D
## Track path of the skeleton seen from the AnimationPlayer root, e.g. "Esprit_Archer/Skeleton3D".
var track_prefix: String
## Uniform scale of a bone when a pose does not set it (bone name -> float).
var default_scales: Dictionary = {}


func _init(skel: Skeleton3D, prefix: String) -> void:
	skeleton = skel
	track_prefix = prefix
	for bone in skeleton.get_bone_count():
		if not skeleton.get_bone_rest(bone).basis.is_equal_approx(Basis()):
			push_error("hero_rig: bone %s has a rest rotation" % skeleton.get_bone_name(bone))


static func euler(x: float, y: float, z: float) -> Quaternion:
	return Quaternion.from_euler(Vector3(deg_to_rad(x), deg_to_rad(y), deg_to_rad(z)))


static func new_pose() -> Dictionary:
	return {"rot": {}, "pos": {}, "scale": {}}


## Shortest rotation taking direction from onto direction to.
static func turn(from: Vector3, to: Vector3) -> Basis:
	return Basis(Quaternion(from.normalized(), to.normalized()))


func has_bone(bone: String) -> bool:
	return skeleton.find_bone(bone) >= 0


func rest_origin(bone: String) -> Vector3:
	return skeleton.get_bone_rest(skeleton.find_bone(bone)).origin


func parent_of(bone: String) -> String:
	return skeleton.get_bone_name(skeleton.get_bone_parent(skeleton.find_bone(bone)))


## Transform of bone in skeleton space for this pose.
func global_transform(pose: Dictionary, bone: String) -> Transform3D:
	var index := skeleton.find_bone(bone)
	var result := Transform3D()
	while index >= 0:
		var bone_name := skeleton.get_bone_name(index)
		var origin: Vector3 = pose["pos"].get(bone_name, skeleton.get_bone_rest(index).origin)
		var rotation: Quaternion = pose["rot"].get(bone_name, Quaternion.IDENTITY)
		result = Transform3D(Basis(rotation), origin) * result
		index = skeleton.get_bone_parent(index)
	return result


## Two-bone IK: rotates upper and lower so that the rest origin of end reaches
## target (skeleton space), the middle joint bending toward the pole direction.
## Out-of-reach targets are clamped to the limb length.
func solve_limb(
	pose: Dictionary, upper: String, lower: String, end: String, target: Vector3, pole: Vector3
) -> void:
	var parent_global := global_transform(pose, parent_of(upper))
	var root := parent_global * rest_origin(upper)
	var a := rest_origin(lower)
	var b := rest_origin(end)
	var to_target := target - root
	var reach := clampf(
		to_target.length(), absf(a.length() - b.length()) + 0.001, a.length() + b.length() - 0.001
	)
	var cos_inner := (
		(a.length_squared() + b.length_squared() - reach * reach) / (2.0 * a.length() * b.length())
	)
	var wanted := PI - acos(clampf(cos_inner, -1.0, 1.0))
	var axis := a.cross(b)
	if axis.length_squared() < 1e-10:
		axis = a.cross(Vector3.RIGHT)
	var lower_rotation := Quaternion(axis.normalized(), wanted - a.angle_to(b))
	var end_local := a + lower_rotation * b
	var upper_global := _frame(to_target, pole) * _frame(end_local, a).transposed()
	pose["rot"][upper] = Quaternion(
		(parent_global.basis.inverse() * upper_global).orthonormalized()
	)
	pose["rot"][lower] = lower_rotation


## Local rotation of bone such that its skeleton-space basis is global_basis.
func orient(pose: Dictionary, bone: String, global_basis: Basis) -> void:
	var parent_basis := global_transform(pose, parent_of(bone)).basis
	pose["rot"][bone] = Quaternion((parent_basis.inverse() * global_basis).orthonormalized())


## Moves and turns a prop bone (arrow, bow string...) so that anchor, a point
## given relative to the bone origin in its rest frame, lands on anchor_global
## with the bone basis equal to global_basis.
func place(
	pose: Dictionary, bone: String, global_basis: Basis, anchor: Vector3, anchor_global: Vector3
) -> void:
	var parent_global := global_transform(pose, parent_of(bone))
	pose["pos"][bone] = parent_global.affine_inverse() * (anchor_global - global_basis * anchor)
	pose["rot"][bone] = Quaternion((parent_global.basis.inverse() * global_basis).orthonormalized())


## Animation from keyed poses. keys: Array of [time, pose]. Every bone but the
## root gets a rotation track; hips and every moved bone a position track;
## default_scales bones and every scaled bone a (stepped) scale track.
func build(keys: Array, length: float, loop: bool) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var moved := {"hips": true}
	var scaled := default_scales.duplicate()
	for key in keys:
		for bone in key[1]["pos"]:
			moved[bone] = true
		for bone in key[1]["scale"]:
			scaled[bone] = true
	for index in range(1, skeleton.get_bone_count()):
		var bone := skeleton.get_bone_name(index)
		var path := NodePath("%s:%s" % [track_prefix, bone])
		var track := _add_track(anim, Animation.TYPE_ROTATION_3D, path)
		for key in keys:
			anim.rotation_track_insert_key(
				track, key[0], key[1]["rot"].get(bone, Quaternion.IDENTITY)
			)
		if moved.has(bone):
			track = _add_track(anim, Animation.TYPE_POSITION_3D, path)
			for key in keys:
				anim.position_track_insert_key(
					track, key[0], key[1]["pos"].get(bone, rest_origin(bone))
				)
		if scaled.has(bone):
			track = _add_track(anim, Animation.TYPE_SCALE_3D, path)
			anim.track_set_interpolation_type(track, Animation.INTERPOLATION_NEAREST)
			for key in keys:
				var value: float = key[1]["scale"].get(bone, default_scales.get(bone, 1.0))
				anim.scale_track_insert_key(track, key[0], Vector3.ONE * value)
	return anim


## Looping animation sampled from pose_at(phase), phase in [0, 1).
func build_cycle(length: float, pose_at: Callable) -> Animation:
	var keys: Array = []
	for sample in CYCLE_SAMPLES:
		var phase := float(sample) / CYCLE_SAMPLES
		keys.append([phase * length, pose_at.call(phase)])
	return build(keys, length, true)


func _add_track(anim: Animation, type: Animation.TrackType, path: NodePath) -> int:
	var track := anim.add_track(type)
	anim.track_set_path(track, path)
	anim.track_set_interpolation_type(track, Animation.INTERPOLATION_CUBIC)
	return track


## Orthonormal basis whose X axis is forward and whose Y axis points toward side.
static func _frame(forward: Vector3, side: Vector3) -> Basis:
	var x := forward.normalized()
	var y := side - x * side.dot(x)
	if y.length_squared() < 1e-10:
		y = x.cross(Vector3.BACK if absf(x.z) < 0.9 else Vector3.UP)
	y = y.normalized()
	return Basis(x, y, x.cross(y))
