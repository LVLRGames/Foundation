extends SceneTree
## Draws the capitals, small letters and figures of every font in this folder, and the logos of the kit, on one
## sheet: pixel/letters.png, with the place and width of each in pixel/letters.json. The game itself loads no fonts.
##   godot --headless --path . --script res://addons/foundation/city/fonts/bake.gd -- <folder with logos.png and logos.json>

const HERE := "res://addons/foundation/city/fonts/"
const SHEET := "res://addons/foundation/city/pixel/letters"
const SIGNS := " ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789&'.,-!?/:+$%#()éüöà"
## Pixels from the foot to the top of an H.
const CAPITAL := 24
const WIDTH := 2048
const GAP := 2


func _init() -> void:
	var from := OS.get_cmdline_user_args()[0].trim_suffix("/")
	var logos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(from + "/logos.json"))
	var pictures := Image.load_from_file(from + "/logos.png")
	var found: Array[Dictionary] = []
	var faces := {}
	var files := Array(DirAccess.get_files_at(ProjectSettings.globalize_path(HERE))).filter(func(file: String) -> bool: return file.get_extension() in ["ttf", "otf"])
	files.append("../pixel/Silkscreen-Regular.ttf")
	for file: String in files:
		var font := FontFile.new()
		font.load_dynamic_font(ProjectSettings.globalize_path(HERE + file))
		font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		font.hinting = TextServer.HINTING_NONE
		font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		font.generate_mipmaps = false
		# The pixel fonts only look right at whole multiples of the size they were drawn for.
		var size := 40
		if file.contains("Silkscreen"):
			size = 32
		else:
			for attempt in 4:
				size = roundi(float(size) * CAPITAL / font.get_glyph_size(0, Vector2i(size, 0), _glyph(font, size, "H")).y)
		var glyphs := {}
		var pages: Array[Image] = []
		for letter in SIGNS:
			_glyph(font, size, letter)
		for index in font.get_texture_count(0, Vector2i(size, 0)):
			var page := font.get_texture_image(0, Vector2i(size, 0), index)
			page.convert(Image.FORMAT_LA8)
			pages.append(page)
		for letter in SIGNS:
			if not font.has_char(letter.unicode_at(0)):
				continue
			var glyph := _glyph(font, size, letter)
			var advance := font.get_glyph_advance(0, size, glyph).x
			var area := font.get_glyph_uv_rect(0, Vector2i(size, 0), glyph)
			var offset := font.get_glyph_offset(0, Vector2i(size, 0), glyph)
			glyphs[letter] = [0, 0, 0, 0, 0, 0, snappedf(advance, 0.1)]
			if area.size.x < 1.0 or area.size.y < 1.0 or letter == " ":
				continue
			var cut := pages[font.get_glyph_texture_idx(0, Vector2i(size, 0), glyph)].get_region(Rect2i(area))
			var picture := Image.create_empty(cut.get_width(), cut.get_height(), false, Image.FORMAT_L8)
			for y in picture.get_height():
				for x in picture.get_width():
					if cut.get_pixel(x, y).a > 0.5:
						picture.set_pixel(x, y, Color.WHITE)
			var used := _trim(picture)
			if used.size == Vector2i.ZERO:
				continue
			glyphs[letter] = [0, 0, used.size.x, used.size.y, int(offset.x) + used.position.x, int(offset.y) + used.position.y, snappedf(advance, 0.1)]
			found.append({"picture": picture.get_region(used), "into": glyphs[letter]})
		var tall: int = glyphs["H"][3]
		faces[file.get_file().get_basename().get_slice("-", 0) + ("Bold" if file.contains("Silkscreen-Bold") else "")] = {"capital": tall, "glyphs": glyphs}
		print("%s: %d px, %d letters" % [file, size, glyphs.size()])
	var marks := {}
	for index in logos["names"].size():
		var side := int(logos["size"])
		var picture := Image.create_empty(side, side, false, Image.FORMAT_L8)
		for y in side:
			for x in side:
				if pictures.get_pixel(index % int(logos["columns"]) * side + x, index / int(logos["columns"]) * side + y).a > 0.5:
					picture.set_pixel(x, y, Color.WHITE)
		marks[logos["names"][index]] = [0, 0, side, side]
		found.append({"picture": picture, "into": marks[logos["names"][index]]})
	# Shelves, the tallest first.
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["picture"].get_height() > b["picture"].get_height())
	var at := Vector2i(GAP, GAP)
	var high := 0
	for entry in found:
		var size: Vector2i = entry["picture"].get_size()
		if at.x + size.x + GAP > WIDTH:
			at = Vector2i(GAP, at.y + high + GAP)
			high = 0
		high = maxi(high, size.y)
		entry["into"][0] = at.x
		entry["into"][1] = at.y
		at.x += size.x + GAP
	var sheet := Image.create_empty(WIDTH, ceili(float(at.y + high + GAP) / 64.0) * 64, false, Image.FORMAT_L8)
	for entry in found:
		sheet.blit_rect(entry["picture"], Rect2i(Vector2i.ZERO, entry["picture"].get_size()), Vector2i(entry["into"][0], entry["into"][1]))
	sheet.save_png(ProjectSettings.globalize_path(SHEET + ".png"))
	var file := FileAccess.open(ProjectSettings.globalize_path(SHEET + ".json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"size": [sheet.get_width(), sheet.get_height()], "logos": marks, "faces": faces}))
	print("Sheet %s with %d pictures" % [sheet.get_size(), found.size()])
	quit()


static func _glyph(font: FontFile, size: int, letter: String) -> int:
	var glyph := font.get_glyph_index(size, letter.unicode_at(0), 0)
	font.render_glyph(0, Vector2i(size, 0), glyph)
	return glyph


static func _trim(picture: Image) -> Rect2i:
	var first := picture.get_size()
	var last := Vector2i(-1, -1)
	for y in picture.get_height():
		for x in picture.get_width():
			if picture.get_pixel(x, y).r > 0.5:
				first = first.min(Vector2i(x, y))
				last = last.max(Vector2i(x, y))
	return Rect2i(first, last - first + Vector2i.ONE) if last.x >= 0 else Rect2i()
