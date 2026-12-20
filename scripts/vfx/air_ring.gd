extends Node3D
## Air ring under the hero's feet at the air jump: a thin white circle that widens
## a little and fades out quickly, then frees itself. Add it to the level, not to
## the hero (it must not turn with a flip), at the feet; set carry_velocity to the
## hero's horizontal velocity so it stays under the feet while it fades.

const SHADER := preload("res://assets/shaders/air_ring.gdshader")

## Seconds from forming to gone.
@export var lifetime: float = 0.28
## Width of the quad the circle is drawn on (metres): the circle ends at about
## 95% of it.
@export var size: float = 1.1
## Horizontal velocity the ring moves with (m/s): the hero's at the push-off.
var carry_velocity := Vector3.ZERO

var _age := 0.0
var _material: ShaderMaterial


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(size, size)
	var quad := MeshInstance3D.new()
	quad.mesh = mesh
	quad.material_override = _material
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(quad)
	_material.set_shader_parameter("progress", 0.0)


func _process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	global_position += Vector3(carry_velocity.x, 0.0, carry_velocity.z) * delta
	_material.set_shader_parameter("progress", _age / lifetime)
