extends CanvasLayer
## Short verdict shown in the middle of the screen ("Parfait!", "Trop tôt!"...): it
## rises a little and fades. Added to the level once; call show_text on it.

const RISE := 36.0
const LIFETIME := 0.9

var _label: Label
var _tween: Tween


## The popup of this level, created on first use.
static func of(level: Node) -> CanvasLayer:
	var existing := level.get_node_or_null("JudgementPopup")
	if existing != null:
		return existing
	var popup := (load("res://scripts/ui/judgement_popup.gd") as GDScript).new() as CanvasLayer
	popup.name = "JudgementPopup"
	level.add_child(popup)
	return popup


func _ready() -> void:
	layer = 45
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.position.y = 190.0
	_label.add_theme_font_size_override("font_size", 52)
	_label.add_theme_constant_override("outline_size", 12)
	_label.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 0.95))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.modulate.a = 0.0
	add_child(_label)


func show_text(text: String, color: Color) -> void:
	if _tween != null:
		_tween.kill()
	_label.text = text
	_label.add_theme_color_override("font_color", color)
	_label.modulate.a = 1.0
	_label.position.y = 190.0
	_label.pivot_offset = _label.size * 0.5
	_label.scale = Vector2.ONE * 1.25
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_label, "scale", Vector2.ONE, 0.12)
	_tween.tween_property(_label, "position:y", 190.0 - RISE, LIFETIME)
	_tween.tween_property(_label, "modulate:a", 0.0, 0.3).set_delay(LIFETIME - 0.3)


func text() -> String:
	return _label.text
