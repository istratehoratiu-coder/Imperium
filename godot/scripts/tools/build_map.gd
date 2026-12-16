extends SceneTree
## Regenerates the campaign board raster (region of every pixel, coasts, borders, land neighbours).
## Run after changing region centres or coastlines:
##   godot --headless --path godot -s res://scripts/tools/build_map.gd

func _init() -> void:
	var t := Time.get_ticks_msec()
	var db := DefaultData.create(false)
	var centres: Array[Vector2] = []
	for p in db.provinces:
		centres.append(p.region_center)
	var data := MapRasterBuilder.new().build(centres)
	for i in db.provinces.size():
		if data.region_sizes[i] == 0:
			push_warning("[Imperium] Region '%s' has no land on the map; check its centre." % db.provinces[i].id)
	var err := ResourceSaver.save(data, DefaultData.RASTER_PATH, ResourceSaver.FLAG_COMPRESS)
	print("[Imperium] Map raster %dx%d, %d regions, %d land borders -> %s (err %d) in %d ms" % [
		data.width(), data.height(), data.region_count, data.adjacency.size(), DefaultData.RASTER_PATH, err,
		Time.get_ticks_msec() - t])
	quit()
