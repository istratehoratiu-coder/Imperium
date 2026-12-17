class_name CampaignMap
extends Node2D
## Draws the Risk-style campaign board: the painted map of Europe (one raster, regions tinted by owner via a
## palette shader), towns with owner banners, armies standing next to their town, and province labels.
## World coordinates are the raster's pixels (x right, y down; 30 pixels per degree of latitude).

const PARCHMENT := Color(0.86, 0.8, 0.64)
const INDEPENDENT_FILL := Color(0.74, 0.71, 0.62)
const BORDER_LINE := Color(0.3, 0.22, 0.14)
const SELECTED_BORDER := Color(1.0, 0.85, 0.3)
const MOVE_COLOR := Color(0.35, 0.85, 0.35)
const CONQUER_COLOR := Color(1.0, 0.6, 0.15)
const ATTACK_COLOR := Color(0.95, 0.15, 0.1)
const RING_COLOR := Color(1.0, 0.85, 0.3)
const OWNER_TINT := 0.4
const TOWN_SCALE := 0.8
const ARMY_SCALE := 0.75

var manager: CampaignManager
var raster: MapRasterData
var hovered: ProvinceState

var _provinces: Array[ProvinceState] = [] # index = region index in the raster
var _fill_image: Image
var _border_image: Image
var _fill_tex: ImageTexture
var _border_tex: ImageTexture
var _board: Sprite2D
var _towns := {} # ProvinceState -> {root, banner, label, badge, half_width}
var _armies_root: Node2D
var _army_nodes: Array[Dictionary] = [] # {army, rect (world), root}
var _labels: Array[Control] = []


func setup(m: CampaignManager, r: MapRasterData) -> void:
	manager = m
	raster = r
	_provinces.assign(manager.state.provinces)
	_build_board()
	var towns_root := Node2D.new()
	towns_root.name = "Towns"
	add_child(towns_root)
	_armies_root = Node2D.new()
	_armies_root.name = "Armies"
	add_child(_armies_root)
	for p in _provinces:
		_create_town(towns_root, p)
	manager.state_changed.connect(_on_state_changed)
	manager.selection_changed.connect(refresh)
	_on_state_changed()


func map_size() -> Vector2:
	return Vector2(raster.width(), raster.height())


## Longitude/latitude to world (raster pixel) coordinates.
func to_world(lon_lat: Vector2) -> Vector2:
	return raster.map_to_pixel(EuropeGeography.to_map(lon_lat))


func province_center(p: ProvinceState) -> Vector2:
	return to_world(p.definition.map_position)


# ------------------------------------------------------------------ picking

## The army or province under a world point. Sprites first, then the painted region.
func pick(world: Vector2) -> Dictionary:
	for i in range(_army_nodes.size() - 1, -1, -1):
		var a: Dictionary = _army_nodes[i]
		if (a.rect as Rect2).has_point(world):
			return {"army": a.army, "province": (a.army as ArmyState).province}
	for p in _provinces:
		var t: Dictionary = _towns[p]
		if (t.rect as Rect2).has_point(world):
			return {"army": null, "province": p}
	var region := raster.region_at_pixel(world)
	return {"army": null, "province": _provinces[region] if region >= 0 and region < _provinces.size() else null}


func set_hovered(p: ProvinceState) -> void:
	if p == hovered:
		return
	hovered = p
	refresh()


# ------------------------------------------------------------------ building

func _build_board() -> void:
	_fill_image = Image.create_empty(256, 1, false, Image.FORMAT_RGBA8)
	_border_image = Image.create_empty(256, 1, false, Image.FORMAT_RGBA8)
	_fill_tex = ImageTexture.create_from_image(_fill_image)
	_border_tex = ImageTexture.create_from_image(_border_image)

	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/campaign_map.gdshader")
	mat.set_shader_parameter("fill_palette", _fill_tex)
	mat.set_shader_parameter("border_palette", _border_tex)
	_set_mountain_ranges(mat)

	_board = Sprite2D.new()
	_board.name = "Board"
	_board.centered = false
	_board.texture = ImageTexture.create_from_image(raster.image)
	_board.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_board.material = mat
	add_child(_board)

	var rose := _CompassRose.new()
	rose.position = to_world(Vector2(-6.5, 46.0)) # Bay of Biscay
	add_child(rose)


## The great ranges of the map, as (lon, lat) polylines with a half-width (degrees) and a height (0-1). The board
## shader raises ridged relief along them.
const MOUNTAIN_RANGES := [
	[0.9, 1.0, [5.8, 44.2, 7.0, 45.9, 8.5, 46.4, 10.5, 46.6, 12.5, 46.9, 14.5, 46.8, 16.0, 47.4]], # Alps
	[0.55, 0.7, [8.5, 44.4, 10.5, 44.2, 12.5, 43.2, 13.6, 42.2, 15.0, 41.0, 16.2, 39.5, 16.0, 38.3]], # Apennines
	[0.5, 0.85, [-1.8, 43.1, 0.5, 42.7, 2.8, 42.4]], # Pyrenees
	[0.45, 0.6, [-7.5, 43.0, -4.5, 43.0, -2.5, 43.0]], # Cantabrian
	[0.5, 0.5, [-7.0, 40.2, -4.0, 40.6, -2.0, 41.2]], # Sistema Central
	[0.45, 0.65, [-5.5, 36.8, -3.0, 37.1, -1.0, 38.0]], # Betic
	[0.7, 0.75, [-9.0, 30.8, -6.0, 32.0, -3.0, 33.5, 0.5, 34.6, 4.0, 35.8, 7.0, 35.8, 9.0, 35.6]], # Atlas
	[0.6, 0.4, [2.3, 44.6, 3.5, 45.6]], # Massif Central
	[0.3, 0.4, [5.9, 46.4, 7.5, 47.4]], # Jura
	[0.3, 0.35, [7.0, 47.8, 7.3, 48.6, 8.2, 47.8, 8.4, 48.8]], # Vosges, Black Forest
	[0.55, 0.6, [14.5, 45.5, 16.5, 44.0, 18.5, 43.0, 19.8, 42.0, 20.5, 40.5]], # Dinaric Alps
	[0.4, 0.6, [20.8, 40.6, 21.3, 39.5, 22.0, 38.6, 22.3, 37.5]], # Pindus
	[0.4, 0.55, [22.5, 43.3, 25.0, 42.8, 27.0, 42.7]], # Haemus
	[0.4, 0.5, [23.5, 41.8, 25.5, 41.5]], # Rhodope
	[0.55, 0.6, [17.5, 48.8, 20.0, 49.3, 23.0, 48.5, 25.0, 47.5, 25.8, 46.0, 24.0, 45.5, 22.0, 45.3]], # Carpathians
	[0.3, 0.35, [12.3, 50.4, 14.3, 50.8, 15.0, 50.8, 17.0, 50.3]], # Ore Mountains, Sudetes
	[0.6, 0.75, [29.0, 37.2, 32.0, 37.0, 34.5, 37.2, 36.5, 37.8, 39.0, 38.3, 41.5, 38.6]], # Taurus
	[0.45, 0.55, [32.0, 41.2, 36.0, 41.0, 40.0, 40.6, 42.0, 41.0]], # Pontic
	[1.6, 0.3, [29.5, 39.0, 33.0, 39.2, 37.0, 39.4]], # Anatolian plateau
	[0.55, 0.95, [37.5, 44.8, 40.0, 43.5, 42.0, 42.8]], # Caucasus
	[0.3, 0.55, [35.9, 33.6, 36.4, 34.8]], # Lebanon
	[0.25, 0.5, [9.0, 42.5, 9.2, 41.6, 9.3, 40.5, 9.4, 39.7]], # Corsica, Sardinia
	[0.25, 0.55, [23.7, 35.3, 25.3, 35.1]], # Crete
	[0.25, 0.6, [14.6, 37.9, 15.0, 37.75]], # Etna
	[0.35, 0.45, [-5.5, 56.8, -3.5, 57.0]], # Highlands
	[0.3, 0.3, [-2.2, 54.8, -1.9, 53.3]], # Pennines
	[0.3, 0.35, [-3.8, 52.9, -3.6, 51.9]], # Wales
	[0.35, 0.35, [33.0, 34.9, 33.8, 35.1]], # Troodos (Cyprus)
]


func _set_mountain_ranges(mat: ShaderMaterial) -> void:
	var segs: Array[Vector4] = []
	var shape: Array[Vector2] = []
	for r: Array in MOUNTAIN_RANGES:
		var pts: Array = r[2]
		var half_width: float = r[0] * MapRasterData.PIXELS_PER_UNIT
		for i in range(0, pts.size() - 2, 2):
			var a := to_world(Vector2(pts[i], pts[i + 1]))
			var b := to_world(Vector2(pts[i + 2], pts[i + 3]))
			segs.append(Vector4(a.x, a.y, b.x, b.y))
			shape.append(Vector2(half_width, r[1]))
	mat.set_shader_parameter("ranges", segs)
	mat.set_shader_parameter("range_shape", shape)
	mat.set_shader_parameter("range_count", segs.size())
	mat.set_shader_parameter("pixels_per_degree", MapRasterData.PIXELS_PER_UNIT)
	mat.set_shader_parameter("lat_max", EuropeGeography.LAT_MAX)


func _create_town(parent: Node2D, p: ProvinceState) -> void:
	var root := Node2D.new()
	root.name = "Province_" + p.definition.id
	root.position = province_center(p)
	parent.add_child(root)

	var town := MapSettlement.new(p.definition.is_capital, p.definition.id)
	town.scale = Vector2.ONE * TOWN_SCALE
	root.add_child(town)
	var size := town.size * TOWN_SCALE

	var banner := MapSettlement.Banner.new(24.0)
	banner.scale = Vector2.ONE * TOWN_SCALE
	banner.position = Vector2(size.x * 0.34, -size.y * 0.55)
	root.add_child(banner)

	# Name tag under the town; kept at a constant screen size by update_label_scale().
	var tag := VBoxContainer.new()
	tag.add_theme_constant_override("separation", -2)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.theme = UiKit.theme()
	var name_label := _outlined(p.name(), 15, UiKit.TITLE)
	var city_label := _outlined(p.definition.settlement_name, 11, UiKit.TEXT)
	var badge := _outlined("", 11, UiKit.GOLD)
	tag.add_child(name_label)
	tag.add_child(city_label)
	tag.add_child(badge)
	root.add_child(tag)
	_labels.append(tag)

	_towns[p] = {
		"root": root, "banner": banner, "town": town, "tag": tag, "name": name_label, "badge": badge,
		"half_width": size.x * 0.5,
		"rect": Rect2(root.position + Vector2(-size.x * 0.5, -size.y), size),
	}


func _outlined(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.04))
	l.add_theme_constant_override("outline_size", 4)
	return l


## Keeps the town labels the same size on screen whatever the zoom.
func update_label_scale(zoom: float) -> void:
	var s := 1.0 / zoom
	for p in _provinces:
		var t: Dictionary = _towns[p]
		var tag: Control = t.tag
		tag.scale = Vector2(s, s)
		tag.size = tag.get_combined_minimum_size()
		tag.position = Vector2(-tag.size.x * 0.5 * s, 4.0)


# ------------------------------------------------------------------ armies

func _on_state_changed() -> void:
	_rebuild_armies()
	refresh()


## Simple approach: throw away all army figures and recreate them when the state changes.
func _rebuild_armies() -> void:
	UiKit.clear(_armies_root)
	_army_nodes.clear()
	for p in _provinces:
		var index := 0
		for army in manager.state.armies_in(p):
			_create_army(p, army, index)
			index += 1


func _create_army(p: ProvinceState, army: ArmyState, index: int) -> void:
	var t: Dictionary = _towns[p]
	var root := Node2D.new()
	# A row of armies to the right of the town, slightly in front of it.
	root.position = province_center(p) + Vector2(t.half_width + 14.0 + index * 26.0, 10.0)
	_armies_root.add_child(root)

	var ring := _Ring.new()
	ring.color = RING_COLOR
	ring.visible = false
	root.add_child(ring)

	var color := CampaignState.owner_color(army.owner)
	var faction_id := army.owner.definition.id if army.owner != null else ""
	var soldier_tex := SoldierSprites.create(UnitDef.UnitClass.HEAVY_INFANTRY, color, false, faction_id)
	var soldier := Sprite2D.new()
	soldier.texture = soldier_tex
	soldier.scale = Vector2.ONE * ARMY_SCALE
	var size := Vector2(soldier_tex.get_size()) * ARMY_SCALE
	soldier.position = Vector2(0, -size.y * 0.5)
	root.add_child(soldier)

	var banner := MapSettlement.Banner.new(22.0)
	banner.modulate = color
	banner.scale = Vector2.ONE * ARMY_SCALE
	banner.position = Vector2(-size.x * 0.4, -2.0)
	root.add_child(banner)

	_army_nodes.append({"army": army, "root": root, "ring": ring,
		"rect": Rect2(root.position + Vector2(-size.x * 0.5, -size.y), size)})


# ------------------------------------------------------------------ colours

func refresh() -> void:
	if raster == null:
		return
	var selected := manager.selected
	var army := manager.selected_army
	var army_can_move := manager.is_player_army(army) and army.movement_points > 0

	for i in _provinces.size():
		var p := _provinces[i]
		var owner_col := CampaignState.owner_color(p.owner)
		var fill := Color(owner_col, 0.12) if p.owner == null else Color(owner_col, OWNER_TINT)
		if army_can_move and army.province.is_neighbor_of(p):
			var tint := ATTACK_COLOR if manager.state.has_enemy_army(p, army.owner) \
				else CONQUER_COLOR if p.owner != army.owner else MOVE_COLOR
			fill = Color(Color(fill, 1.0).lerp(tint, 0.6), maxf(fill.a, 0.45))

		var is_selected := p == selected and army == null
		var is_hovered := p == hovered
		var is_neighbour := army == null and selected != null and selected.is_neighbor_of(p)
		var lighten := 0.35 if is_selected else 0.22 if is_hovered else 0.1 if is_neighbour else 0.0
		var line := owner_col.darkened(0.45) if p.owner != null else BORDER_LINE
		var border := SELECTED_BORDER if is_selected or (army != null and army.province == p) else line
		border.a = lighten
		_fill_image.set_pixel(i, 0, fill)
		_border_image.set_pixel(i, 0, border)

		var t: Dictionary = _towns[p]
		(t.banner as Node2D).modulate = CampaignState.owner_color(p.owner)
		(t.name as Label).add_theme_color_override("font_color", SELECTED_BORDER if is_selected else UiKit.TITLE)
		var armies := manager.state.armies_in(p)
		var units := 0
		for a in armies:
			units += a.units.size()
		var badge: Label = t.badge
		badge.visible = not armies.is_empty()
		badge.text = "Armată · %d unități" % units if armies.size() == 1 else "%d armate · %d unități" % [armies.size(), units]

	_fill_tex.update(_fill_image)
	_border_tex.update(_border_image)

	for a in _army_nodes:
		(a.ring as Node2D).visible = a.army == army


## Selection ring under an army.
class _Ring:
	extends Node2D
	var color := Color.YELLOW

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
		draw_arc(Vector2.ZERO, 18.0, 0.0, TAU, 40, color, 3.0, true)


## A compass rose drawn in ink and faded colour, as on old charts.
class _CompassRose:
	extends Node2D
	const INK := Color(0.2, 0.14, 0.09, 0.9)
	const RED := Color(0.62, 0.22, 0.16, 0.85)
	const PALE := Color(0.93, 0.87, 0.72, 0.9)

	func _draw() -> void:
		var r := 30.0
		draw_arc(Vector2.ZERO, r * 0.78, 0.0, TAU, 64, INK, 1.0, true)
		draw_arc(Vector2.ZERO, r * 0.7, 0.0, TAU, 64, INK, 0.6, true)
		for i in 16:
			var a := i * TAU / 16.0 - PI * 0.5
			var length := r if i % 4 == 0 else (r * 0.72 if i % 2 == 0 else r * 0.5)
			var width := r * (0.16 if i % 4 == 0 else 0.1)
			var tip := Vector2(cos(a), sin(a)) * length
			var side := Vector2(-sin(a), cos(a)) * width
			# Each point: a dark half and a light half, like a gilded star.
			draw_colored_polygon(PackedVector2Array([Vector2.ZERO, tip, side]), RED if i % 4 == 0 else INK)
			draw_colored_polygon(PackedVector2Array([Vector2.ZERO, -side, tip]), PALE)
			draw_polyline(PackedVector2Array([side, tip, -side]), INK, 0.6, true)
		draw_circle(Vector2.ZERO, 2.2, RED)
		# North: a fleur-de-lis-like flourish.
		var n := Vector2(0, -r - 4.0)
		draw_colored_polygon(PackedVector2Array([n + Vector2(0, -6), n + Vector2(3, 0), n + Vector2(0, -1.5), n + Vector2(-3, 0)]), RED)
		draw_polyline(PackedVector2Array([n + Vector2(0, -6), n + Vector2(3, 0), n + Vector2(0, -1.5), n + Vector2(-3, 0), n + Vector2(0, -6)]), INK, 0.6, true)
