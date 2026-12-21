extends Node3D
## Grass blades everywhere around the camera (see assets/shaders/grass_blades.gdshader:
## a fixed set of clumps wrapped around the camera). The amount follows the terrain
## quality of the Settings: low, medium and high keep more clumps over a wider area.
## clear_radius leaves a circle without grass (the village plaza).

const SHADER := preload("res://assets/shaders/grass_blades.gdshader")
## Per terrain quality: radius of the grass area (m) and clumps per square metre.
const RADIUS: Array = [20.0, 27.0, 36.0]
const DENSITY: Array = [3.5, 5.0, 7.0]
const BLADES_PER_CLUMP := 7

## No grass inside this circle (centre x, z and radius, metres).
@export var clear_center: Vector2 = Vector2.ZERO
@export var clear_radius: float = 0.0

var _instance: MultiMeshInstance3D
var _material: ShaderMaterial
var _built_quality := -1

var _holes: Array[Vector4] = []
var _hole_depths: Array[float] = []


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_instance = MultiMeshInstance3D.new()
	_instance.name = "Blades"
	_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_instance.material_override = _material
	add_child(_instance)
	Settings.changed.connect(_rebuild)
	_rebuild()


## Number of grass clumps drawn.
func clump_count() -> int:
	return _instance.multimesh.instance_count if _instance.multimesh != null else 0


## Boxes without grass: Vector4(x, z, yaw, half width) with Vector2 half depth beside it.
func set_holes(boxes: Array[Vector4], depths: Array[float]) -> void:
	_holes = boxes
	_hole_depths = depths
	if _material != null:
		_apply_holes()


func _apply_holes() -> void:
	var first := PackedVector4Array()
	var second := PackedVector4Array()
	for i in mini(_holes.size(), 16):
		var hole := _holes[i]
		first.append(Vector4(hole.x, hole.y, cos(hole.z), sin(hole.z)))
		second.append(Vector4(hole.w, _hole_depths[i], 0.0, 0.0))
	while first.size() < 16:
		first.append(Vector4.ZERO)
		second.append(Vector4.ZERO)
	_material.set_shader_parameter("hole_count", mini(_holes.size(), 16))
	_material.set_shader_parameter("hole_a", first)
	_material.set_shader_parameter("hole_b", second)


func _rebuild() -> void:
	if Settings.terrain_quality == _built_quality:
		return
	_built_quality = Settings.terrain_quality
	var radius: float = RADIUS[_built_quality]
	var side := radius * 2.0
	var count := int(side * side * float(DENSITY[_built_quality]))
	_material.set_shader_parameter("patch_size", side)
	_material.set_shader_parameter("fade_start", radius * 0.62)
	_material.set_shader_parameter("fade_end", radius)
	_material.set_shader_parameter("clear_center", clear_center)
	_material.set_shader_parameter("clear_radius", clear_radius)

	_apply_holes()

	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	# Per instance: a 3x4 transform (translation only) then the custom data.
	var buffer := PackedFloat32Array()
	buffer.resize(count * 16)
	for i in count:
		var at := i * 16
		buffer[at] = 1.0
		buffer[at + 3] = rng.randf() * side
		buffer[at + 5] = 1.0
		buffer[at + 10] = 1.0
		buffer[at + 11] = rng.randf() * side
		buffer[at + 12] = rng.randf() * TAU
		buffer[at + 13] = rng.randf_range(0.75, 1.35)
		buffer[at + 14] = rng.randf()
		buffer[at + 15] = rng.randf()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _clump_mesh()
	multimesh.instance_count = count
	multimesh.buffer = buffer
	# The shader moves the clumps around the camera: never cull the set.
	multimesh.custom_aabb = AABB(Vector3(-1000.0, -2.0, -1000.0), Vector3(2000.0, 8.0, 2000.0))
	_instance.multimesh = multimesh


## A clump: a few tapered blades leaning every way. UV.y is the height ratio
## (0 at the root, 1 at the tip), used by the shader to bend and colour them.
func _clump_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for blade in BLADES_PER_CLUMP:
		var angle := rng.randf() * TAU
		var root := Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(0.0, 0.14)
		var across := Vector3(cos(angle + 1.2), 0.0, sin(angle + 1.2))
		var lean := Vector3(cos(angle + 0.4), 0.0, sin(angle + 0.4)) * rng.randf_range(0.04, 0.2)
		var height := rng.randf_range(0.14, 0.3)
		var width := rng.randf_range(0.025, 0.04)
		var first := vertices.size()
		var rows := [[0.0, 1.0, 0.0], [0.55, 0.75, 0.25], [1.0, 0.0, 1.0]]
		for row: Array in rows:
			var at: Vector3 = root + lean * row[2] * row[2] + Vector3.UP * height * row[0]
			var half: float = width * row[1]
			if half <= 0.0:
				vertices.append(at)
				uvs.append(Vector2(0.5, row[0]))
				normals.append(Vector3.UP)
			else:
				vertices.append(at - across * half)
				vertices.append(at + across * half)
				uvs.append(Vector2(0.0, row[0]))
				uvs.append(Vector2(1.0, row[0]))
				normals.append(Vector3.UP)
				normals.append(Vector3.UP)
		# Two quads (rows 0-1) and the tip triangle.
		indices.append_array(
			[
				first,
				first + 1,
				first + 2,
				first + 1,
				first + 3,
				first + 2,
				first + 2,
				first + 3,
				first + 4
			]
		)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
