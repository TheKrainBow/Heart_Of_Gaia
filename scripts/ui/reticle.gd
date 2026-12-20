extends Control
## Aiming reticle drawn at the centre of the screen: a dot and four ticks.

@export var color: Color = Color(1.0, 1.0, 1.0, 0.9)
@export var outline_color: Color = Color(0.0, 0.0, 0.0, 0.5)
@export var gap: float = 7.0
@export var tick_length: float = 9.0
@export var width: float = 2.0


func _draw() -> void:
	var centre := size * 0.5
	for pass_color in [outline_color, color]:
		var grow := 1.0 if pass_color == outline_color else 0.0
		draw_circle(centre, width + grow, pass_color)
		for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var from: Vector2 = centre + direction * (gap - grow)
			var to: Vector2 = centre + direction * (gap + tick_length + grow)
			draw_line(from, to, pass_color, width + grow * 2.0, true)
