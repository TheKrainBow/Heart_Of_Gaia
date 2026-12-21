extends CanvasLayer
## Talking to the special villagers: a prompt "E - Talk to X" shows near one, and the
## interact key opens a dialog (the game pauses, the mouse is freed). The dialog
## lists what the villager will offer to improve the hero; the upgrades themselves
## come later. The player adds this to the level.

const ACCENT := Color(1.0, 0.72, 0.35)
const RANGE := 3.0

var _prompt: Label
var _dialog: PanelContainer
var _title: Label
var _subtitle: Label
var _words: Label
var _offers: VBoxContainer
var _current: Node3D
var _speaker: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 40
	_build()


func is_open() -> bool:
	return _dialog.visible


## The special villager close enough to talk to, or null.
func nearby(from: Vector3) -> Node3D:
	var best: Node3D = null
	var best_distance := RANGE
	for npc in get_tree().get_nodes_in_group(&"npc_special"):
		var distance := from.distance_to((npc as Node3D).global_position)
		if distance < best_distance:
			best_distance = distance
			best = npc
	return best


func open_dialog(npc: Node3D) -> void:
	_speaker = npc
	var info: Dictionary = npc.info
	_title.text = info.get("label", "")
	_subtitle.text = info.get("title", "")
	_words.text = "« %s »" % String(Array(info.get("lines", [""])).pick_random())
	for child in _offers.get_children():
		child.queue_free()
	for offer: String in info.get("offers", []):
		var row := Label.new()
		row.text = "• " + offer
		_offers.add_child(row)
	_dialog.visible = true
	_prompt.visible = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_dialog() -> void:
	_dialog.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_delta: float) -> void:
	if _dialog.visible:
		return
	var hero := get_tree().get_first_node_in_group(&"player") as Node3D
	_current = nearby(hero.global_position) if hero != null else null
	_prompt.visible = _current != null
	if _current != null:
		_prompt.text = "[E]  Parler — %s" % _current.display_name()


func _unhandled_input(event: InputEvent) -> void:
	if _dialog.visible:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact"):
			close_dialog()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") and _current != null and not get_tree().paused:
		open_dialog(_current)
		get_viewport().set_input_as_handled()


func _build() -> void:
	_prompt = Label.new()
	_prompt.visible = false
	_prompt.add_theme_font_size_override("font_size", 22)
	_prompt.add_theme_color_override("font_color", ACCENT)
	_prompt.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_prompt.add_theme_constant_override("outline_size", 6)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.offset_top = -190.0
	_prompt.offset_bottom = -150.0
	_prompt.offset_left = -300.0
	_prompt.offset_right = 300.0
	add_child(_prompt)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	_dialog = PanelContainer.new()
	_dialog.visible = false
	_dialog.custom_minimum_size = Vector2(520.0, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.05, 0.94)
	style.border_color = Color(ACCENT, 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(26)
	_dialog.add_theme_stylebox_override("panel", style)
	centre.add_child(_dialog)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_dialog.add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_color_override("font_color", ACCENT)
	column.add_child(_title)
	_subtitle = Label.new()
	_subtitle.modulate = Color(1.0, 1.0, 1.0, 0.6)
	column.add_child(_subtitle)
	_words = Label.new()
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.custom_minimum_size = Vector2(460.0, 0.0)
	column.add_child(_words)
	var heading := Label.new()
	heading.text = "PROPOSERA BIENTÔT"
	heading.add_theme_font_size_override("font_size", 14)
	heading.add_theme_color_override("font_color", ACCENT)
	column.add_child(heading)
	_offers = VBoxContainer.new()
	column.add_child(_offers)
	var close := Button.new()
	close.text = "Fermer"
	close.custom_minimum_size = Vector2(140.0, 36.0)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(close_dialog)
	column.add_child(close)
