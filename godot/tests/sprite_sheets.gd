extends SceneTree
## Dev tool: saves every faction's soldier sprite sheets as PNGs, to look at the art.
##   godot --headless --path godot -s res://tests/sprite_sheets.gd -- --out <dir>

func _initialize() -> void:
	var out := "user://sprite_sheets"
	var args := OS.get_cmdline_user_args()
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out)
	var db := DefaultData.create()
	var t0 := Time.get_ticks_msec()
	var n := 0
	for f in db.factions:
		# One picture per faction: the first look variant of every class and the general, one row each, scaled up.
		var sheets: Array = []
		for cls in UnitDef.UnitClass.values():
			sheets.append(SoldierSprites.sheet(cls, f.color, false, f.id))
		sheets.append(SoldierSprites.sheet(UnitDef.UnitClass.CAVALRY, f.color, true, f.id))
		n += sheets.size()
		var w := SoldierSprites.HORSE_WIDTH * SoldierSprites.FRAMES
		var h := SoldierSprites.FOOT_HEIGHT
		var img := Image.create_empty(w, h * (sheets.size() + 2), false, Image.FORMAT_RGBA8)
		img.fill(Color(0.45, 0.52, 0.32))
		for k in sheets.size():
			var sh: SoldierSprites.Sheet = sheets[k]
			var src := sh.texture.get_image()
			img.blend_rect(src, Rect2i(0, 0, src.get_width(), sh.frame_size.y), Vector2i(0, k * h))
		# Other look variants of the line infantry.
		var inf: SoldierSprites.Sheet = sheets[0]
		var src := inf.texture.get_image()
		img.blend_rect(src, Rect2i(0, h, src.get_width(), h * 2), Vector2i(0, sheets.size() * h))
		img.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
		img.save_png("%s/%s.png" % [out, f.id])
		# Close-up: a few key frames of every class (idle, walk, run, wind-up, strike, block, hit, death).
		var keys := [0, 3, 7, 10, 11, 13, 14, 17]
		var fw := SoldierSprites.HORSE_WIDTH
		var zoom := Image.create_empty(fw * keys.size(), h * sheets.size(), false, Image.FORMAT_RGBA8)
		zoom.fill(Color(0.45, 0.52, 0.32))
		for k in sheets.size():
			var sh: SoldierSprites.Sheet = sheets[k]
			var src2 := sh.texture.get_image()
			for j in keys.size():
				zoom.blend_rect(src2, Rect2i(keys[j] * sh.frame_size.x, 0, sh.frame_size.x, sh.frame_size.y), Vector2i(j * fw, k * h))
		zoom.resize(zoom.get_width() * 4, zoom.get_height() * 4, Image.INTERPOLATE_NEAREST)
		zoom.save_png("%s/%s_zoom.png" % [out, f.id])
	print("%d sheets in %d ms" % [n, Time.get_ticks_msec() - t0])
	quit()
