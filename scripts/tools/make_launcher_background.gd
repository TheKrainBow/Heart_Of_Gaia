extends SceneTree
## Writes launcher/background.bmp (resource 2 of launcher.rc) from background_source.png,
## a screenshot of the main menu: the sky and village right of the menu's title and
## buttons, scaled to the launcher window, with the menu's dark band on the left.
## Run by hand when the picture changes (the .bmp is committed):
## godot --headless --path . -s res://scripts/tools/make_launcher_background.gd

const WIDTH := 1000
const HEIGHT := 520
## The part of the 1912x1031 screenshot without menu text.
const CROP := Rect2i(620, 0, 1292, 672)


func _initialize() -> void:
	var source := Image.load_from_file(
		ProjectSettings.globalize_path("res://launcher/background_source.png")
	)
	var image := source.get_region(CROP)
	image.resize(WIDTH, HEIGHT, Image.INTERPOLATE_LANCZOS)
	image.convert(Image.FORMAT_RGB8)
	var bmp := PackedByteArray()
	var row_size := WIDTH * 3  # 3000: already a multiple of 4, no padding
	var header := PackedByteArray()
	header.resize(54)
	header.encode_u16(0, 0x4D42)
	header.encode_u32(2, 54 + row_size * HEIGHT)
	header.encode_u32(10, 54)
	header.encode_u32(14, 40)
	header.encode_s32(18, WIDTH)
	header.encode_s32(22, HEIGHT)
	header.encode_u16(26, 1)
	header.encode_u16(28, 24)
	header.encode_u32(34, row_size * HEIGHT)
	bmp.append_array(header)
	for y in range(HEIGHT - 1, -1, -1):  # bottom-up
		for x in WIDTH:
			# The menu's band: 0.78 dark at the left edge, gone at the right one.
			var dark := 0.78 * (1.0 - float(x) / WIDTH) + 0.12
			var c := image.get_pixel(x, y).lerp(Color(0.02, 0.03, 0.02), dark)
			bmp.append_array([c.b8, c.g8, c.r8])
	var file := FileAccess.open("res://launcher/background.bmp", FileAccess.WRITE)
	file.store_buffer(bmp)
	quit()
