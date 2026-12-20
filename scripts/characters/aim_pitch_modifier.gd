extends SkeletonModifier3D
## Tilts the upper body up or down after the animation so that the aim follows
## the camera pitch. Each bone of bone_names takes an equal share of the angle,
## around the hero's left-right axis. The hero blends it in with influence.

@export var bone_names: PackedStringArray = ["spine", "chest"]
## Radians, positive when looking up.
@export var pitch: float = 0.0
@export var max_pitch: float = deg_to_rad(70.0)


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or bone_names.is_empty():
		return
	var share := clampf(pitch, -max_pitch, max_pitch) / bone_names.size()
	for bone_name in bone_names:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var parent := skeleton.get_bone_parent(bone)
		var parent_basis := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
		# The hero faces +Z in skeleton space: raising the aim is a negative turn about +X.
		var axis := (parent_basis.inverse() * Vector3.RIGHT).normalized()
		var turned := Quaternion(axis, -share) * skeleton.get_bone_pose_rotation(bone)
		skeleton.set_bone_pose_rotation(bone, turned)
