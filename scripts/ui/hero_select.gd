extends Node3D
## Hero choice: the three heroes stand in a row on the village plaza, in plain view
## of the camp and the forest. Hovering one (mouse, or left / right keys) lights it
## from above, with a beam, floating motes and its name; clicking it (or Enter)
## enters the village with that hero. Escape goes back to the main menu.
## Online (in a Net room), the heroes already taken by the others stay dimmed under
## their player's name and cannot be chosen; a list of the room's players shows
## who has chosen what, and who is still choosing.
## The set (village, light) is menu_backdrop.gd, the camera is in hero_select.tscn;
## the heroes, their lights and the interface are built here.

const LEVEL_SCENE := "res://scenes/world/village.tscn"
const TITLE_SCENE := "res://scenes/ui/main_menu.tscn"
const SHAFT_SHADER := preload("res://assets/shaders/light_shaft.gdshader")
## Share of the full light a hero taken by another player keeps.
const TAKEN_LIGHT := 0.3
## Left to right on screen.
const HERO_ORDER: PackedStringArray = ["Gardien", "Archer", "Barde"]
## Serif faces tried in order for the titles (the first one installed is used).
const TITLE_FONTS: PackedStringArray = [
	"Cinzel", "Trajan Pro", "Palatino Linotype", "Book Antiqua", "Georgia", "serif"
]

## Distance between two heroes (metres).
@export var spacing: float = 2.2
## Where the row of heroes stands (the village plaza, south of the campfire).
@export var stage_position: Vector3 = Vector3(0.0, 0.0, 7.0)
## Height of the light above the floor (metres) and its cone half angle (degrees).
@export var light_height: float = 4.2
@export var light_angle: float = 20.0
@export var light_energy: float = 14.0
@export var light_color: Color = Color(1.0, 0.9, 0.74)
## Seconds for the light to come up on a hero, or fade from it.
@export var fade_time: float = 0.35
@export var name_color: Color = Color(0.98, 0.9, 0.7)
@export var name_size: int = 64

var _hovered := ""
## Per hero: {"light": SpotLight3D, "shaft": ShaderMaterial, "motes": CPUParticles3D,
## "label": Label, "spot": Node3D (feet), "weight": float}.
var _stands: Dictionary = {}
var _stage: Node3D
## Hero name -> name of the player who took it (online only).
var _taken: Dictionary = {}
var _roster_label: Label
var _status_label: Label

@onready var _camera: Camera3D = $Camera3D


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_stage = Node3D.new()
	_stage.name = "Stage"
	_stage.position = stage_position
	add_child(_stage)
	var title_font := _title_font()
	var ui := CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	var columns := HBoxContainer.new()
	columns.set_anchors_preset(Control.PRESET_FULL_RECT)
	columns.add_theme_constant_override("separation", 0)
	root.add_child(columns)

	for i in HERO_ORDER.size():
		var hero_name := HERO_ORDER[i]
		var x := (i - (HERO_ORDER.size() - 1) * 0.5) * spacing
		_stands[hero_name] = _build_stand(hero_name, Vector3(x, 0.0, 0.0))
		columns.add_child(_build_column(hero_name))
		var label := _make_label(hero_name, title_font, name_size, name_color)
		label.modulate.a = 0.0
		root.add_child(label)
		_stands[hero_name]["label"] = label

	var title := _make_label("Heart of Gaïa", title_font, 40, Color(0.75, 0.72, 0.62, 0.8))
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_KEEP_SIZE)
	title.position.y = 48.0
	root.add_child(title)
	var hint := _make_label(
		"Choisis ton esprit  ·  Échap : retour", title_font, 22, Color(0.6, 0.6, 0.55, 0.7)
	)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_KEEP_SIZE)
	hint.position.y -= 48.0
	root.add_child(hint)

	_status_label = _make_label("", title_font, 26, Color(1.0, 0.72, 0.35))
	_status_label.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_KEEP_SIZE
	)
	_status_label.position.y -= 100.0
	root.add_child(_status_label)
	if Net.in_room():
		_roster_label = Label.new()
		_roster_label.position = Vector2(48.0, 40.0)
		_roster_label.add_theme_font_size_override("font_size", 24)
		_roster_label.add_theme_color_override("font_color", name_color)
		_roster_label.add_theme_constant_override("outline_size", 6)
		_roster_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.02, 0.9))
		_roster_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(_roster_label)
		Net.roster_changed.connect(_refresh_roster)
		Net.hero_claimed.connect(_on_hero_claimed)
		Net.hero_refused.connect(_on_hero_refused)
		Net.connection_lost.connect(_leave)
		_refresh_roster()


func _process(delta: float) -> void:
	var step := delta / maxf(fade_time, 0.01)
	for hero_name in _stands:
		var stand: Dictionary = _stands[hero_name]
		var taken := _taken.has(hero_name)
		var target := 1.0 if hero_name == _hovered else 0.0
		if taken:
			# Dimmed, with the name of its player always readable.
			target = TAKEN_LIGHT
		var weight := move_toward(stand["weight"], target, step)
		stand["weight"] = weight
		var eased := smoothstep(0.0, 1.0, weight)
		(stand["light"] as SpotLight3D).light_energy = light_energy * eased
		(stand["shaft"] as ShaderMaterial).set_shader_parameter("intensity", eased)
		var motes := stand["motes"] as CPUParticles3D
		motes.emitting = weight > 0.0
		motes.color = Color(1.0, 0.92, 0.75, eased)
		var label := stand["label"] as Label
		label.modulate = Color(0.78, 0.78, 0.78, 0.95) if taken else Color(1.0, 1.0, 1.0, eased)
		# Under the hero's feet, rising a little as it appears.
		var feet := _camera.unproject_position((stand["spot"] as Node3D).global_position)
		label.position = feet + Vector2(-label.size.x * 0.5, 12.0 + 10.0 * (1.0 - eased))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		# Mark the event handled first: once the scene changes, this node has no viewport.
		get_viewport().set_input_as_handled()
		_leave()
		return
	# Arrows before anything is hovered: start from the middle hero.
	var arrow := event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")
	if _hovered.is_empty() and arrow:
		hover(HERO_ORDER[floori(HERO_ORDER.size() * 0.5)])
		get_viewport().set_input_as_handled()


## Lights hero_name (one of HERO_ORDER) and focuses its column.
func hover(hero_name: String) -> void:
	if not _stands.has(hero_name):
		return
	_hovered = hero_name
	var column := _stands[hero_name].get("column") as Control
	if column != null and not column.has_focus():
		column.grab_focus()


func hovered_hero() -> String:
	return _hovered


## Light level of a hero, 0 (in the dark) to 1 (lit).
func light_weight(hero_name: String) -> float:
	return float(_stands[hero_name]["weight"]) if _stands.has(hero_name) else 0.0


func _select(hero_name: String) -> void:
	if _taken.has(hero_name):
		_status_label.text = "%s a déjà pris ce héros." % _taken[hero_name]
		return
	if Net.in_room():
		# The village comes once the server confirms: someone else may be faster.
		Net.claim_hero(hero_name)
		return
	_enter_village(hero_name)


func _enter_village(hero_name: String) -> void:
	Game.selected_hero = hero_name
	get_tree().change_scene_to_file(LEVEL_SCENE)


func _leave() -> void:
	get_tree().change_scene_to_file.call_deferred(TITLE_SCENE)


func _on_hero_claimed(hero_name: String) -> void:
	_enter_village(hero_name)


func _on_hero_refused(_hero_name: String, message: String) -> void:
	_status_label.text = message


## Updates who took which hero, and the list of the room's players.
func _refresh_roster() -> void:
	_taken.clear()
	var lines: PackedStringArray = [
		"Salle : %s  (%d/%d)" % [Net.room, Net.roster.size(), Net.MAX_PLAYERS]
	]
	for entry: Dictionary in Net.roster:
		var hero_name: String = entry["hero"]
		if hero_name.is_empty():
			lines.append("  %s : choisit…" % entry["name"])
		else:
			_taken[hero_name] = entry["name"]
			lines.append("  %s : %s" % [entry["name"], hero_name])
	_roster_label.text = "\n".join(lines)
	for hero_name in _stands:
		var label := _stands[hero_name]["label"] as Label
		label.text = (
			"%s\n(%s)" % [hero_name, _taken[hero_name]] if _taken.has(hero_name) else hero_name
		)
		label.reset_size()
	_status_label.text = ""


## The hero facing the camera, its light from above, the beam and the motes.
func _build_stand(hero_name: String, at: Vector3) -> Dictionary:
	var stand := Node3D.new()
	stand.name = hero_name
	stand.position = at
	_stage.add_child(stand)
	var hero := (load(Game.HERO_SCENES[hero_name]) as PackedScene).instantiate() as Node3D
	hero.rotation.y = PI  # The heroes face -Z; the camera looks from +Z.
	stand.add_child(hero)

	var light := SpotLight3D.new()
	light.position = Vector3(0.0, light_height, 0.25)
	light.rotation.x = -PI / 2.0
	light.spot_angle = light_angle
	light.spot_angle_attenuation = 0.6
	light.spot_range = light_height + 2.0
	light.light_color = light_color
	light.light_energy = 0.0
	light.shadow_enabled = true
	stand.add_child(light)

	var shaft_material := ShaderMaterial.new()
	shaft_material.shader = SHAFT_SHADER
	shaft_material.set_shader_parameter("tint", light_color)
	shaft_material.set_shader_parameter("half_height", light_height * 0.5)
	shaft_material.set_shader_parameter("intensity", 0.0)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.12
	cone.bottom_radius = light_height * tan(deg_to_rad(light_angle)) * 0.85
	cone.height = light_height
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 32
	cone.rings = 1
	var shaft := MeshInstance3D.new()
	shaft.mesh = cone
	shaft.material_override = shaft_material
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shaft.position = Vector3(0.0, light_height * 0.5, 0.25)
	stand.add_child(shaft)

	var motes := _make_motes()
	motes.position = Vector3(0.0, light_height * 0.45, 0.25)
	stand.add_child(motes)

	var spot := Node3D.new()
	spot.position = Vector3(0.0, 0.0, 0.55)
	stand.add_child(spot)
	return {"light": light, "shaft": shaft_material, "motes": motes, "spot": spot, "weight": 0.0}


## Dust floating slowly in the beam.
func _make_motes() -> CPUParticles3D:
	var motes := CPUParticles3D.new()
	motes.emitting = false
	motes.amount = 28
	motes.lifetime = 4.0
	motes.preprocess = 4.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(0.6, light_height * 0.45, 0.6)
	motes.direction = Vector3.UP
	motes.spread = 180.0
	motes.gravity = Vector3(0.0, -0.03, 0.0)
	motes.initial_velocity_min = 0.02
	motes.initial_velocity_max = 0.08
	motes.scale_amount_min = 0.5
	motes.scale_amount_max = 1.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	ramp.add_point(0.5, Color(1.0, 1.0, 1.0, 0.8))
	motes.color_ramp = ramp
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.016, 0.016)
	quad.material = material
	motes.mesh = quad
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return motes


## Invisible full-height button over the hero's third of the screen.
func _build_column(hero_name: String) -> Button:
	var column := Button.new()
	column.name = hero_name
	column.flat = true
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.focus_mode = Control.FOCUS_ALL
	for style in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		column.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	column.mouse_entered.connect(func() -> void: hover(hero_name))
	column.focus_entered.connect(func() -> void: hover(hero_name))
	column.pressed.connect(_select.bind(hero_name))
	_stands[hero_name]["column"] = column
	return column


func _title_font() -> Font:
	var system := SystemFont.new()
	system.font_names = TITLE_FONTS
	system.font_weight = 600
	var font := FontVariation.new()
	font.base_font = system
	font.spacing_glyph = 6
	return font


## Centred title text: pale, thin dark outline, warm halo.
static func _make_label(text: String, font: Font, size: int, color: Color) -> Label:
	var settings := LabelSettings.new()
	settings.font = font
	settings.font_size = size
	settings.font_color = color
	settings.outline_size = maxi(2, roundi(size / 24.0))
	settings.outline_color = Color(0.05, 0.04, 0.02, 0.9)
	settings.shadow_size = roundi(size / 4.0)
	settings.shadow_color = Color(1.0, 0.72, 0.35, 0.18)
	settings.shadow_offset = Vector2.ZERO
	var label := Label.new()
	label.text = text
	label.label_settings = settings
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.reset_size()
	return label
