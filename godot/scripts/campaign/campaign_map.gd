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
const OWNER_TINT := 0.55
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
var _town_tex: ImageTexture
var _capital_tex: ImageTexture
var _banner_tex: ImageTexture
var _labels: Array[Control] = []


func setup(m: CampaignManager, r: MapRasterData) -> void:
	manager = m
	raster = r
	_provinces.assign(manager.state.provinces)
	_build_board()
	_town_tex = MapSprites.town(false)
	_capital_tex = MapSprites.town(true)
	_banner_tex = MapSprites.banner()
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

	_board = Sprite2D.new()
	_board.name = "Board"
	_board.centered = false
	_board.texture = ImageTexture.create_from_image(raster.image)
	_board.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_board.material = mat
	add_child(_board)


func _create_town(parent: Node2D, p: ProvinceState) -> void:
	var root := Node2D.new()
	root.name = "Province_" + p.definition.id
	root.position = province_center(p)
	parent.add_child(root)

	var tex := _capital_tex if p.definition.is_capital else _town_tex
	var size := Vector2(tex.get_size()) * TOWN_SCALE
	var town := Sprite2D.new()
	town.texture = tex
	town.scale = Vector2.ONE * TOWN_SCALE
	town.position = Vector2(0, -size.y * 0.5)
	root.add_child(town)

	var banner := Sprite2D.new()
	banner.texture = _banner_tex
	banner.scale = Vector2.ONE * TOWN_SCALE
	banner.position = Vector2(size.x * 0.42, -size.y * 0.55 - 14.0 * TOWN_SCALE)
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

	var banner := Sprite2D.new()
	banner.texture = _banner_tex
	banner.modulate = color
	banner.scale = Vector2.ONE * ARMY_SCALE
	banner.position = Vector2(-size.x * 0.45, -size.y * 0.7)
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
		var fill := INDEPENDENT_FILL if p.owner == null else PARCHMENT.lerp(p.owner.color(), OWNER_TINT)
		if army_can_move and army.province.is_neighbor_of(p):
			var tint := ATTACK_COLOR if manager.state.has_enemy_army(p, army.owner) \
				else CONQUER_COLOR if p.owner != army.owner else MOVE_COLOR
			fill = fill.lerp(tint, 0.5)

		var is_selected := p == selected and army == null
		var is_hovered := p == hovered
		var is_neighbour := army == null and selected != null and selected.is_neighbor_of(p)
		var lighten := 0.35 if is_selected else 0.22 if is_hovered else 0.1 if is_neighbour else 0.0
		fill = fill.lerp(Color.WHITE, lighten)
		var border := SELECTED_BORDER if is_selected or (army != null and army.province == p) else BORDER_LINE
		_fill_image.set_pixel(i, 0, fill)
		_border_image.set_pixel(i, 0, border)

		var t: Dictionary = _towns[p]
		(t.banner as Sprite2D).modulate = CampaignState.owner_color(p.owner)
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
