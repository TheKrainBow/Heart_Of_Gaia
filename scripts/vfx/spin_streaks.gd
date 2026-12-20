extends Node3D
## Discreet white speed streaks circling a hero who spins on itself (the Barde's
## air jump). Add it as a child of the turning hero: the streaks turn with it and
## their tails trail behind. Frees itself after lifetime.

const SHADER := preload("res://assets/shaders/spin_streaks.gdshader")
## Rings of streaks: [radius, height of the centre above the feet, half height] (metres).
const LAYERS: Array = [[0.5, 1.0, 0.6], [0.68, 0.85, 0.7]]

@export var lifetime: float = 0.6

var _age := 0.0
var _materials: Array[ShaderMaterial] = []


func _ready() -> void:
	for i in LAYERS.size():
		var layer: Array = LAYERS[i]
		var mesh := CylinderMesh.new()
		mesh.top_radius = layer[0]
		mesh.bottom_radius = layer[0]
		mesh.height = 2.0 * layer[2]
		mesh.cap_top = false
		mesh.cap_bottom = false
		mesh.radial_segments = 48
		mesh.rings = 1
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("seed", float(i))
		material.set_shader_parameter("half_height", layer[2] * 0.85)
		material.set_shader_parameter("progress", 0.0)
		_materials.append(material)
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.position.y = layer[1]
		add_child(instance)


func _process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	for material in _materials:
		material.set_shader_parameter("progress", _age / lifetime)
