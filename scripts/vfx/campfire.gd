extends Node3D
## Fire of the village: a flickering orange light and, optionally, flames and
## sparks (the kit's fire has embers only). Place it at the foot of the flames.

const SoundBank := preload("res://scripts/audio/sound_bank.gd")
const SoundFiles := preload("res://scripts/audio/sound_files.gd")

## Flames and sparks (the campfire); without them it is only a flickering light
## (the lantern).
@export var flames: bool = true
@export var light_range: float = 9.0
@export var light_energy: float = 2.2
## How much the light varies around its energy (0 = steady).
@export var flicker: float = 0.25
## Level of the crackling (dB). Ambience only: it must stay under every other sound and
## be heard only next to the fire. The player's "Ambiance" volume applies on top.
@export var crackle_db: float = -18.0
## Distance (m) beyond which the crackling is silent.
@export var crackle_range: float = 14.0

var _light: OmniLight3D
var _crackle: AudioStreamPlayer3D
var _time := 0.0
var _seed := randf() * 100.0


func _ready() -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.58, 0.24)
	_light.omni_range = light_range
	_light.omni_attenuation = 1.4
	_light.light_energy = light_energy
	_light.position = Vector3(0.0, 0.5 if flames else 0.0, 0.0)
	add_child(_light)
	if flames:
		add_child(_make_flames())
		add_child(_make_sparks())
		_start_crackle()


func _process(delta: float) -> void:
	_time += delta
	# Two out-of-step sines and a fast one: a lively but not strobing flicker.
	var wobble := (
		sin(_time * 7.3 + _seed) * 0.5 + sin(_time * 12.9 + _seed * 2.0) * 0.3 + sin(_time * 3.1)
	)
	_light.light_energy = light_energy * (1.0 + wobble * flicker * 0.5)
	# Loops between the fades of the file, not at its ends.
	if _crackle != null and _crackle.playing:
		if _crackle.get_playback_position() >= SoundFiles.CAMPFIRE_LOOP_END:
			_crackle.seek(SoundFiles.CAMPFIRE_LOOP_START)


func _start_crackle() -> void:
	var stream := load(SoundFiles.CAMPFIRE) as AudioStream
	if stream == null:
		return
	_crackle = AudioStreamPlayer3D.new()
	_crackle.stream = stream
	_crackle.bus = SoundBank.BUS_AMBIENCE
	_crackle.volume_db = crackle_db
	_crackle.unit_size = 2.5
	_crackle.max_distance = crackle_range
	_crackle.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
	_crackle.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_crackle)
	# Each fire starts at its own place in the file, so two fires never crackle in sync.
	_crackle.play(randf_range(SoundFiles.CAMPFIRE_LOOP_START, SoundFiles.CAMPFIRE_LOOP_END - 10.0))


func _make_flames() -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.amount = 22
	particles.lifetime = 0.9
	particles.position = Vector3(0.0, 0.12, 0.0)
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 0.22
	particles.direction = Vector3.UP
	particles.spread = 12.0
	particles.gravity = Vector3.ZERO
	particles.initial_velocity_min = 0.35
	particles.initial_velocity_max = 0.8
	particles.scale_amount_min = 0.7
	particles.scale_amount_max = 1.2
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 0.6))
	shrink.add_point(Vector2(0.3, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = shrink
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.35, 0.9))
	ramp.add_point(0.5, Color(1.0, 0.45, 0.12, 0.7))
	ramp.set_color(2, Color(0.8, 0.12, 0.05, 0.0))
	particles.color_ramp = ramp
	particles.mesh = _quad(0.36)
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles


func _make_sparks() -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.amount = 8
	particles.lifetime = 1.8
	particles.position = Vector3(0.0, 0.3, 0.0)
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 0.2
	particles.direction = Vector3.UP
	particles.spread = 25.0
	particles.gravity = Vector3(0.0, 0.25, 0.0)
	particles.initial_velocity_min = 0.6
	particles.initial_velocity_max = 1.4
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.8, 0.3, 1.0))
	ramp.set_color(1, Color(1.0, 0.3, 0.05, 0.0))
	particles.color_ramp = ramp
	particles.mesh = _quad(0.035)
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles


func _quad(size: float) -> QuadMesh:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.disable_receive_shadows = true
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size * 1.5)
	quad.material = material
	return quad
