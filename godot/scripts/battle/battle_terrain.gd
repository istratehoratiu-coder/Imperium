class_name BattleTerrain
extends RefCounted
## The battlefield's ground: a height map with a few rolling hills and a forest map with patches of woods.
## Generated from a seed, so the same seed always gives the same field. Knows nothing about rendering:
## the simulation uses it for line of sight and missile range, the view builds its meshes from it.
##
## Coordinates are battle coordinates (x, z) stored in a Vector2 (x, y), like everywhere in the battle code.

const CELL := 2.5 ## grid spacing in battle units
const MARGIN := 60.0 ## ground generated beyond the field's edge, for the view

const EYE_HEIGHT := 3.0 ## a soldier's eyes (and what can be seen of him: heads, spears, standards) above the ground
const FOREST_SIGHT := 16.0 ## how far one can see through woods
const FOREST_THRESHOLD := 0.5 ## forest density from which a spot counts as woods
const LOS_STEP := 4.0

var half_width: float
var half_depth: float
var origin := Vector2.ZERO ## battle position of grid point (0, 0)
var cols := 0
var rows := 0
var heights := PackedFloat32Array()
var forest := PackedFloat32Array() ## 0 (open) to 1 (dense woods)

## For the view: centres and radii of the forest patches, and the hills, as generated.
var hills: Array[Vector4] = [] # (x, z, radius, height)
var woods: Array[Vector3] = [] # (x, z, radius)


func _init(field_half_width: float, field_half_depth: float, seed_value: int, keep_clear: Array[Rect2] = []) -> void:
	half_width = field_half_width
	half_depth = field_half_depth
	origin = Vector2(-half_width - MARGIN, -half_depth - MARGIN)
	cols = int(ceil((half_width + MARGIN) * 2.0 / CELL)) + 1
	rows = int(ceil((half_depth + MARGIN) * 2.0 / CELL)) + 1
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_place_hills(rng)
	_place_woods(rng, keep_clear)
	_build_grids()


## A flat, empty field (for tests).
static func flat(field_half_width: float, field_half_depth: float) -> BattleTerrain:
	var t := BattleTerrain.new(field_half_width, field_half_depth, 0)
	t.hills.clear()
	t.woods.clear()
	t._build_grids()
	return t


# ------------------------------------------------------------------ generation

func _place_hills(rng: RandomNumberGenerator) -> void:
	hills.clear()
	# A few big hills anywhere on the field, some smaller rises, and a gentle ridge line or two near the edges.
	var count := rng.randi_range(5, 8)
	for i in count:
		var big := i < 3
		var r := rng.randf_range(35.0, 60.0) if big else rng.randf_range(18.0, 32.0)
		var h := rng.randf_range(12.0, 22.0) if big else rng.randf_range(5.0, 10.0)
		var p := Vector2(rng.randf_range(-half_width, half_width), rng.randf_range(-half_depth, half_depth) * 0.85)
		hills.append(Vector4(p.x, p.y, r, h))
	# Rising ground outside the field, so the horizon isn't flat.
	for i in 10:
		var a := TAU * i / 10.0 + rng.randf_range(-0.2, 0.2)
		var p := Vector2(cos(a) * (half_width + MARGIN * 0.9), sin(a) * (half_depth + MARGIN * 0.9))
		hills.append(Vector4(p.x, p.y, rng.randf_range(40.0, 70.0), rng.randf_range(10.0, 22.0)))


func _place_woods(rng: RandomNumberGenerator, keep_clear: Array[Rect2]) -> void:
	woods.clear()
	var wanted := rng.randi_range(8, 12)
	var tries := 0
	while woods.size() < wanted and tries < 200:
		tries += 1
		var r := rng.randf_range(14.0, 32.0)
		var p := Vector2(rng.randf_range(-half_width - 20.0, half_width + 20.0), rng.randf_range(-half_depth, half_depth))
		var blocked := false
		for rect in keep_clear:
			if rect.grow(r).has_point(p):
				blocked = true
				break
		if not blocked:
			woods.append(Vector3(p.x, p.y, r))


func _build_grids() -> void:
	heights.resize(cols * rows)
	forest.resize(cols * rows)
	for j in rows:
		for i in cols:
			var p := origin + Vector2(i, j) * CELL
			var h := 0.0
			for hill in hills:
				var dx := p.x - hill.x
				var dz := p.y - hill.y
				var d2 := (dx * dx + dz * dz) / (hill.z * hill.z)
				if d2 < 9.0:
					h += hill.w * exp(-d2 * 1.6)
			# Small undulation so even the "flat" ground isn't a table.
			h += sin(p.x * 0.045 + p.y * 0.02) * 0.3 + sin(p.y * 0.06 - p.x * 0.03) * 0.25
			heights[j * cols + i] = h
			var f := 0.0
			for w in woods:
				var d := p.distance_to(Vector2(w.x, w.y))
				if d > w.z * 1.4:
					continue
				var a := atan2(p.y - w.y, p.x - w.x)
				var edge := w.z * (0.85 + 0.15 * sin(a * 3.0 + w.x) + 0.1 * sin(a * 5.0 + w.y))
				f = maxf(f, clampf((1.0 - d / edge) * 4.0, 0.0, 1.0))
			forest[j * cols + i] = f


# ------------------------------------------------------------------ queries

## Smooth (bilinear) height of the ground at a battle position.
func height_at(p: Vector2) -> float:
	return _bilinear(heights, p)


## Forest density (0 to 1) at a battle position.
func forest_at(p: Vector2) -> float:
	return _bilinear(forest, p)


func is_forest(p: Vector2) -> bool:
	return forest_at(p) >= FOREST_THRESHOLD


func _bilinear(grid: PackedFloat32Array, p: Vector2) -> float:
	var gx := clampf((p.x - origin.x) / CELL, 0.0, cols - 1.001)
	var gz := clampf((p.y - origin.y) / CELL, 0.0, rows - 1.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - i
	var fz := gz - j
	var k := j * cols + i
	var a := lerpf(grid[k], grid[k + 1], fx)
	var b := lerpf(grid[k + cols], grid[k + cols + 1], fx)
	return lerpf(a, b, fz)


## Normal of the ground (for shading the minimap).
func normal_at(p: Vector2) -> Vector3:
	var dx := height_at(p + Vector2(CELL, 0)) - height_at(p - Vector2(CELL, 0))
	var dz := height_at(p + Vector2(0, CELL)) - height_at(p - Vector2(0, CELL))
	return Vector3(-dx, 2.0 * CELL, -dz).normalized()


## Can someone standing at `from` see someone standing at `to`? Hills block the view when the ground rises above
## the line between their eyes; woods block it once the line has run through more than FOREST_SIGHT of forest
## (so a regiment deep inside a wood is hidden, one at its edge can still be seen and can look out).
func has_line_of_sight(from: Vector2, to: Vector2) -> bool:
	var dist := from.distance_to(to)
	if dist < LOS_STEP:
		return true
	var steps := int(dist / LOS_STEP)
	var h_from := height_at(from) + EYE_HEIGHT
	var h_to := height_at(to) + EYE_HEIGHT
	var step_len := dist / steps
	var in_woods := 0.0
	for s in range(1, steps):
		var t := float(s) / steps
		var p := from.lerp(to, t)
		# Nearest grid point: fast enough to run for every pair of regiments.
		var i := clampi(roundi((p.x - origin.x) / CELL), 0, cols - 1)
		var j := clampi(roundi((p.y - origin.y) / CELL), 0, rows - 1)
		var k := j * cols + i
		if heights[k] > lerpf(h_from, h_to, t) + 0.3:
			return false
		if forest[k] >= FOREST_THRESHOLD:
			in_woods += step_len
			if in_woods > FOREST_SIGHT:
				return false
	return true
