extends CanvasLayer
## Developer aids. F3 shows the frame rate, F4 draws the hitboxes (decor in cyan,
## characters in orange, areas in green) around the hero. The player adds this.

const RADIUS := 30.0
const SCAN_EVERY := 0.5
const MARKER := &"debug_hitbox"
const COLORS := {
	"static": Color(0.2, 0.9, 1.0), "body": Color(1.0, 0.55, 0.1), "area": Color(0.3, 1.0, 0.3)
}

var _label: Label
var _show_hitboxes := false
var _scan_in := 0.0
var _materials := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_label = Label.new()
	_label.position = Vector2(12, 8)
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", Color(1, 1, 0.6))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 5)
	_label.visible = false
	add_child(_label)
	for key in COLORS:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(COLORS[key], 0.28)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.no_depth_test = true
		material.render_priority = 100
		_materials[key] = material


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_F3:
		_label.visible = not _label.visible
	elif key.keycode == KEY_F4:
		_show_hitboxes = not _show_hitboxes
		_scan_in = 0.0
		if not _show_hitboxes:
			_clear()


func _process(delta: float) -> void:
	if _label.visible:
		var draws := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
		)
		_label.text = (
			"%d FPS  (%.1f ms)\nappels de rendu: %d\nF4: hitboxes %s"
			% [
				Engine.get_frames_per_second(),
				1000.0 / maxf(Engine.get_frames_per_second(), 1.0),
				draws,
				"ON" if _show_hitboxes else "off"
			]
		)
	if _show_hitboxes:
		_scan_in -= delta
		if _scan_in <= 0.0:
			_scan_in = SCAN_EVERY
			_scan()


## Draws the shapes near the hero, forgets the ones that are far.
func _scan() -> void:
	var hero := get_parent() as Node3D
	if hero == null:
		return
	var centre := hero.global_position
	for node in get_tree().root.find_children("*", "CollisionShape3D", true, false):
		var shape_node := node as CollisionShape3D
		var existing := shape_node.get_node_or_null("DebugHitbox")
		var near := shape_node.global_position.distance_to(centre) < RADIUS
		if shape_node.shape == null or shape_node.disabled:
			near = false
		# The ground slab would cover everything.
		if shape_node.shape is BoxShape3D and (shape_node.shape as BoxShape3D).size.x > 100.0:
			near = false
		if existing != null:
			if not near:
				existing.queue_free()
			continue
		if near:
			_draw(shape_node)


func _draw(shape_node: CollisionShape3D) -> void:
	var kind := "static"
	var parent := shape_node.get_parent()
	if parent is CharacterBody3D:
		kind = "body"
	elif parent is Area3D:
		kind = "area"
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "DebugHitbox"
	mesh_instance.mesh = shape_node.shape.get_debug_mesh()
	mesh_instance.material_override = _materials[kind]
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.set_meta(MARKER, true)
	shape_node.add_child(mesh_instance)


func _clear() -> void:
	for node in get_tree().root.find_children("DebugHitbox", "MeshInstance3D", true, false):
		node.queue_free()
