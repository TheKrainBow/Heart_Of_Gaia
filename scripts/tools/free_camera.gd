extends Camera3D
## Free-fly camera for test scenes.
## move_* keys move on the ground, E/Q go up/down, hold right mouse to look around.

@export var move_speed: float = 4.0
@export var look_sensitivity: float = 0.003

var _looking := false


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_RIGHT:
		_looking = button.pressed
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _looking else Input.MOUSE_MODE_VISIBLE
		return
	var motion := event as InputEventMouseMotion
	if motion != null and _looking:
		rotate_y(-motion.relative.x * look_sensitivity)
		rotate_object_local(Vector3.RIGHT, -motion.relative.y * look_sensitivity)


func _process(delta: float) -> void:
	var planar := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := global_basis.x * planar.x + global_basis.z * planar.y
	if Input.is_physical_key_pressed(KEY_E):
		direction += Vector3.UP
	if Input.is_physical_key_pressed(KEY_Q):
		direction += Vector3.DOWN
	global_position += direction.normalized() * move_speed * delta
