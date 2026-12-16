class_name MapSprites
extends RefCounted
## Placeholder pixel-art sprites for the campaign map: towns, capitals and banners. Replace with real art later.

const STONE := Color(0.78, 0.74, 0.66)
const STONE_DARK := Color(0.58, 0.54, 0.48)
const ROOF := Color(0.72, 0.33, 0.2)
const ROOF_DARK := Color(0.55, 0.24, 0.14)
const MARBLE := Color(0.95, 0.93, 0.88)
const GATE := Color(0.25, 0.18, 0.12)
const WOOD := Color(0.45, 0.3, 0.16)
const OUTLINE := Color(0.12, 0.09, 0.07)


## Walled town; capitals are bigger and have a temple.
static func town(capital: bool) -> ImageTexture:
	var w := 64 if capital else 48
	var h := 52 if capital else 40
	var c := PixelCanvas.new(w, h)
	var wall_top := 18 if capital else 15

	# Houses peeking over the wall
	var houses := 6 if capital else 4
	for i in houses:
		var x := 6 + i * ((w - 12) / houses)
		var top := wall_top + 6 + (i % 2) * 3
		c.rect(x, wall_top - 2, 8, top - wall_top + 2, STONE)
		c.roof(x - 1, x + 8, top, x + 4, top + 4, ROOF if i % 2 == 0 else ROOF_DARK)

	if capital:
		# Temple: steps, columns, pediment
		var tx := w / 2 - 12
		c.rect(tx - 2, wall_top + 2, 28, 3, MARBLE)
		for col in 6:
			c.rect(tx + col * 4 + 1, wall_top + 5, 2, 12, MARBLE)
		c.rect(tx - 1, wall_top + 17, 26, 2, MARBLE)
		c.roof(tx - 2, tx + 25, wall_top + 19, tx + 12, wall_top + 26, MARBLE)

	# Wall with crenellations, towers, gate
	c.rect(2, 2, w - 4, wall_top - 2, STONE)
	for x in range(2, w - 2, 4):
		c.rect(x, wall_top, 2, 2, STONE)
	c.rect(2, 2, w - 4, 2, STONE_DARK)
	var tower_w := 10 if capital else 8
	var towers := [0, w - tower_w]
	if capital:
		towers.append(w / 2 - tower_w / 2)
	for tx in towers:
		c.rect(tx, 2, tower_w, wall_top + 6, STONE_DARK)
		for x in range(tx, tx + tower_w, 3):
			c.rect(x, wall_top + 8, 2, 2, STONE_DARK)
	c.rect(w / 2 - 3, 2, 6, 8, GATE)
	c.ellipse(w / 2, 10, 3, 2, GATE)

	c.add_outline(OUTLINE)
	return c.to_texture()


## White banner on a pole; tint it (modulate) with the owner's colour.
static func banner() -> ImageTexture:
	var c := PixelCanvas.new(16, 28)
	c.rect(1, 0, 2, 28, WOOD)
	for x in range(3, 15):
		var sag := int(round(sin(x * 0.6) * 1.2))
		c.rect(x, 15 + sag, 1, 11, Color.WHITE)
	c.add_outline(OUTLINE)
	return c.to_texture()
