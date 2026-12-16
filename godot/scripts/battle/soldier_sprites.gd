class_name SoldierSprites
extends RefCounted
## Placeholder pixel-art soldier sprites, drawn in code: one texture per unit class and faction colour.
## Sprites face right. Swap for real art later by replacing create() with textures loaded from files.

const FOOT_WIDTH := 32
const FOOT_HEIGHT := 48
const HORSE_WIDTH := 56
const HORSE_HEIGHT := 48

const SKIN := Color(0.86, 0.66, 0.5)
const METAL := Color(0.72, 0.72, 0.76)
const DARK_METAL := Color(0.45, 0.45, 0.5)
const WOOD := Color(0.5, 0.34, 0.18)
const LEATHER := Color(0.36, 0.24, 0.14)
const HORSE := Color(0.48, 0.32, 0.2)
const HORSE_DARK := Color(0.3, 0.2, 0.12)
const GOLD := Color(0.95, 0.78, 0.28)
const CRIMSON := Color(0.7, 0.12, 0.12)
const OUTLINE := Color(0.1, 0.08, 0.06)

static var _cache := {}


static func is_mounted(cls: UnitDef.UnitClass, general: bool) -> bool:
	return general or cls == UnitDef.UnitClass.CAVALRY


## Cached per (class, colour, general).
static func create(cls: UnitDef.UnitClass, faction: Color, general: bool) -> ImageTexture:
	var key := "%d|%s|%s" % [cls, faction.to_html(), general]
	if _cache.has(key):
		return _cache[key]
	var mounted := is_mounted(cls, general)
	var c := PixelCanvas.new(HORSE_WIDTH if mounted else FOOT_WIDTH, HORSE_HEIGHT if mounted else FOOT_HEIGHT)
	var tunic := GOLD if general else faction
	var shield := faction.lerp(Color.BLACK, 0.25)
	if mounted:
		_draw_rider(c, tunic, general)
	else:
		_draw_foot_soldier(c, cls, tunic, shield)
	c.add_outline(OUTLINE)
	var tex := c.to_texture()
	_cache[key] = tex
	return tex


static func _draw_foot_soldier(c: PixelCanvas, cls: UnitDef.UnitClass, tunic: Color, shield: Color) -> void:
	var heavy := cls == UnitDef.UnitClass.HEAVY_INFANTRY
	var missile := cls == UnitDef.UnitClass.MISSILE

	# Weapon behind the body for spearmen (long spear) and missile troops (javelins).
	if cls == UnitDef.UnitClass.SPEARMEN:
		c.rect(23, 4, 2, 42, WOOD)
		c.rect(22, 43, 4, 4, METAL)
	if missile:
		c.line(6, 12, 20, 44, WOOD)
		c.line(8, 11, 22, 43, WOOD)

	# Legs, sandals
	c.rect(12, 2, 3, 10, SKIN)
	c.rect(17, 2, 3, 10, SKIN)
	c.rect(11, 1, 4, 2, LEATHER)
	c.rect(17, 1, 4, 2, LEATHER)

	# Body
	c.rect(11, 11, 10, 13, tunic)
	if heavy:
		c.rect(11, 16, 10, 8, DARK_METAL) # mail
	c.rect(11, 15, 10, 2, LEATHER) # belt
	c.rect(9, 14, 2, 9, SKIN) # arms
	c.rect(21, 14, 2, 9, SKIN)

	# Head and helmet
	c.circle(16, 29, 4, SKIN)
	if not missile:
		c.rect(12, 30, 9, 4, METAL if heavy else DARK_METAL)
		if heavy:
			c.rect(14, 34, 5, 3, CRIMSON) # crest

	# Shield on the left arm (none for missile troops).
	if heavy:
		c.rect(4, 8, 10, 18, shield)
		c.rect(8, 8, 2, 18, METAL)
		c.circle(9, 17, 2, METAL)
	elif cls == UnitDef.UnitClass.SPEARMEN or cls == UnitDef.UnitClass.LIGHT_INFANTRY:
		c.circle(9, 18, 6, shield)
		c.circle(9, 18, 2, METAL)

	# Short sword for line infantry.
	if cls == UnitDef.UnitClass.LIGHT_INFANTRY or heavy:
		c.rect(23, 12, 2, 10, METAL)
	if missile:
		c.rect(22, 16, 4, 3, LEATHER) # sling pouch


static func _draw_rider(c: PixelCanvas, tunic: Color, general: bool) -> void:
	# Horse: body, neck, head, legs, tail (facing right).
	c.ellipse(26, 17, 15, 6, HORSE)
	c.line(36, 20, 44, 30, HORSE)
	c.line(37, 19, 45, 29, HORSE)
	c.line(38, 19, 46, 29, HORSE)
	c.rect(42, 27, 7, 4, HORSE)
	c.rect(46, 27, 3, 2, HORSE_DARK)
	c.rect(14, 2, 2, 11, HORSE_DARK)
	c.rect(19, 2, 2, 11, HORSE)
	c.rect(32, 2, 2, 11, HORSE_DARK)
	c.rect(37, 2, 2, 11, HORSE)
	c.rect(8, 12, 3, 9, HORSE_DARK)
	c.rect(20, 19, 10, 3, CRIMSON) # saddle cloth

	# Rider
	if general:
		c.rect(18, 22, 4, 12, CRIMSON) # cape
	c.rect(22, 21, 7, 11, tunic)
	c.rect(24, 16, 3, 6, SKIN) # leg over the horse
	c.circle(25, 35, 3, SKIN)
	c.rect(22, 36, 7, 3, GOLD if general else METAL)
	if general:
		c.rect(24, 39, 3, 4, CRIMSON) # plume
	c.line(30, 14, 40, 44, WOOD) # spear
	c.rect(39, 42, 3, 4, METAL)
