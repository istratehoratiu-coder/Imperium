class_name UiIcons
extends RefCounted
## Pictograms for the campaign interface: one pixel-art picture per building (drawn in code, like the map sprites)
## and, for units, the regiment's own soldier in its faction's kit (the same figure as on the battlefield).
## Replace with real art later by loading textures with the same ids.

const SIZE := 32

const OUTLINE := Color(0.12, 0.09, 0.07)
const WOOD := Color(0.5, 0.33, 0.17)
const WOOD_DARK := Color(0.36, 0.23, 0.12)
const STRAW := Color(0.86, 0.72, 0.34)
const STRAW_DARK := Color(0.68, 0.53, 0.22)
const FIELD := Color(0.42, 0.6, 0.24)
const FIELD_DARK := Color(0.3, 0.46, 0.17)
const ROOF := Color(0.72, 0.33, 0.2)
const ROOF_DARK := Color(0.55, 0.24, 0.14)
const STONE := Color(0.78, 0.74, 0.66)
const STONE_DARK := Color(0.58, 0.54, 0.48)
const MARBLE := Color(0.95, 0.93, 0.88)
const MARBLE_SHADE := Color(0.8, 0.78, 0.74)
const GOLD := Color(0.95, 0.78, 0.28)
const GOLD_DARK := Color(0.72, 0.55, 0.16)
const CLOTH_RED := Color(0.75, 0.16, 0.14)
const CLOTH_WHITE := Color(0.93, 0.9, 0.82)
const IRON := Color(0.72, 0.72, 0.76)
const IRON_DARK := Color(0.47, 0.48, 0.52)
const SACK := Color(0.82, 0.74, 0.56)
const DOOR := Color(0.22, 0.15, 0.1)

static var _buildings := {}
static var _units := {}


## The pictogram of a building (32 x 32), cached per building id.
static func building(b: BuildingDef) -> Texture2D:
	var id := b.id if b != null else ""
	if _buildings.has(id):
		return _buildings[id]
	var c := PixelCanvas.new(SIZE, SIZE)
	match id:
		"farm": _farm(c)
		"granary": _granary(c)
		"market": _market(c)
		"forum": _forum(c)
		"barracks": _barracks(c)
		"stables": _stables(c)
		_: _house(c)
	c.add_outline(OUTLINE)
	var tex := c.to_texture()
	_buildings[id] = tex
	return tex


## The picture of a unit: one of its soldiers, dressed as `owner`'s faction dresses that class.
static func unit(u: UnitDef, owner: FactionState) -> Texture2D:
	var color := CampaignState.owner_color(owner)
	var faction_id := owner.definition.id if owner != null else ""
	var key := "%s|%d|%s" % [faction_id, u.unit_class, color.to_html()]
	if _units.has(key):
		return _units[key]
	# The battlefield frame has room around the figure for its animations: crop to the soldier, centred in a square.
	var img := SoldierSprites.create(u.unit_class, color, false, faction_id).get_image()
	var used := img.get_used_rect()
	var side := maxi(used.size.x, used.size.y) + 2
	var square := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	square.blit_rect(img, used, Vector2i((side - used.size.x) / 2, side - used.size.y - 1))
	var tex := ImageTexture.create_from_image(square)
	_units[key] = tex
	return tex


## A framed pictogram for the UI: the picture scaled up without blurring, on a dark tile.
## `tint` colours the tile's border (e.g. the faction colour for units).
static func framed(tex: Texture2D, size: int, tint := Color(0, 0, 0, 0)) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color8(18, 14, 10, 235)
	sb.border_color = tint if tint.a > 0.0 else UiKit.PANEL_BORDER.darkened(0.2)
	sb.set_border_width_all(2 if tint.a > 0.0 else 1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(2)
	frame.add_theme_stylebox_override("panel", sb)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rect := TextureRect.new()
	rect.texture = tex
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(size, size)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(rect)
	return frame


# ------------------------------------------------------------------ drawings (origin bottom-left)

## Ploughed field in front, a small barn and a sheaf of wheat.
static func _farm(c: PixelCanvas) -> void:
	for row in 4:
		c.rect(1, 1 + row * 2, 30, 1, FIELD if row % 2 == 0 else FIELD_DARK)
		c.rect(1, 2 + row * 2, 30, 1, STRAW_DARK if row % 2 == 0 else FIELD)
	# Barn
	c.rect(4, 9, 14, 10, WOOD)
	c.rect(4, 9, 14, 1, WOOD_DARK)
	c.roof(2, 19, 19, 11, 26, ROOF)
	c.rect(9, 9, 4, 6, DOOR)
	c.line(9, 9, 12, 14, WOOD)
	c.line(12, 9, 9, 14, WOOD)
	# Wheat sheaf
	for i in 5:
		var x := 21 + i * 2
		c.line(25, 10, x, 22, STRAW)
		c.rect(x - 1, 21, 2, 3, STRAW)
	c.rect(23, 14, 5, 1, STRAW_DARK)


## Round stone storehouse with a conical roof and sacks of grain.
static func _granary(c: PixelCanvas) -> void:
	c.rect(7, 2, 14, 17, STONE)
	c.rect(7, 2, 3, 17, STONE_DARK)
	for y in [6, 11, 16]:
		c.rect(7, y, 14, 1, STONE_DARK)
	c.roof(5, 22, 19, 14, 29, STRAW)
	c.line(14, 29, 7, 20, STRAW_DARK)
	c.line(14, 29, 20, 20, STRAW_DARK)
	c.rect(12, 2, 5, 7, DOOR)
	c.ellipse(14, 9, 2, 1, DOOR)
	# Sacks
	for s in [[24, 4], [28, 4], [26, 9]]:
		c.ellipse(s[0], s[1], 3, 3, SACK)
		c.rect(s[0] - 1, s[1] + 3, 2, 1, STRAW_DARK)


## Market stall with a striped awning, crates and a stack of coins.
static func _market(c: PixelCanvas) -> void:
	# Counter and posts
	c.rect(4, 2, 2, 22, WOOD_DARK)
	c.rect(26, 2, 2, 22, WOOD_DARK)
	c.rect(3, 8, 26, 5, WOOD)
	c.rect(3, 12, 26, 1, WOOD_DARK)
	# Wares on the counter
	c.circle(8, 15, 2, CLOTH_RED)
	c.circle(12, 15, 2, Color(0.55, 0.7, 0.25))
	c.circle(16, 15, 2, Color(0.95, 0.6, 0.15))
	c.rect(19, 13, 6, 4, SACK)
	# Striped awning
	for i in 7:
		c.rect(2 + i * 4, 23, 4, 5, CLOTH_RED if i % 2 == 0 else CLOTH_WHITE)
		c.rect(2 + i * 4, 21, 4, 2, CLOTH_RED.darkened(0.2) if i % 2 == 0 else CLOTH_WHITE.darkened(0.15))
	# Coins in front
	for k in 3:
		c.ellipse(24, 3 + k * 2, 4, 1, GOLD if k % 2 == 0 else GOLD_DARK)
	c.ellipse(24, 9, 4, 1, GOLD)


## Marble temple front: steps, columns, gilded pediment.
static func _forum(c: PixelCanvas) -> void:
	c.rect(1, 1, 30, 2, MARBLE_SHADE)
	c.rect(3, 3, 26, 2, MARBLE)
	for col in 5:
		var x := 5 + col * 5
		c.rect(x, 5, 3, 13, MARBLE)
		c.rect(x + 2, 5, 1, 13, MARBLE_SHADE)
		c.rect(x - 1, 17, 5, 1, MARBLE)
	c.rect(3, 18, 26, 3, MARBLE)
	c.rect(3, 18, 26, 1, MARBLE_SHADE)
	c.roof(2, 29, 21, 15, 29, MARBLE)
	c.roof(7, 24, 22, 15, 26, GOLD)
	c.set_px(15, 30, GOLD)


## Shield with two crossed swords on a wooden palisade.
static func _barracks(c: PixelCanvas) -> void:
	# Palisade behind
	for i in 8:
		var x := 1 + i * 4
		c.rect(x, 1, 3, 13, WOOD if i % 2 == 0 else WOOD_DARK)
		c.roof(x, x + 2, 14, x + 1, 16, WOOD if i % 2 == 0 else WOOD_DARK)
	# Crossed swords
	for dir in [-1, 1]:
		var x0: int = 16 - dir * 11
		var x1: int = 16 + dir * 10
		c.thick_line(x0, 29, x1, 6, 2, IRON)
		c.line(x0, 29, x1, 6, MARBLE)
		# Guard and grip at the lower end
		c.thick_line(x1 - 3, 8, x1 + 3, 8, 2, GOLD_DARK)
		c.thick_line(x1, 7, x1 + dir * 2, 2, 2, WOOD_DARK)
	# Round shield in front
	c.circle(16, 15, 8, CLOTH_RED)
	c.circle(16, 15, 6, CLOTH_RED.darkened(0.15))
	c.circle(16, 15, 2, GOLD)
	for a in 16:
		var ang := a * TAU / 16.0
		c.set_px(16 + int(round(cos(ang) * 8)), 15 + int(round(sin(ang) * 8)), GOLD_DARK)


## Stable door under a thatched roof, with a horseshoe above.
static func _stables(c: PixelCanvas) -> void:
	c.rect(3, 1, 26, 15, WOOD)
	for x in range(3, 29, 4):
		c.rect(x, 1, 1, 15, WOOD_DARK)
	c.roof(1, 30, 16, 15, 23, STRAW)
	c.rect(1, 16, 30, 1, STRAW_DARK)
	# Half-door with an X brace
	c.rect(10, 1, 12, 10, WOOD_DARK)
	c.rect(10, 6, 12, 1, WOOD)
	c.line(10, 1, 21, 6, WOOD)
	c.line(10, 7, 21, 10, WOOD)
	# Horseshoe over the roof
	for a in 25:
		var ang := lerpf(-0.35, PI + 0.35, a / 24.0)
		var x := 15.5 + cos(ang) * 5.0
		var y := 24.0 + sin(ang) * 4.5
		c.rect(int(round(x)) - 1, int(round(y)), 2, 2, IRON)
	c.rect(9, 21, 3, 2, IRON)
	c.rect(19, 21, 3, 2, IRON)
	for p in [[11, 25], [15, 29], [20, 25]]:
		c.set_px(p[0], p[1], IRON_DARK)


## Fallback: a plain house.
static func _house(c: PixelCanvas) -> void:
	c.rect(6, 2, 20, 14, STONE)
	c.roof(4, 27, 16, 15, 26, ROOF)
	c.rect(13, 2, 6, 8, DOOR)
