class_name SoldierSprites
extends RefCounted
## Pixel-art soldier sprite sheets, drawn in code. Every unit class of every faction has its own look (helmet,
## shield, armour, weapon, clothes, skin and hair, horse), and every sheet holds the animations a soldier plays on
## the battlefield. Sprites face right. Swap for real art later by loading sheets with the same layout from files.
##
## Sheet layout: one column per animation frame (see the constants below), one row per look variant, so the men
## of a regiment differ a little (skin, hair, beard, horse colour).

const IDLE := 0 ## 2 frames: standing, breathing
const WALK := 2 ## 4 frames
const RUN := 6 ## 4 frames
const ATTACK := 10 ## 3 frames: wind-up, strike, follow-through (a throw or a shot for missile troops)
const BLOCK := 13 ## 1 frame: shield (or weapon) up
const HIT := 14 ## 1 frame: struck, reeling back
const DEATH := 15 ## 3 frames: falling
const FRAMES := 18
const VARIANTS := 3

const FOOT_WIDTH := 40
const FOOT_HEIGHT := 48
const HORSE_WIDTH := 60
const HORSE_HEIGHT := 48

const METAL := Color(0.6, 0.61, 0.63)
const IRON := Color(0.42, 0.42, 0.44)
const SILVER := Color(0.76, 0.77, 0.8)
const BRONZE := Color(0.66, 0.5, 0.27)
const GOLD := Color(0.8, 0.64, 0.3)
const WOOD := Color(0.44, 0.32, 0.2)
const LEATHER := Color(0.36, 0.24, 0.14)
const FUR := Color(0.47, 0.36, 0.24)
const LINEN := Color(0.82, 0.78, 0.66)
const WHITE := Color(0.84, 0.82, 0.76)
const CRIMSON := Color(0.56, 0.14, 0.12)
const BLACK_PLUME := Color(0.13, 0.11, 0.1)
const OUTLINE := Color(0.1, 0.08, 0.06)
const OUTLINE_DARKEN := 0.55 ## how much darker the soft outline is than the edge it borders
const EYE := Color(0.12, 0.08, 0.06)

const SKIN_LIGHT: Array[Color] = [Color(0.93, 0.75, 0.62), Color(0.88, 0.68, 0.55), Color(0.96, 0.8, 0.68)]
const SKIN_MED: Array[Color] = [Color(0.86, 0.66, 0.5), Color(0.79, 0.58, 0.42), Color(0.9, 0.71, 0.55)]
const SKIN_TAN: Array[Color] = [Color(0.72, 0.5, 0.34), Color(0.63, 0.43, 0.28), Color(0.78, 0.57, 0.39)]
const SKIN_DARK: Array[Color] = [Color(0.42, 0.28, 0.18), Color(0.34, 0.22, 0.14), Color(0.5, 0.33, 0.21)]
const HAIR_DARK: Array[Color] = [Color(0.17, 0.11, 0.07), Color(0.24, 0.16, 0.09), Color(0.1, 0.08, 0.06)]
const HAIR_GAUL: Array[Color] = [Color(0.86, 0.7, 0.36), Color(0.72, 0.36, 0.15), Color(0.52, 0.36, 0.18)]
const HORSE_BROWN: Array[Color] = [Color(0.48, 0.32, 0.2), Color(0.37, 0.24, 0.15), Color(0.58, 0.42, 0.28)]
const HORSE_MIX: Array[Color] = [Color(0.48, 0.32, 0.2), Color(0.2, 0.17, 0.14), Color(0.78, 0.76, 0.7)]
const HORSE_SMALL_DARK: Array[Color] = [Color(0.32, 0.21, 0.13), Color(0.24, 0.16, 0.1), Color(0.42, 0.28, 0.17)]
const HORSE_LIGHT: Array[Color] = [Color(0.86, 0.83, 0.76), Color(0.7, 0.66, 0.6), Color(0.6, 0.44, 0.29)]

enum Helmet { NONE, MONTEFORTINO, ATTIC, PHRYGIAN, BOEOTIAN, CONICAL, GALLIC, CAP, WOLF, SOFT_CAP, TIARA, NEMES, MASK }
enum Body { TUNIC, PECTORAL, MAIL, LINEN, CUIRASS, BARE, SCALE, KILT, ROBE }
enum Legs { BARE, GREAVES, TROUSERS }
enum Shield { NONE, SCUTUM, OVAL, ROUND, SMALL, PELTA, EGYPT }
enum Weapon { SWORD, LONGSWORD, FALCATA, KHOPESH, SPEAR, SARISSA, JAVELIN, SLING, BOW, LANCE }
enum Arm { REST, RAISED, STRIKE, FOLLOW, PARRY, FLAIL }

## Everything that makes one regiment look the way it does.
class Look:
	var skins: Array[Color] = SKIN_MED
	var hairs: Array[Color] = HAIR_DARK
	var horses: Array[Color] = HORSE_BROWN
	var long_hair := false
	var moustache := false
	var beard := false
	var tunic := Color.WHITE
	var trim := Color.BLACK
	var helmet := Helmet.NONE
	var helmet_color := BRONZE
	var crest := Color.TRANSPARENT
	var tall_crest := false
	var body := Body.TUNIC
	var armour := IRON
	var legs := Legs.BARE
	var trousers := LEATHER
	var shield := Shield.NONE
	var shield_color := WOOD
	var shield_rim := BRONZE
	var emblem := Color.TRANSPARENT
	var weapon := Weapon.SWORD
	var cloak := Color.TRANSPARENT
	var horse_cloth := Color.TRANSPARENT
	var cloth_spots := false
	var barding := false
	var saddle := true


## One pose of the figure, from which a frame is drawn.
class Pose:
	var lift := 0 ## body raised (+) or crouched (-), in pixels
	var lean := 0 ## upper body forward (+) or back (-)
	var foot_a := Vector2i(13, 1) ## near foot
	var foot_b := Vector2i(19, 1) ## far foot
	var arm := Arm.REST
	var guard := false ## shield brought round to the front
	var hoofs: Array[Vector2i] = [] ## horse: hind far, hind near, fore far, fore near
	var dip := 0 ## horse: head lowered
	var gallop := false


## A finished sheet: the animation atlas plus a still frame for the dead lying on the ground.
class Sheet:
	var texture: ImageTexture
	var corpse: ImageTexture
	var frame_size: Vector2i
	var mounted := false
	var has_shield := false


static var _cache := {}


static func is_mounted(cls: UnitDef.UnitClass, general: bool) -> bool:
	return general or cls == UnitDef.UnitClass.CAVALRY


## A still picture of a soldier (for the campaign map). Same look as on the battlefield.
static func create(cls: UnitDef.UnitClass, faction: Color, general: bool, faction_id := "") -> Texture2D:
	return sheet(cls, faction, general, faction_id).corpse


## The animation sheet of a regiment: cached per (faction, class, colour, general).
static func sheet(cls: UnitDef.UnitClass, faction: Color, general: bool, faction_id := "") -> Sheet:
	var key := "%s|%d|%s|%s" % [faction_id, cls, faction.to_html(), general]
	if _cache.has(key):
		return _cache[key]
	var l := look_for(faction_id, cls, faction, general)
	var mounted := is_mounted(cls, general)
	var s := Sheet.new()
	s.mounted = mounted
	s.has_shield = l.shield != Shield.NONE
	s.frame_size = Vector2i(HORSE_WIDTH, HORSE_HEIGHT) if mounted else Vector2i(FOOT_WIDTH, FOOT_HEIGHT)
	var atlas := Image.create_empty(s.frame_size.x * FRAMES, s.frame_size.y * VARIANTS, false, Image.FORMAT_RGBA8)
	var whole := Rect2i(Vector2i.ZERO, s.frame_size)
	for v in VARIANTS:
		for f in FRAMES:
			var img := _frame(l, v, f, mounted).to_image()
			atlas.blit_rect(img, whole, Vector2i(f * s.frame_size.x, v * s.frame_size.y))
			if v == 0 and f == IDLE:
				img.generate_mipmaps()
				s.corpse = ImageTexture.create_from_image(img)
	atlas.generate_mipmaps()
	s.texture = ImageTexture.create_from_image(atlas)
	_cache[key] = s
	return s


static func _frame(l: Look, v: int, f: int, mounted: bool) -> PixelCanvas:
	var w := HORSE_WIDTH if mounted else FOOT_WIDTH
	var h := HORSE_HEIGHT if mounted else FOOT_HEIGHT
	if f >= DEATH:
		# Draw him reeling, then tip the picture over.
		var k := f - DEATH
		var src := PixelCanvas.new(w, h)
		var pose := _pose(HIT, mounted)
		if mounted:
			pose.lift = -2 - 2 * k
			for i in pose.hoofs.size():
				pose.hoofs[i] = pose.hoofs[i] + Vector2i(0, 2 + 2 * k)
			_draw_mounted(src, l, v, pose)
		else:
			_draw_foot(src, l, v, pose)
		var fallen := PixelCanvas.new(w, h)
		if mounted:
			fallen.blit_rotated(src, Vector2(30, 1), [0.18, 0.4, 0.62][k], Vector2(30 + 2 * k, 1 - 2 * k))
		else:
			fallen.blit_rotated(src, Vector2(20, 1), [0.5, 1.0, 1.35][k], Vector2([22, 26, 30][k], 1))
		fallen.add_soft_outline(OUTLINE_DARKEN)
		return fallen
	var c := PixelCanvas.new(w, h)
	var pose := _pose(f, mounted)
	if mounted:
		_draw_mounted(c, l, v, pose)
	else:
		_draw_foot(c, l, v, pose)
	c.add_soft_outline(OUTLINE_DARKEN)
	return c


## The pose of animation frame f.
static func _pose(f: int, mounted: bool) -> Pose:
	var p := Pose.new()
	if mounted:
		p.hoofs = [Vector2i(13, 1), Vector2i(19, 1), Vector2i(35, 1), Vector2i(40, 1)]
		match f:
			IDLE + 1:
				p.dip = 1
			WALK, WALK + 1, WALK + 2, WALK + 3:
				_horse_legs(p, f - WALK, [2, 0, 3, 1], [Vector2i(3, 0), Vector2i(0, 0), Vector2i(-3, 0), Vector2i(0, 3)])
				p.dip = [0, 1, 0, 1][f - WALK]
			RUN, RUN + 1, RUN + 2, RUN + 3:
				_horse_legs(p, f - RUN, [0, 3, 2, 1], [Vector2i(6, 2), Vector2i(1, 0), Vector2i(-5, 1), Vector2i(-1, 5)])
				p.lift = [1, 0, 1, 2][f - RUN]
				p.dip = [1, 2, 0, -1][f - RUN]
				p.lean = 1
				p.gallop = true
			ATTACK:
				p.arm = Arm.RAISED
				p.lean = -1
			ATTACK + 1:
				p.arm = Arm.STRIKE
				p.lean = 1
				p.dip = -1
			ATTACK + 2:
				p.arm = Arm.FOLLOW
				p.lean = 1
			BLOCK:
				p.guard = true
				p.arm = Arm.PARRY
			HIT:
				p.arm = Arm.FLAIL
				p.lean = -2
				p.dip = -2
				p.hoofs[2] += Vector2i(2, 3)
				p.hoofs[3] += Vector2i(3, 4)
		return p
	match f:
		IDLE + 1:
			p.lift = -1
		WALK, WALK + 1, WALK + 2, WALK + 3:
			var k := f - WALK
			p.foot_a = [Vector2i(20, 1), Vector2i(16, 1), Vector2i(12, 1), Vector2i(16, 3)][k]
			p.foot_b = [Vector2i(12, 1), Vector2i(16, 3), Vector2i(20, 1), Vector2i(16, 1)][k]
			p.lift = [0, 1, 0, 1][k]
		RUN, RUN + 1, RUN + 2, RUN + 3:
			var k := f - RUN
			p.foot_a = [Vector2i(22, 2), Vector2i(18, 1), Vector2i(10, 3), Vector2i(14, 5)][k]
			p.foot_b = [Vector2i(10, 3), Vector2i(14, 5), Vector2i(22, 2), Vector2i(18, 1)][k]
			p.lift = [1, 0, 1, 0][k]
			p.lean = 1
		ATTACK:
			p.arm = Arm.RAISED
			p.lean = -1
			p.foot_a = Vector2i(17, 1)
			p.foot_b = Vector2i(11, 1)
		ATTACK + 1:
			p.arm = Arm.STRIKE
			p.lean = 2
			p.foot_a = Vector2i(22, 1)
			p.foot_b = Vector2i(12, 1)
		ATTACK + 2:
			p.arm = Arm.FOLLOW
			p.lean = 1
			p.foot_a = Vector2i(21, 1)
			p.foot_b = Vector2i(12, 1)
		BLOCK:
			p.guard = true
			p.arm = Arm.PARRY
			p.lean = -1
			p.foot_a = Vector2i(18, 1)
			p.foot_b = Vector2i(11, 1)
		HIT:
			p.arm = Arm.FLAIL
			p.lean = -2
			p.foot_a = Vector2i(15, 2)
			p.foot_b = Vector2i(10, 1)
	return p


## Moves each hoof along a 4-step cycle: leg i is at step (k + phase[i]) of `steps`.
static func _horse_legs(p: Pose, k: int, phase: Array, steps: Array) -> void:
	for i in 4:
		p.hoofs[i] += steps[(k + phase[i]) % 4]


# ------------------------------------------------------------------ looks

## A faction's bright map colour as cloth dyed with ancient dyes: less saturated, a little darker and warmer.
static func dyed(c: Color) -> Color:
	var grey := c.get_luminance()
	var d := Color(lerpf(c.r, grey, 0.35), lerpf(c.g, grey, 0.35), lerpf(c.b, grey, 0.35)).darkened(0.12)
	return Color(d.r * 1.03, d.g, d.b * 0.92)


## How a faction dresses and arms each class of soldier (264 BC).
static func look_for(faction_id: String, cls: UnitDef.UnitClass, color: Color, general: bool) -> Look:
	color = dyed(color)
	var l := Look.new()
	l.tunic = color
	l.trim = color.darkened(0.4)
	l.shield_color = color.darkened(0.15)
	l.trousers = color.lerp(LEATHER, 0.55)
	match faction_id:
		"rome":
			l.skins = SKIN_MED
			l.helmet = Helmet.MONTEFORTINO
			l.crest = BLACK_PLUME
			l.shield = Shield.SCUTUM
			l.emblem = GOLD
			l.legs = Legs.GREAVES
			match cls:
				UnitDef.UnitClass.MISSILE:
					l.helmet = Helmet.WOLF
					l.crest = Color.TRANSPARENT
					l.shield = Shield.SMALL
					l.weapon = Weapon.JAVELIN
					l.legs = Legs.BARE
				UnitDef.UnitClass.LIGHT_INFANTRY:
					l.body = Body.PECTORAL
				UnitDef.UnitClass.HEAVY_INFANTRY:
					l.body = Body.MAIL
					l.crest = CRIMSON
				UnitDef.UnitClass.SPEARMEN:
					l.body = Body.MAIL
					l.crest = CRIMSON
					l.tall_crest = true
					l.weapon = Weapon.SPEAR
					l.beard = true
				UnitDef.UnitClass.CAVALRY:
					l.helmet = Helmet.ATTIC
					l.body = Body.MAIL
					l.shield = Shield.SMALL
					l.weapon = Weapon.LANCE
					l.horse_cloth = color
		"carthage":
			l.skins = SKIN_TAN
			l.beard = true
			match cls:
				UnitDef.UnitClass.MISSILE: # Balearic slingers
					l.weapon = Weapon.SLING
					l.long_hair = true
					l.beard = false
				UnitDef.UnitClass.LIGHT_INFANTRY: # Iberians: white tunic with a purple border, sinew cap, falcata, caetra
					l.tunic = WHITE
					l.trim = color
					l.helmet = Helmet.CAP
					l.helmet_color = Color(0.25, 0.18, 0.12)
					l.crest = color
					l.shield = Shield.SMALL
					l.weapon = Weapon.FALCATA
					l.beard = false
				UnitDef.UnitClass.SPEARMEN: # Libyans
					l.skins = [SKIN_TAN[1], SKIN_DARK[2], SKIN_TAN[0]]
					l.body = Body.LINEN
					l.trim = color
					l.helmet = Helmet.CONICAL
					l.shield = Shield.ROUND
					l.emblem = WHITE
					l.weapon = Weapon.SPEAR
					l.legs = Legs.GREAVES
				UnitDef.UnitClass.HEAVY_INFANTRY: # Sacred Band
					l.body = Body.CUIRASS
					l.armour = BRONZE
					l.helmet = Helmet.ATTIC
					l.crest = WHITE
					l.shield = Shield.ROUND
					l.shield_color = WHITE
					l.shield_rim = SILVER
					l.emblem = color
					l.weapon = Weapon.FALCATA
					l.legs = Legs.GREAVES
				UnitDef.UnitClass.CAVALRY: # Numidians: no saddle, no armour, javelins
					l.skins = SKIN_DARK
					l.horses = HORSE_SMALL_DARK
					l.saddle = false
					l.shield = Shield.SMALL
					l.shield_color = Color(0.76, 0.66, 0.5)
					l.shield_rim = LEATHER
					l.weapon = Weapon.JAVELIN
					l.beard = false
		"gauls":
			l.skins = SKIN_LIGHT
			l.hairs = HAIR_GAUL
			l.long_hair = true
			l.moustache = true
			l.legs = Legs.TROUSERS
			l.shield = Shield.OVAL
			l.shield_rim = IRON
			l.emblem = GOLD
			l.weapon = Weapon.LONGSWORD
			match cls:
				UnitDef.UnitClass.MISSILE:
					l.body = Body.BARE
					l.shield = Shield.NONE
					l.weapon = Weapon.JAVELIN
				UnitDef.UnitClass.LIGHT_INFANTRY: # warband: bare-chested
					l.body = Body.BARE
				UnitDef.UnitClass.SPEARMEN:
					l.weapon = Weapon.SPEAR
					l.beard = true
				UnitDef.UnitClass.HEAVY_INFANTRY: # chosen swordsmen
					l.body = Body.MAIL
					l.helmet = Helmet.GALLIC
					l.helmet_color = IRON
					l.cloak = color.darkened(0.25)
				UnitDef.UnitClass.CAVALRY:
					l.body = Body.MAIL
					l.helmet = Helmet.GALLIC
					l.helmet_color = BRONZE
					l.cloak = color.darkened(0.25)
					l.horses = HORSE_MIX
					l.horse_cloth = l.trousers
					l.weapon = Weapon.LANCE
		"macedonia", "seleucids", "egypt":
			_hellenistic(l, faction_id, cls, color)
		_: # independents: whatever they could find
			l.beard = true
			match cls:
				UnitDef.UnitClass.MISSILE:
					l.weapon = Weapon.SLING
				UnitDef.UnitClass.LIGHT_INFANTRY:
					l.shield = Shield.ROUND
					l.shield_color = WOOD
				UnitDef.UnitClass.HEAVY_INFANTRY:
					l.body = Body.MAIL
					l.helmet = Helmet.CONICAL
					l.helmet_color = IRON
					l.shield = Shield.ROUND
					l.shield_color = WOOD
				UnitDef.UnitClass.SPEARMEN:
					l.helmet = Helmet.CONICAL
					l.shield = Shield.ROUND
					l.shield_color = WOOD
					l.weapon = Weapon.SPEAR
				UnitDef.UnitClass.CAVALRY:
					l.shield = Shield.SMALL
					l.shield_color = WOOD
					l.weapon = Weapon.JAVELIN
	if general:
		l.body = Body.CUIRASS
		l.armour = GOLD
		if l.helmet in [Helmet.NONE, Helmet.CAP, Helmet.WOLF, Helmet.SOFT_CAP, Helmet.TIARA, Helmet.NEMES]:
			l.helmet = Helmet.ATTIC
		l.helmet_color = GOLD
		l.crest = CRIMSON
		l.tall_crest = true
		l.cloak = CRIMSON
		l.horse_cloth = CRIMSON
		l.saddle = true
		l.barding = false
		l.weapon = Weapon.SWORD
		if l.shield == Shield.NONE:
			l.shield = Shield.SMALL
	return l


## The successor kingdoms of Alexander share the Macedonian kit, with their own touches.
static func _hellenistic(l: Look, faction_id: String, cls: UnitDef.UnitClass, color: Color) -> void:
	l.skins = SKIN_TAN if faction_id == "egypt" else SKIN_MED
	l.legs = Legs.GREAVES
	match cls:
		UnitDef.UnitClass.SPEARMEN: # the phalanx: linen armour, small shield, the long sarissa
			l.body = Body.LINEN
			l.trim = color
			l.helmet = Helmet.PHRYGIAN
			l.crest = WHITE if faction_id == "macedonia" else color
			l.shield = Shield.SMALL
			l.shield_color = BRONZE
			l.shield_rim = BRONZE.darkened(0.2)
			l.emblem = GOLD if faction_id == "macedonia" else color
			l.weapon = Weapon.SARISSA
		UnitDef.UnitClass.HEAVY_INFANTRY:
			l.helmet = Helmet.PHRYGIAN
			l.shield = Shield.ROUND
			l.weapon = Weapon.FALCATA
			match faction_id:
				"macedonia": # hypaspists
					l.body = Body.LINEN
					l.trim = color
					l.crest = color
					l.emblem = GOLD
				"seleucids": # argyraspides, the silver shields
					l.body = Body.CUIRASS
					l.armour = SILVER
					l.helmet = Helmet.ATTIC
					l.helmet_color = SILVER
					l.crest = color
					l.shield_color = SILVER
					l.shield_rim = METAL
					l.emblem = color
				_: # the royal guard
					l.body = Body.CUIRASS
					l.armour = GOLD
					l.helmet = Helmet.ATTIC
					l.helmet_color = GOLD
					l.crest = WHITE
					l.shield_rim = GOLD
					l.emblem = GOLD
		UnitDef.UnitClass.LIGHT_INFANTRY:
			if faction_id == "egypt": # native infantry: striped headcloth, kilt, khopesh
				l.helmet = Helmet.NEMES
				l.helmet_color = WHITE
				l.body = Body.KILT
				l.trim = color
				l.shield = Shield.EGYPT
				l.weapon = Weapon.KHOPESH
				l.legs = Legs.BARE
			else: # thureophoroi
				l.helmet = Helmet.BOEOTIAN if faction_id == "seleucids" else Helmet.PHRYGIAN
				l.shield = Shield.OVAL
				l.weapon = Weapon.SPEAR if faction_id == "macedonia" else Weapon.SWORD
		UnitDef.UnitClass.MISSILE:
			l.legs = Legs.BARE
			match faction_id:
				"macedonia": # Thracian peltasts
					l.helmet = Helmet.SOFT_CAP
					l.helmet_color = l.trim
					l.shield = Shield.PELTA
					l.shield_color = Color(0.62, 0.48, 0.28)
					l.shield_rim = LEATHER
					l.weapon = Weapon.JAVELIN
					l.beard = true
				"seleucids": # Persian archers
					l.helmet = Helmet.TIARA
					l.helmet_color = WHITE.lerp(color, 0.2)
					l.body = Body.ROBE
					l.legs = Legs.TROUSERS
					l.trousers = l.trim
					l.weapon = Weapon.BOW
					l.beard = true
				_: # Nubian archers
					l.skins = SKIN_DARK
					l.body = Body.KILT
					l.trim = color
					l.weapon = Weapon.BOW
		UnitDef.UnitClass.CAVALRY:
			l.body = Body.LINEN
			l.trim = color
			l.helmet = Helmet.BOEOTIAN
			l.weapon = Weapon.LANCE
			l.horse_cloth = color
			match faction_id:
				"macedonia": # the Companions on leopard skins
					l.cloak = color.darkened(0.2)
					l.horses = HORSE_MIX
					l.horse_cloth = Color(0.85, 0.66, 0.36)
					l.cloth_spots = true
				"seleucids": # cataphracts: scale from head to hoof
					l.body = Body.SCALE
					l.armour = IRON
					l.helmet = Helmet.MASK
					l.helmet_color = IRON
					l.crest = color
					l.legs = Legs.TROUSERS
					l.trousers = IRON
					l.barding = true
					l.horses = HORSE_MIX
				_:
					l.horses = HORSE_LIGHT


# ------------------------------------------------------------------ the man on foot

## A soldier on foot, 40 x 48, standing on y = 1 around x = 20 (drawn with the canvas shifted 4 to the right).
static func _draw_foot(c: PixelCanvas, l: Look, v: int, p: Pose) -> void:
	c.ox = 4
	var skin := l.skins[v]
	var hip := 12 + p.lift
	var x0 := 11 + p.lean # left edge of the torso
	var hb := hip - 1 # bottom of the torso

	# Behind him: cloak, a sarissa or spear held upright, spare javelins.
	if l.cloak.a > 0.0:
		var flow := 2 if p.foot_a.y > 1 or p.foot_b.y > 1 or p.lean > 0 else 0
		c.rect(x0 - 2 - flow, hb + 1, 4 + flow, 11, l.cloak)
	if l.weapon == Weapon.JAVELIN and l.shield != Shield.NONE:
		c.line(x0 - 3, hb - 2, x0 + 3, hb + 20, WOOD)

	_leg(c, l, skin, 17 + p.lean / 2, hip, p.foot_b, true)
	_leg(c, l, skin, 14 + p.lean / 2, hip, p.foot_a, false)
	_torso(c, l, skin, x0, hb, 10, 13)
	_head(c, l, v, x0 + 5, hb + 18, p.arm == Arm.FLAIL)
	_arms_and_weapon(c, l, skin, x0, hb, 10, p)


static func _leg(c: PixelCanvas, l: Look, skin: Color, hx: int, hy: int, foot: Vector2i, far: bool) -> void:
	var shade := 0.82 if far else 1.0
	var leg := (l.trousers if l.legs == Legs.TROUSERS else skin) * shade
	leg.a = 1.0
	c.thick_line(hx, hy, foot.x, foot.y + 1, 3, leg)
	if l.legs == Legs.TROUSERS:
		var stripe := l.trousers.darkened(0.3) * shade
		stripe.a = 1.0
		c.line(hx, hy - 1, foot.x, foot.y + 2, stripe)
	elif l.legs == Legs.GREAVES:
		var g := BRONZE * shade
		g.a = 1.0
		var mid := Vector2i((hx + foot.x) / 2, (hy + foot.y) / 2)
		c.thick_line(mid.x, mid.y - 1, foot.x, foot.y + 2, 3, g)
	c.rect(foot.x - 1, foot.y, 4, 2, LEATHER)


## The torso, w wide, from hb (hem) up h pixels.
static func _torso(c: PixelCanvas, l: Look, skin: Color, x0: int, hb: int, w: int, h: int) -> void:
	var top := hb + h # just above the shoulders
	match l.body:
		Body.TUNIC, Body.PECTORAL, Body.ROBE:
			if l.body == Body.ROBE:
				c.rect(x0 - 1, hb - 3, w + 2, 4, l.tunic)
				c.rect(x0 - 1, hb - 3, w + 2, 1, l.trim)
			c.rect(x0, hb, w, h, l.tunic)
			c.rect(x0, hb, w, 1, l.trim)
			c.rect(x0, hb + 4, w, 2, LEATHER)
			if l.body == Body.PECTORAL:
				c.rect(x0 + w / 2 - 1, hb + 7, 5, 4, BRONZE)
				c.rect(x0 + w / 2, hb + 8, 3, 2, BRONZE.darkened(0.25))
		Body.MAIL:
			c.rect(x0, hb, w, 4, l.tunic)
			c.rect(x0, hb + 4, w, h - 4, l.armour)
			for y in range(hb + 4, top):
				for x in range(x0 + (y % 2), x0 + w, 2):
					c.set_px(x, y, l.armour.darkened(0.25))
			c.rect(x0, hb + 4, w, 1, LEATHER)
		Body.LINEN, Body.CUIRASS:
			for i in w: # pteruges, the hanging strips
				c.rect(x0 + i, hb, 1, 4, (LINEN if l.body == Body.LINEN else l.tunic) if i % 2 == 0 else l.trim)
			var chest := LINEN if l.body == Body.LINEN else l.armour
			c.rect(x0, hb + 4, w, h - 4, chest)
			if l.body == Body.LINEN:
				c.rect(x0, hb + 5, w, 1, l.trim)
				c.rect(x0 + 2, top - 2, w - 4, 2, LINEN.darkened(0.15))
			else:
				c.rect(x0 + w - 4, hb + 7, 2, 3, chest.lightened(0.3))
				c.rect(x0 + w - 4, hb + 5, 3, 1, chest.darkened(0.25))
		Body.BARE, Body.KILT:
			c.rect(x0, hb + 4, w, h - 4, skin)
			c.rect(x0 + w - 3, hb + 8, 2, 1, skin.darkened(0.15))
			if l.body == Body.KILT:
				c.rect(x0, hb, w, 5, WHITE)
				for x in range(x0 + 1, x0 + w, 3):
					c.rect(x, hb, 1, 4, WHITE.darkened(0.15))
				c.rect(x0, hb + 4, w, 1, l.trim)
				c.rect(x0 + 1, top - 2, w - 2, 2, l.trim) # broad collar
			else:
				c.rect(x0, hb, w, 4, l.trousers)
				c.rect(x0, hb + 4, w, 1, LEATHER)
				c.rect(x0 + 3, top - 1, w - 5, 1, GOLD) # torc
		Body.SCALE:
			c.rect(x0, hb, w, h, l.armour)
			for y in range(hb, top):
				if y % 2 == 0:
					for x in range(x0 + (y / 2) % 2, x0 + w, 2):
						c.set_px(x, y, l.armour.darkened(0.3))


## Head at (hx, hy), radius 4, facing right, with hair and helmet.
static func _head(c: PixelCanvas, l: Look, v: int, hx: int, hy: int, recoil: bool) -> void:
	var skin := l.skins[v]
	var hair := l.hairs[v]
	if recoil:
		hx -= 1
	if l.long_hair:
		c.rect(hx - 5, hy - 5, 3, 8, hair)
	c.circle(hx, hy, 4, skin)
	c.set_px(hx + 2, hy + 1, EYE)
	c.set_px(hx + 4, hy, skin)
	var bearded := l.beard and v != 2
	if bearded:
		c.rect(hx - 1, hy - 4, 5, 2, hair)
		c.rect(hx + 2, hy - 2, 2, 1, hair)
	if l.moustache:
		c.rect(hx + 1, hy - 2, 4, 1, hair)
	if l.helmet in [Helmet.NONE, Helmet.CAP, Helmet.SOFT_CAP]:
		# Hair on top and at the back.
		for y in range(hy, hy + 5):
			for x in range(hx - 4, hx + 2):
				if (x - hx) * (x - hx) + (y - hy) * (y - hy) <= 18:
					c.set_px(x, y, hair)
	var hc := l.helmet_color
	match l.helmet:
		Helmet.MONTEFORTINO, Helmet.ATTIC, Helmet.PHRYGIAN, Helmet.GALLIC, Helmet.BOEOTIAN, Helmet.CAP, Helmet.MASK:
			_dome(c, hx, hy, 5, hc)
			c.rect(hx - 5, hy + 1, 11, 1, hc.darkened(0.3)) # brow rim
			if l.helmet == Helmet.MASK:
				c.circle(hx, hy, 4, hc)
				c.rect(hx + 1, hy + 1, 3, 1, EYE)
				c.rect(hx - 5, hy - 4, 3, 5, hc.darkened(0.2))
			elif l.helmet != Helmet.CAP and l.helmet != Helmet.BOEOTIAN:
				c.rect(hx + 1, hy - 3, 2, 4, hc.darkened(0.2)) # cheek guard
				c.rect(hx - 5, hy, 3, 1, hc) # neck guard
			match l.helmet:
				Helmet.MONTEFORTINO:
					c.rect(hx, hy + 6, 1, 2, hc.darkened(0.2)) # knob
				Helmet.ATTIC:
					c.rect(hx + 2, hy + 1, 3, 1, hc.lightened(0.2))
				Helmet.PHRYGIAN:
					c.rect(hx + 1, hy + 5, 4, 2, hc)
					c.set_px(hx + 4, hy + 4, hc)
				Helmet.GALLIC:
					c.rect(hx - 1, hy + 6, 2, 2, hc.lightened(0.2))
				Helmet.BOEOTIAN:
					c.rect(hx - 6, hy + 1, 13, 1, hc)
					c.rect(hx - 5, hy, 2, 1, hc)
					c.rect(hx + 4, hy, 2, 1, hc)
		Helmet.CONICAL:
			c.roof(hx - 4, hx + 4, hy + 1, hx, hy + 8, hc)
			c.rect(hx - 4, hy + 1, 9, 1, hc.darkened(0.25))
			c.rect(hx + 3, hy - 1, 1, 2, hc.darkened(0.2))
		Helmet.WOLF:
			_dome(c, hx, hy, 5, FUR)
			c.rect(hx + 1, hy + 3, 5, 2, FUR) # snout over the brow
			c.set_px(hx - 2, hy + 6, FUR)
			c.set_px(hx + 1, hy + 6, FUR)
			c.rect(hx - 6, hy - 9, 3, 12, FUR) # pelt down the back
		Helmet.SOFT_CAP:
			_dome(c, hx, hy, 5, hc)
			c.rect(hx - 1, hy + 5, 4, 2, hc)
			c.rect(hx + 2, hy + 6, 3, 1, hc)
			c.set_px(hx + 5, hy + 5, hc)
			c.rect(hx - 5, hy - 3, 2, 4, hc)
		Helmet.TIARA:
			_dome(c, hx, hy, 5, hc)
			c.rect(hx - 1, hy + 5, 3, 2, hc)
			c.set_px(hx + 2, hy + 6, hc)
			c.rect(hx - 5, hy - 5, 3, 6, hc) # flap down the back
			c.rect(hx, hy - 4, 4, 2, hc) # wrapped round the chin
		Helmet.NEMES:
			_dome(c, hx, hy, 5, hc)
			c.rect(hx - 6, hy - 7, 4, 9, hc) # lappets behind
			for y in range(hy - 7, hy + 6, 2):
				for x in range(hx - 6, hx + 3):
					if c.pixels.size() > 0 and _opaque_at(c, x, y):
						c.set_px(x, y, l.trim)
	if l.crest.a > 0.0:
		var top := hy + 6
		if l.helmet == Helmet.MONTEFORTINO:
			c.rect(hx - 2, top + 1, 1, 4 if not l.tall_crest else 6, l.crest)
			c.rect(hx, top + 2, 1, 4 if not l.tall_crest else 7, l.crest)
			c.rect(hx + 2, top + 1, 1, 4 if not l.tall_crest else 6, l.crest)
		elif l.helmet == Helmet.CAP:
			c.rect(hx - 1, top - 1, 3, 2, l.crest)
		else:
			var rise := 3 if l.tall_crest else 2
			c.rect(hx - 4, top, 8, rise, l.crest)
			c.rect(hx - 6, top - 3, 2, rise + 3, l.crest)


static func _opaque_at(c: PixelCanvas, x: int, y: int) -> bool:
	x += c.ox
	y += c.oy
	return x >= 0 and y >= 0 and x < c.width and y < c.height and c.pixels[y * c.width + x].a != 0.0


## Top half of a circle: a helmet bowl.
static func _dome(c: PixelCanvas, hx: int, hy: int, r: int, col: Color) -> void:
	for y in range(hy + 1, hy + r + 1):
		for x in range(hx - r, hx + r + 1):
			var dx := x - hx
			var dy := y - hy
			if dx * dx + dy * dy <= r * r + 1:
				c.set_px(x, y, col)


## Arms, weapon and shield for a torso at x0 (w wide, hem at hb).
static func _arms_and_weapon(c: PixelCanvas, l: Look, skin: Color, x0: int, hb: int, w: int, p: Pose) -> void:
	var sleeve := l.tunic if l.body == Body.ROBE else (l.armour if l.body in [Body.SCALE, Body.MAIL] else skin)
	var shoulder := Vector2i(x0 + w - 3, hb + 10)
	var back_shoulder := Vector2i(x0 + 2, hb + 10)
	var hand := _hand(l.weapon, p.arm, x0, hb)
	var kind := l.weapon

	# Polearms are held behind the body at rest.
	var polearm := kind in [Weapon.SPEAR, Weapon.SARISSA, Weapon.LANCE]
	if polearm and p.arm in [Arm.REST, Arm.PARRY]:
		_weapon(c, l, hand, p.arm)

	# The far arm: holds the shield, or the bow string, or hangs.
	if l.shield == Shield.NONE:
		var bh := back_shoulder + Vector2i(1, -8)
		if kind == Weapon.BOW and p.arm in [Arm.RAISED, Arm.STRIKE]:
			bh = Vector2i(x0 + (6 if p.arm == Arm.RAISED else 4), hb + 11)
		c.thick_line(back_shoulder.x, back_shoulder.y, bh.x, bh.y, 2, sleeve.darkened(0.15))
		if kind == Weapon.BOW and p.arm in [Arm.RAISED, Arm.STRIKE]:
			var bow_hand := hand
			c.line(bow_hand.x + 1, bow_hand.y + 8, bh.x if p.arm == Arm.RAISED else bow_hand.x + 1, bh.y if p.arm == Arm.RAISED else bow_hand.y, WHITE.darkened(0.3))
			c.line(bow_hand.x + 1, bow_hand.y - 8, bh.x if p.arm == Arm.RAISED else bow_hand.x + 1, bh.y if p.arm == Arm.RAISED else bow_hand.y, WHITE.darkened(0.3))
			if p.arm == Arm.RAISED:
				c.line(bh.x, bh.y, hand.x + 4, hand.y, WOOD)
				c.set_px(hand.x + 5, hand.y, METAL)
	elif not p.guard:
		_shield(c, l, x0 - 1, hb + 7)

	# The near arm and what it holds.
	c.thick_line(shoulder.x, shoulder.y, hand.x, hand.y, 2, sleeve)
	c.rect(hand.x - 1, hand.y - 1, 2, 2, skin)
	if not (polearm and p.arm in [Arm.REST, Arm.PARRY]):
		_weapon(c, l, hand, p.arm)
	if l.shield != Shield.NONE and p.guard:
		_shield(c, l, x0 + w + 1, hb + 9)


## Where the weapon hand is, for each arm position.
static func _hand(kind: Weapon, arm: Arm, x0: int, hb: int) -> Vector2i:
	if arm == Arm.FLAIL:
		return Vector2i(x0 + 12, hb + 15)
	match kind:
		Weapon.SPEAR, Weapon.SARISSA, Weapon.LANCE:
			return [Vector2i(x0 + 11, hb + 5), Vector2i(x0 + 5, hb + 11), Vector2i(x0 + 15, hb + 10),
				Vector2i(x0 + 13, hb + 8), Vector2i(x0 + 11, hb + 7)][arm]
		Weapon.JAVELIN:
			return [Vector2i(x0 + 10, hb + 4), Vector2i(x0 + 3, hb + 15), Vector2i(x0 + 15, hb + 12),
				Vector2i(x0 + 13, hb + 6), Vector2i(x0 + 11, hb + 10)][arm]
		Weapon.SLING:
			return [Vector2i(x0 + 10, hb + 4), Vector2i(x0 + 6, hb + 20), Vector2i(x0 + 15, hb + 13),
				Vector2i(x0 + 13, hb + 6), Vector2i(x0 + 12, hb + 12)][arm]
		Weapon.BOW:
			return [Vector2i(x0 + 11, hb + 5), Vector2i(x0 + 17, hb + 11), Vector2i(x0 + 17, hb + 11),
				Vector2i(x0 + 15, hb + 7), Vector2i(x0 + 12, hb + 12)][arm]
	# swords
	return [Vector2i(x0 + 10, hb + 3), Vector2i(x0 + 5, hb + 17), Vector2i(x0 + 15, hb + 10),
		Vector2i(x0 + 13, hb + 3), Vector2i(x0 + 12, hb + 12)][arm]


static func _weapon(c: PixelCanvas, l: Look, hand: Vector2i, arm: Arm) -> void:
	var h := Vector2(hand)
	match l.weapon:
		Weapon.SWORD, Weapon.LONGSWORD, Weapon.FALCATA, Weapon.KHOPESH:
			var dir: Vector2 = [Vector2(0.35, 1), Vector2(-0.8, 0.6), Vector2(1, 0.1), Vector2(0.6, -0.8),
				Vector2(0.15, 1), Vector2(0.5, 1)][arm].normalized()
			var length := 12.0 if l.weapon == Weapon.LONGSWORD else (9.0 if l.weapon != Weapon.SWORD else 8.0)
			var tip := h + dir * length
			c.line(int(h.x - dir.x * 2), int(h.y - dir.y * 2), int(h.x), int(h.y), LEATHER)
			c.line(int(h.x), int(h.y), int(tip.x), int(tip.y), METAL)
			if l.weapon == Weapon.LONGSWORD:
				c.line(int(h.x + 1), int(h.y), int(tip.x + 1), int(tip.y), METAL.darkened(0.2))
			if l.weapon == Weapon.FALCATA or l.weapon == Weapon.KHOPESH:
				var side := Vector2(dir.y, -dir.x) # bend the blade forward
				var mid := h + dir * length * 0.6 + side * 1.5
				c.line(int(mid.x), int(mid.y), int(tip.x + side.x * 2), int(tip.y + side.y * 2), METAL)
				if l.weapon == Weapon.KHOPESH:
					c.set_px(int(tip.x + side.x * 3), int(tip.y + side.y * 3 - 1), METAL)
			c.rect(hand.x - 1, hand.y, 3, 1, BRONZE) # guard
		Weapon.SPEAR, Weapon.SARISSA, Weapon.LANCE:
			var dir: Vector2 = [Vector2(0.08, 1), Vector2(1, 0.06), Vector2(1, -0.05), Vector2(1, -0.18),
				Vector2(0.45, 1), Vector2(0.3, 1)][arm].normalized()
			var back := 10.0
			var reach := 30.0
			if l.weapon == Weapon.SARISSA:
				back = 14.0
				reach = 44.0
				if arm == Arm.REST:
					dir = Vector2(0.22, 1).normalized()
			elif l.weapon == Weapon.LANCE:
				reach = 32.0
			var a := h - dir * back
			var b := h + dir * reach
			c.line(int(a.x), int(a.y), int(b.x), int(b.y), WOOD)
			var head := h + dir * (reach - 3.0)
			c.thick_line(int(head.x), int(head.y), int(b.x), int(b.y), 2, METAL)
		Weapon.JAVELIN:
			if arm == Arm.STRIKE or arm == Arm.FOLLOW:
				return # thrown
			var dir: Vector2 = Vector2(1, 0.25).normalized() if arm == Arm.RAISED else Vector2(0.3, 1).normalized()
			var a := h - dir * 6.0
			var b := h + dir * 17.0
			c.line(int(a.x), int(a.y), int(b.x), int(b.y), WOOD)
			c.set_px(int(b.x), int(b.y), METAL)
		Weapon.SLING:
			match arm:
				Arm.RAISED:
					for k in 10:
						var ang := TAU * k / 10.0
						c.set_px(hand.x + int(round(cos(ang) * 4.0)), hand.y + 4 + int(round(sin(ang) * 2.0)), LEATHER)
				Arm.STRIKE:
					c.line(hand.x, hand.y, hand.x + 5, hand.y - 2, LEATHER)
				_:
					c.line(hand.x, hand.y, hand.x + 1, hand.y - 5, LEATHER)
					c.set_px(hand.x + 1, hand.y - 6, IRON)
		Weapon.BOW:
			var bulge := 3
			for t in range(-8, 9):
				var x := hand.x + 1 + int(round(bulge * (1.0 - (t / 8.0) * (t / 8.0))))
				c.set_px(x, hand.y + t, WOOD)
			if arm in [Arm.REST, Arm.FOLLOW, Arm.PARRY, Arm.FLAIL]:
				c.line(hand.x + 1, hand.y - 8, hand.x + 1, hand.y + 8, WHITE.darkened(0.3))


## A shield centred at (cx, cy).
static func _shield(c: PixelCanvas, l: Look, cx: int, cy: int) -> void:
	var col := l.shield_color
	var rim := l.shield_rim
	match l.shield:
		Shield.SCUTUM:
			c.rect(cx - 5, cy - 10, 10, 21, col)
			c.rect(cx - 5, cy - 10, 1, 21, col.darkened(0.25))
			c.rect(cx + 4, cy - 10, 1, 21, col.darkened(0.25))
			c.rect(cx - 5, cy + 10, 10, 1, rim)
			c.rect(cx - 5, cy - 10, 10, 1, rim)
			if l.emblem.a > 0.0:
				c.line(cx - 4, cy + 8, cx - 1, cy + 3, l.emblem)
				c.line(cx + 3, cy + 8, cx + 1, cy + 3, l.emblem)
				c.line(cx - 4, cy - 8, cx - 1, cy - 3, l.emblem)
				c.line(cx + 3, cy - 8, cx + 1, cy - 3, l.emblem)
			c.circle(cx, cy, 2, BRONZE)
		Shield.OVAL:
			c.ellipse(cx, cy, 5, 11, rim)
			c.ellipse(cx, cy, 4, 10, col)
			c.rect(cx, cy - 9, 1, 19, col.darkened(0.3))
			if l.emblem.a > 0.0:
				c.set_px(cx - 2, cy + 6, l.emblem)
				c.set_px(cx + 2, cy + 6, l.emblem)
				c.set_px(cx - 2, cy - 6, l.emblem)
				c.set_px(cx + 2, cy - 6, l.emblem)
			c.rect(cx - 1, cy - 2, 3, 4, IRON)
		Shield.ROUND:
			c.circle(cx, cy, 7, rim)
			c.circle(cx, cy, 6, col)
			if l.emblem.a > 0.0:
				c.rect(cx - 1, cy - 3, 3, 7, l.emblem)
				c.rect(cx - 3, cy - 1, 7, 3, l.emblem)
				c.set_px(cx - 3, cy + 3, l.emblem)
				c.set_px(cx + 3, cy + 3, l.emblem)
				c.set_px(cx - 3, cy - 3, l.emblem)
				c.set_px(cx + 3, cy - 3, l.emblem)
		Shield.SMALL:
			c.circle(cx, cy, 5, rim)
			c.circle(cx, cy, 4, col)
			if l.emblem.a > 0.0:
				c.rect(cx - 2, cy, 5, 1, l.emblem)
				c.rect(cx, cy - 2, 1, 5, l.emblem)
			c.circle(cx, cy, 1, METAL)
		Shield.PELTA:
			for y in range(-6, 7):
				for x in range(-6, 7):
					var inside := x * x + y * y <= 37
					var cut := x * x + (y - 6) * (y - 6) <= 12
					if inside and not cut:
						c.set_px(cx + x, cy + y, rim if x * x + y * y > 25 else col)
		Shield.EGYPT:
			c.rect(cx - 4, cy - 9, 9, 13, rim)
			c.ellipse(cx, cy + 4, 4, 5, rim)
			c.rect(cx - 3, cy - 8, 7, 12, col)
			c.ellipse(cx, cy + 4, 3, 4, col)
			c.rect(cx - 3, cy - 2, 7, 1, rim)
			c.rect(cx - 3, cy - 5, 7, 1, rim)


# ------------------------------------------------------------------ horse and rider

## A rider on his horse, 60 x 48, facing right (drawn with the canvas shifted 2 to the right).
static func _draw_mounted(c: PixelCanvas, l: Look, v: int, p: Pose) -> void:
	c.ox = 2
	var horse := l.horses[v]
	var dark := horse.darkened(0.35)
	var y := 17 + p.lift
	var hips: Array[int] = [14, 19, 33, 38]
	# Far legs, then tail, body, near legs.
	for i in [0, 2]:
		c.thick_line(hips[i], y - 4, p.hoofs[i].x, p.hoofs[i].y + 1, 2, dark)
		c.rect(p.hoofs[i].x - 1, p.hoofs[i].y, 3, 1, OUTLINE.lightened(0.15))
	var tail_end := Vector2i(4, y - 1) if p.gallop else Vector2i(8, y - 9)
	c.thick_line(11, y + 3, tail_end.x, tail_end.y, 2, dark)
	c.ellipse(26, y, 15, 6, horse)
	c.ellipse(26, y - 2, 13, 3, horse.lightened(0.06))
	for i in [1, 3]:
		c.thick_line(hips[i], y - 4, p.hoofs[i].x, p.hoofs[i].y + 1, 3, horse)
		c.rect(p.hoofs[i].x - 1, p.hoofs[i].y, 4, 1, OUTLINE.lightened(0.15))
	# Neck and head.
	var neck := Vector2i(37, y + 2)
	var poll := Vector2i(44, y + 10 - p.dip)
	if p.gallop:
		poll += Vector2i(2, -2)
	var muzzle := poll + Vector2i(6, -5)
	c.thick_line(neck.x, neck.y, poll.x, poll.y, 5, horse)
	c.thick_line(poll.x, poll.y, muzzle.x, muzzle.y, 4, horse)
	c.rect(muzzle.x - 1, muzzle.y - 1, 3, 3, dark)
	c.line(neck.x - 2, neck.y + 4, poll.x - 2, poll.y + 1, dark) # mane
	c.set_px(poll.x - 1, poll.y + 2, dark) # ears
	c.set_px(poll.x - 1, poll.y + 3, dark)
	c.set_px(poll.x + 2, poll.y, EYE)
	if l.barding:
		c.ellipse(26, y, 14, 5, l.armour)
		for yy in range(y - 4, y + 5, 2):
			for x in range(13 + (yy / 2) % 2, 40, 2):
				if _opaque_at(c, x, yy):
					c.set_px(x, yy, l.armour.darkened(0.3))
		c.thick_line(neck.x, neck.y, poll.x, poll.y, 4, l.armour)
		c.thick_line(poll.x, poll.y, muzzle.x - 1, muzzle.y + 1, 2, l.armour)
	if l.horse_cloth.a > 0.0:
		c.rect(19, y - 3, 12, 6, l.horse_cloth)
		c.rect(19, y - 3, 12, 1, l.horse_cloth.darkened(0.3))
		if l.cloth_spots:
			for k in 6:
				c.set_px(20 + (k * 5) % 11, y - 2 + (k * 3) % 5, LEATHER)
	elif l.saddle:
		c.rect(21, y + 3, 9, 2, LEATHER)

	# The rider.
	var skin := l.skins[v]
	var lean := p.lean
	var hb := 20 + p.lift
	var x0 := 22 + lean
	if l.cloak.a > 0.0:
		c.rect(x0 - 3 - (2 if p.gallop else 0), hb + 2, 4 + (2 if p.gallop else 0), 10, l.cloak)
	var leg := l.trousers if l.legs == Legs.TROUSERS else skin
	c.thick_line(x0 + 3, hb + 1, x0 + 5, hb - 6, 3, leg)
	c.rect(x0 + 4, hb - 7, 3, 2, LEATHER)
	_torso(c, l, skin, x0, hb, 8, 11)
	_head(c, l, v, x0 + 4, hb + 16, p.arm == Arm.FLAIL)
	_arms_and_weapon(c, l, skin, x0 - 1, hb - 1, 8, p)
