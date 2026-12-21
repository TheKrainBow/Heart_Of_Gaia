extends VBoxContainer
## The settings (shadows, terrain and hero quality, LOD distance, volumes), shared by
## the pause menu and the main menu. Changes apply at once; the Settings autoload
## saves them (call Settings.save_settings() when the panel is closed).

const ACCENT := Color(1.0, 0.72, 0.35)
const SFX := &"Effets"
const AMBIENCE := &"Ambiance"

var _lod_label: Label


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	add_child(section("Graphismes"))
	var grid := _grid()
	add_child(grid)
	var shadows := CheckButton.new()
	shadows.button_pressed = Settings.shadows
	shadows.toggled.connect(
		func(on: bool) -> void:
			Settings.shadows = on
			Settings.apply_later()
	)
	_row(grid, "Ombres", shadows)
	_row(grid, "Qualité du terrain", _quality_picker(Settings.terrain_quality, _on_terrain_picked))
	_row(
		grid,
		"Qualité des héros et entités",
		_quality_picker(Settings.hero_quality, _on_hero_picked)
	)
	_lod_label = Label.new()
	_lod_label.custom_minimum_size = Vector2(48.0, 0.0)
	var lod_slider := _slider(
		Settings.LOD_SCALE_RANGE.x, Settings.LOD_SCALE_RANGE.y, 0.25, Settings.lod_scale
	)
	lod_slider.value_changed.connect(
		func(value: float) -> void:
			Settings.lod_scale = value
			_update_lod_label()
			Settings.apply_later()
	)
	var lod_box := HBoxContainer.new()
	lod_box.add_child(lod_slider)
	lod_box.add_child(_lod_label)
	_row(grid, "Distance du LOD", lod_box)
	_update_lod_label()

	add_child(section("Son"))
	var sound := _grid()
	add_child(sound)
	_volume_row(sound, "Volume général", Settings.volume_master, "master", &"drum_hit", SFX)
	_volume_row(sound, "Effets", Settings.volume_sfx, "sfx", &"step", SFX)
	_volume_row(
		sound, "Ambiance (tambour)", Settings.volume_ambience, "ambience", &"drum_soft", AMBIENCE
	)


static func section(text: String) -> Label:
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", ACCENT)
	return label


static func card_style(alpha: float = 0.94) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.06, alpha)
	style.border_color = Color(ACCENT, 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(26)
	return style


func _volume_row(
	grid: GridContainer,
	label: String,
	value: float,
	key: String,
	preview: StringName,
	bus: StringName
) -> void:
	var slider := _slider(0.0, 1.0, 0.05, value)
	slider.value_changed.connect(
		func(new_value: float) -> void:
			match key:
				"master":
					Settings.volume_master = new_value
				"sfx":
					Settings.volume_sfx = new_value
				"ambience":
					Settings.volume_ambience = new_value
			Settings.apply_volumes()
	)
	# A sample at the chosen volume once the slider is released.
	slider.drag_ended.connect(func(_changed: bool) -> void: Audio.play(preview, -3.0, 0.0, bus))
	_row(grid, label, slider)


func _on_terrain_picked(index: int) -> void:
	Settings.terrain_quality = index
	Settings.apply_later()


func _on_hero_picked(index: int) -> void:
	Settings.hero_quality = index
	Settings.apply_later()


func _update_lod_label() -> void:
	_lod_label.text = "×%.2f" % Settings.lod_scale


func _quality_picker(selected: int, on_picked: Callable) -> OptionButton:
	var picker := OptionButton.new()
	for quality in Settings.QUALITY_NAMES:
		picker.add_item(quality)
	picker.selected = selected
	picker.item_selected.connect(on_picked)
	picker.custom_minimum_size = Vector2(160.0, 0.0)
	return picker


func _slider(from: float, to: float, step: float, value: float) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = from
	slider.max_value = to
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(230.0, 28.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return slider


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 8)
	return grid


func _row(grid: GridContainer, label: String, control: Control) -> void:
	var text := Label.new()
	text.text = label
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(text)
	control.size_flags_horizontal = Control.SIZE_SHRINK_END
	grid.add_child(control)
