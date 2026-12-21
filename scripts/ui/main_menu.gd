extends Node3D
## Main menu: the village camp seen from a slowly swaying camera, in daylight, with
## the choices Host a game, Join a game, Settings and Quit. Hosting creates a
## room on the game server, joining enters an existing one (by its name); either one
## leads to the hero choice (hero_select.tscn). See Net.
## The set is menu_backdrop.gd; the interface is built here.

const HERO_SELECT_SCENE := "res://scenes/ui/hero_select.tscn"
const SettingsPanel := preload("res://scripts/ui/settings_panel.gd")
const TITLE_FONTS: PackedStringArray = [
	"Cinzel", "Trajan Pro", "Palatino Linotype", "Book Antiqua", "Georgia", "serif"
]
const ACCENT := Color(1.0, 0.72, 0.35)
const BUTTON_SIZE := Vector2(300.0, 50.0)

## Where the camera looks, its distance behind the plaza and how far it sways.
@export var look_target: Vector3 = Vector3(0.0, 1.5, -2.0)
@export var camera_height: float = 8.0
@export var camera_distance: float = 24.0
@export var sway_degrees: float = 14.0
@export var sway_period: float = 40.0

var _time := 0.0
var _home: Control
var _join: Control
var _settings: Control
var _address: LineEdit
var _room: LineEdit
var _player: LineEdit
var _status: Label
var _online_title: Label
var _online_button: Button
var _home_status: Label
var _host_button: Button
## True on the online page when it creates a room, false when it joins one.
var _creating := true

@onready var _camera: Camera3D = $Camera3D


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Coming back from a game: no session left open.
	Game.leave_game()
	_build_ui()
	_sway(0.0)
	Net.room_entered.connect(_on_room_entered)
	Net.room_failed.connect(_on_room_failed)
	_home_status.text = Net.notice
	Net.notice = ""


func _process(delta: float) -> void:
	_time += delta
	_sway(_time)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _home.visible:
		_show(_home)
		get_viewport().set_input_as_handled()


## Name of the visible page: "home", "online" or "settings".
func page() -> String:
	if _join.visible:
		return "online"
	if _settings.visible:
		return "settings"
	return "home"


## Creates (or joins, see _creating) the room on the server; the answer comes from
## Net.room_entered or Net.room_failed.
func submit() -> void:
	var player_name := _player.text.strip_edges()
	Settings.player_name = player_name if not player_name.is_empty() else "Joueur"
	Settings.server_address = _address.text.strip_edges()
	Settings.room_name = _room.text.strip_edges()
	Settings.save_settings()
	_set_status("Connexion à %s…" % Settings.server_address)
	_online_button.disabled = true
	if _creating:
		Net.create_room(Settings.server_address, Settings.room_name, Settings.player_name)
	else:
		Net.join_room(Settings.server_address, Settings.room_name, Settings.player_name)


func _sway(time: float) -> void:
	var angle := deg_to_rad(sway_degrees) * sin(time * TAU / sway_period)
	var offset := Vector3(sin(angle), 0.0, cos(angle)) * camera_distance
	_camera.position = Vector3(look_target.x, camera_height, 2.0) + offset
	_camera.look_at(look_target)


func _on_room_entered(_room_name: String) -> void:
	_go_to_hero_select()


func _on_room_failed(message: String) -> void:
	_online_button.disabled = false
	_set_status(message)


func _go_to_hero_select() -> void:
	get_tree().change_scene_to_file(HERO_SELECT_SCENE)


func _show(page_control: Control) -> void:
	for control in [_home, _join, _settings]:
		(control as Control).visible = control == page_control
	if page_control == _home:
		Settings.save_settings()
		_home_status.text = ""
		_host_button.grab_focus()
	elif page_control == _join:
		_set_status("")
		_room.grab_focus()


func _set_status(text: String) -> void:
	_status.text = text


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)

	# Soft dark band on the left so the text reads over the bright camp.
	var band := TextureRect.new()
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray(
		[Color(0.02, 0.03, 0.02, 0.78), Color(0.02, 0.03, 0.02, 0.0)]
	)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	band.texture = texture
	band.set_anchors_preset(Control.PRESET_FULL_RECT)
	band.anchor_right = 0.5
	band.stretch_mode = TextureRect.STRETCH_SCALE
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(band)

	_home = _build_home()
	_join = _build_online()
	_settings = _build_settings()
	for page_control in [_home, _join, _settings]:
		root.add_child(page_control)
	_show(_home)


func _build_home() -> Control:
	var page_root := MarginContainer.new()
	page_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	page_root.add_theme_constant_override("margin_left", 110)
	page_root.add_theme_constant_override("margin_top", 110)
	page_root.add_theme_constant_override("margin_bottom", 90)
	page_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_root.add_child(column)

	var title := _title_label("Heart of Gaïa", 76, Color(0.98, 0.92, 0.76))
	column.add_child(title)
	var subtitle := _title_label("Jeu de rythme coopératif", 24, Color(0.82, 0.8, 0.7, 0.9))
	column.add_child(subtitle)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 36.0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)

	_host_button = _button("Héberger une partie")
	_host_button.pressed.connect(_open_online.bind(true))
	column.add_child(_host_button)
	var join_button := _button("Rejoindre une partie")
	join_button.pressed.connect(_open_online.bind(false))
	column.add_child(join_button)
	var settings_button := _button("Paramètres")
	settings_button.pressed.connect(func() -> void: _show(_settings))
	column.add_child(settings_button)
	var quit_button := _button("Quitter")
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	column.add_child(quit_button)
	_home_status = Label.new()
	_home_status.add_theme_color_override("font_color", ACCENT)
	column.add_child(_home_status)
	return page_root


func _build_online() -> Control:
	var card := _card("Partie en ligne")
	var column := card.get_meta("column") as VBoxContainer
	_online_title = (column.get_child(0) as Label)
	_player = _field(column, "Ton nom", Settings.player_name, Net.MAX_NAME_LENGTH)
	_address = _field(
		column,
		"Serveur (adresse IP ou nom, port %d)" % Net.DEFAULT_PORT,
		Settings.server_address,
		64
	)
	_room = _field(
		column,
		"Nom de la salle (%d joueurs au plus)" % Net.MAX_PLAYERS,
		Settings.room_name,
		Net.MAX_ROOM_LENGTH
	)
	for field in [_player, _address, _room]:
		(field as LineEdit).text_submitted.connect(func(_text: String) -> void: submit())
	_status = Label.new()
	_status.add_theme_color_override("font_color", ACCENT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(380.0, 44.0)
	column.add_child(_status)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(buttons)
	var back := _small_button("Retour")
	back.pressed.connect(func() -> void: _show(_home))
	buttons.add_child(back)
	_online_button = _small_button("Créer la salle")
	_online_button.pressed.connect(submit)
	buttons.add_child(_online_button)
	return card


## Opens the online page to create a room (true) or to join one (false).
func _open_online(creating: bool) -> void:
	_creating = creating
	_online_title.text = "Héberger une partie" if creating else "Rejoindre une partie"
	_online_button.text = "Créer la salle" if creating else "Rejoindre"
	_online_button.disabled = false
	_show(_join)


## A captioned text field added to column.
func _field(column: VBoxContainer, caption: String, text: String, max_length: int) -> LineEdit:
	var hint := Label.new()
	hint.text = caption
	column.add_child(hint)
	var edit := LineEdit.new()
	edit.text = text
	edit.max_length = max_length
	edit.custom_minimum_size = Vector2(380.0, 40.0)
	column.add_child(edit)
	return edit


func _build_settings() -> Control:
	var card := _card("Paramètres")
	var column := card.get_meta("column") as VBoxContainer
	column.add_child(SettingsPanel.new())
	var back := _small_button("Retour")
	back.pressed.connect(func() -> void: _show(_home))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(back)
	return card


## Centred card with a title over a dimmed screen; its content goes in the VBoxContainer
## kept in the metadata "column".
func _card(title_text: String) -> Control:
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(shade)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", SettingsPanel.card_style())
	panel.custom_minimum_size = Vector2(560.0, 0.0)
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", ACCENT)
	column.add_child(title)
	var wrapper := Control.new()
	wrapper.set_anchors_preset(Control.PRESET_FULL_RECT)
	wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrapper.add_child(holder)
	wrapper.add_child(centre)
	wrapper.set_meta("column", column)
	return wrapper


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = BUTTON_SIZE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 22)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return button


func _small_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150.0, 40.0)
	return button


func _title_label(text: String, size: int, color: Color) -> Label:
	var system := SystemFont.new()
	system.font_names = TITLE_FONTS
	system.font_weight = 600
	var font := FontVariation.new()
	font.base_font = system
	font.spacing_glyph = 4
	var label_settings := LabelSettings.new()
	label_settings.font = font
	label_settings.font_size = size
	label_settings.font_color = color
	label_settings.outline_size = maxi(3, roundi(size / 16.0))
	label_settings.outline_color = Color(0.05, 0.04, 0.02, 0.9)
	label_settings.shadow_size = roundi(size / 5.0)
	label_settings.shadow_color = Color(1.0, 0.72, 0.35, 0.22)
	label_settings.shadow_offset = Vector2.ZERO
	var label := Label.new()
	label.text = text
	label.label_settings = label_settings
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
