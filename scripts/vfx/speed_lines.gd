extends CPUParticles3D
## Discreet white speed lines around a hero thrown forward (the Gardien's leap).
## Top level: the owner places it ahead of the body with -Z along the motion.
## Lines appear around it and stay in the world, drifting slowly backwards, so
## they stream past the hero. Toggle with emitting.

const SHADER := preload("res://assets/shaders/speed_line.gdshader")

## Length of a line (metres).
@export var line_length: float = 0.7


func _init() -> void:
	emitting = false
	top_level = true
	amount = 14
	lifetime = 0.35
	local_coords = false
	emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emission_box_extents = Vector3(0.55, 0.7, 0.5)
	# Backwards, slightly spread; no gravity.
	direction = Vector3(0.0, 0.0, 1.0)
	spread = 4.0
	gravity = Vector3.ZERO
	initial_velocity_min = 2.0
	initial_velocity_max = 3.5
	particle_flag_align_y = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	ramp.add_point(0.25, Color(1.0, 1.0, 1.0, 1.0))
	color_ramp = ramp

	# A thin three-sided prism along Y: a line from every side.
	var line := CylinderMesh.new()
	line.top_radius = 0.004
	line.bottom_radius = 0.004
	line.height = line_length
	line.radial_segments = 3
	line.rings = 1
	line.cap_top = false
	line.cap_bottom = false
	var material := ShaderMaterial.new()
	material.shader = SHADER
	line.material = material
	mesh = line
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
