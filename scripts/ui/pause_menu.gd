extends CanvasLayer
## Pause menu (Escape): pauses the game, frees the mouse and shows the settings
## panel (settings_panel.gd). Changes apply at once and are saved by the Settings
## autoload.
## The player adds it to the level.

const SettingsPanel := preload("res://scripts/ui/settings_panel.gd")
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const ACCENT := Color(1.0, 0.72, 0.35)
const PANEL_WIDTH := 560.0

var _panel: PanelContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	_build()
	_close()


func is_open() -> bool:
	return _panel.visible


func toggle() -> void:
	if is_open():
		_close()
	else:
		_open()


func _unhandled_input(event: InputEvent) -> void:
	# Another menu (a dialog) holds the pause: leave Escape to it.
	if get_tree().paused and not is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		toggle()
		get_viewport().set_input_as_handled()


func _open() -> void:
	_panel.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close() -> void:
	Settings.save_settings()
	_panel.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _to_main_menu() -> void:
	Settings.save_settings()
	Game.leave_game()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_panel)
	_panel.add_child(shade)

	var centre := CenterContainer.new()
	_panel.add_child(centre)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	card.add_theme_stylebox_override("panel", SettingsPanel.card_style())
	centre.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	card.add_child(column)

	var title := Label.new()
	title.text = "Pause"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", ACCENT)
	column.add_child(title)

	column.add_child(SettingsPanel.new())

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(buttons)
	var resume := _button("Reprendre")
	resume.pressed.connect(_close)
	buttons.add_child(resume)
	var main_menu := _button("Menu principal")
	main_menu.pressed.connect(_to_main_menu)
	buttons.add_child(main_menu)
	var quit := _button("Quitter")
	quit.pressed.connect(func() -> void: get_tree().quit())
	buttons.add_child(quit)


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150.0, 38.0)
	return button
