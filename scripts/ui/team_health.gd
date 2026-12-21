extends CanvasLayer
## The hearts the heroes share, at the top of the screen. A blow on any of them takes one; with
## none left they come back after a while (there is no defeat yet).

const FULL := Color(0.9, 0.16, 0.22)
const EMPTY := Color(0.16, 0.08, 0.1, 0.75)
const OUTLINE := Color(0.05, 0.02, 0.03, 0.9)
## Size of a heart and space between two (px), distance from the top.
const SIZE := 30.0
const GAP := 10.0
const TOP := 18.0
const REFILL_TIME := 5.0

## Hearts left.
var health := Net.TEAM_HEALTH

var _canvas: Control


func _ready() -> void:
	layer = 40
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hearts)
	add_child(_canvas)


## Sets the hearts left (what the server says online).
func set_health(value: int) -> void:
	value = clampi(value, 0, Net.TEAM_HEALTH)
	if value == health:
		return
	health = value
	if _canvas != null:
		_canvas.queue_redraw()


## A heart is lost; alone, they come back REFILL_TIME after the last one.
func lose() -> void:
	set_health(health - 1)
	if health == 0:
		get_tree().create_timer(REFILL_TIME).timeout.connect(
			func() -> void: set_health(Net.TEAM_HEALTH)
		)


func _draw_hearts() -> void:
	var total := Net.TEAM_HEALTH * SIZE + (Net.TEAM_HEALTH - 1) * GAP
	var left := (_canvas.size.x - total) / 2.0
	for i in Net.TEAM_HEALTH:
		var center := Vector2(left + i * (SIZE + GAP) + SIZE / 2.0, TOP + SIZE / 2.0)
		var points := PackedVector2Array()
		for step in 33:
			var t := step * TAU / 32.0
			var x := 16.0 * pow(sin(t), 3.0)
			var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
			points.append(center + Vector2(x, y) * SIZE / 34.0)
		_canvas.draw_colored_polygon(points, FULL if i < health else EMPTY)
		_canvas.draw_polyline(points, OUTLINE, 2.0, true)
