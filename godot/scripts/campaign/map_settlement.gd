class_name MapSettlement
extends Node2D
## A town on the campaign map, drawn as a small model seen from above at an angle: a cluster of lime-washed
## houses with terracotta roofs inside a stone circuit wall with towers and a gate. Capitals are larger and have a
## temple. Every town is laid out from its own seed, so no two look alike. Origin = the middle of the town's base.

const STONE := Color(0.7, 0.66, 0.58)
const STONE_SHADE := Color(0.5, 0.47, 0.42)
const STONE_TOP := Color(0.8, 0.77, 0.7)
const MARBLE := Color(0.9, 0.88, 0.83)
const MARBLE_SHADE := Color(0.66, 0.64, 0.6)
const GATE := Color(0.18, 0.13, 0.1)
const EDGE := Color(0.14, 0.11, 0.09, 0.55)
const WALLS := [Color(0.88, 0.84, 0.74), Color(0.82, 0.74, 0.6), Color(0.9, 0.88, 0.82), Color(0.76, 0.66, 0.52)]
const ROOFS := [Color(0.66, 0.31, 0.2), Color(0.58, 0.27, 0.18), Color(0.71, 0.38, 0.24), Color(0.52, 0.3, 0.22)]

var capital := false
## Width and height of the whole town, for picking and for placing labels, banners and armies.
var size := Vector2(48, 36)

var _houses: Array[Dictionary] = []
var _rx := 20.0 ## wall ellipse radii
var _ry := 8.0
var _cy := -9.0 ## wall ellipse centre (y)


func _init(is_capital: bool, seed_text: String) -> void:
	capital = is_capital
	size = Vector2(62, 44) if capital else Vector2(46, 34)
	_rx = size.x * 0.44
	_ry = size.y * 0.2
	_cy = -_ry - 2.0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_text)
	var count := 22 if capital else 13
	for i in count:
		# Houses scattered inside the walls, denser towards the middle.
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 0.85
		var pos := Vector2(cos(a) * _rx * r, _cy + sin(a) * _ry * r)
		if capital and absf(pos.x) < 11.0 and pos.y < _cy + 2.0 and pos.y > _cy - _ry:
			continue # leave room for the temple
		_houses.append({
			"pos": pos,
			"w": rng.randf_range(5.0, 8.0),
			"d": rng.randf_range(2.5, 4.0),
			"h": rng.randf_range(3.5, 6.5) + (2.0 if r < 0.3 else 0.0),
			"wall": WALLS[rng.randi() % WALLS.size()].lerp(Color.WHITE, rng.randf_range(-0.05, 0.1)),
			"roof": ROOFS[rng.randi() % ROOFS.size()].darkened(rng.randf_range(-0.05, 0.12)),
		})
	_houses.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.y < b.pos.y)


func _draw() -> void:
	# Shadow the town casts on the ground.
	_ellipse(Vector2(2.5, _cy + 1.5), _rx + 5.0, _ry + 4.0, Color(0.0, 0.0, 0.0, 0.28))
	_ellipse(Vector2(0, _cy), _rx + 1.5, _ry + 1.5, Color(0.42, 0.38, 0.3, 0.55)) # trodden ground

	# The back half of the wall, then the town, then the front half over it.
	_wall_arc(PI, TAU, true)
	var temple_done := false
	for hdef in _houses:
		if capital and not temple_done and hdef.pos.y > _cy - 1.0:
			_temple(Vector2(0, _cy + 1.0))
			temple_done = true
		_house(hdef)
	if capital and not temple_done:
		_temple(Vector2(0, _cy + 1.0))
	_wall_arc(0.0, PI, false)


## A box house: front face, side face, gabled roof.
func _house(hd: Dictionary) -> void:
	var p: Vector2 = hd.pos
	var w: float = hd.w
	var d: float = hd.d
	var h: float = hd.h
	var wall: Color = hd.wall
	var roof: Color = hd.roof
	var x0 := p.x - w * 0.5
	var x1 := p.x + w * 0.5
	var y := p.y
	var side := Vector2(d * 0.6, -d * 0.55) # receding to the upper right
	# Front wall (lit) and side wall (in shade).
	_poly([Vector2(x0, y), Vector2(x1, y), Vector2(x1, y - h), Vector2(x0, y - h)], wall)
	_poly([Vector2(x1, y), Vector2(x1, y) + side, Vector2(x1, y - h) + side, Vector2(x1, y - h)], wall.darkened(0.32))
	# A dark doorway or window.
	draw_rect(Rect2(p.x - 0.7, y - minf(2.6, h * 0.5), 1.4, minf(2.6, h * 0.5)), Color(0.2, 0.15, 0.12))
	# Roof: ridge runs left-right, slope facing us lit, back slope in shade.
	var ridge_l := Vector2(x0 - 0.4, y - h) + side * 0.5 + Vector2(0, -2.2)
	var ridge_r := Vector2(x1 + 0.4, y - h) + side * 0.5 + Vector2(0, -2.2)
	_poly([Vector2(x0 - 0.6, y - h + 0.4), Vector2(x1 + 0.6, y - h + 0.4), ridge_r, ridge_l], roof)
	_poly([Vector2(x1 + 0.6, y - h + 0.4), Vector2(x1, y - h) + side + Vector2(0.6, 0), ridge_r], roof.darkened(0.3))
	_poly([ridge_l, ridge_r, Vector2(x1, y - h) + side + Vector2(0.4, -0.3), Vector2(x0, y - h) + side + Vector2(0, -0.3)], roof.darkened(0.18))
	draw_line(ridge_l, ridge_r, roof.lightened(0.18), 0.6, true)
	draw_polyline(PackedVector2Array([Vector2(x0, y), Vector2(x1, y), Vector2(x1, y) + side]), EDGE, 0.5, true)


## A Greek-style temple: stepped base, a row of columns, pediment and roof.
func _temple(base: Vector2) -> void:
	var w := 20.0
	var x0 := base.x - w * 0.5
	var y := base.y
	var side := Vector2(4.0, -3.5)
	for s in 2: # steps
		var sw := w + 3.0 - s * 1.5
		_poly([Vector2(base.x - sw * 0.5, y - s * 1.2), Vector2(base.x + sw * 0.5, y - s * 1.2),
			Vector2(base.x + sw * 0.5, y - s * 1.2 - 1.2), Vector2(base.x - sw * 0.5, y - s * 1.2 - 1.2)], MARBLE.darkened(0.08 * s))
	var floor_y := y - 2.4
	var col_h := 9.0
	# Inner wall (cella) in shade behind the columns.
	_poly([Vector2(x0 + 1, floor_y), Vector2(x0 + w - 1, floor_y), Vector2(x0 + w - 1, floor_y - col_h), Vector2(x0 + 1, floor_y - col_h)], MARBLE_SHADE.darkened(0.15))
	_poly([Vector2(x0 + w, floor_y), Vector2(x0 + w, floor_y) + side, Vector2(x0 + w, floor_y - col_h) + side, Vector2(x0 + w, floor_y - col_h)], MARBLE_SHADE)
	for i in 7:
		var cx := x0 + 1.2 + i * (w - 2.4) / 6.0
		draw_rect(Rect2(cx - 0.8, floor_y - col_h, 1.6, col_h), MARBLE)
		draw_line(Vector2(cx + 0.5, floor_y), Vector2(cx + 0.5, floor_y - col_h), MARBLE_SHADE, 0.5)
	var top := floor_y - col_h
	_poly([Vector2(x0 - 0.8, top + 0.8), Vector2(x0 + w + 0.8, top + 0.8), Vector2(x0 + w + 0.8, top - 1.4), Vector2(x0 - 0.8, top - 1.4)], MARBLE)
	# Pediment and the long tiled roof going back.
	var apex := Vector2(base.x, top - 5.5)
	_poly([Vector2(x0 - 0.8, top - 1.4), Vector2(x0 + w + 0.8, top - 1.4), apex], MARBLE.darkened(0.05))
	_poly([Vector2(x0 + w + 0.8, top - 1.4), apex, apex + side, Vector2(x0 + w + 0.8, top - 1.4) + side], ROOFS[0].darkened(0.1))
	draw_polyline(PackedVector2Array([Vector2(x0 - 0.8, top - 1.4), apex, Vector2(x0 + w + 0.8, top - 1.4)]), EDGE, 0.6, true)


## Part of the circuit wall from angle a0 to a1 (0 = right, PI/2 = front), with towers and, in front, the gate.
func _wall_arc(a0: float, a1: float, back: bool) -> void:
	var steps := 28
	var h := 5.0 if capital else 4.2
	var pts: Array[Vector2] = []
	for i in steps + 1:
		var a := lerpf(a0, a1, i / float(steps))
		pts.append(Vector2(cos(a) * _rx, _cy + sin(a) * _ry))
	for i in steps:
		var a := pts[i]
		var b := pts[i + 1]
		var facing := b.x < a.x # front half runs right to left: we see its outer face
		var col := STONE if back != facing else STONE_SHADE
		if back:
			col = STONE_SHADE.lerp(STONE, 0.4)
		_poly([a, b, b + Vector2(0, -h), a + Vector2(0, -h)], col)
		draw_line(a + Vector2(0, -h), b + Vector2(0, -h), STONE_TOP, 1.0, true)
	# Crenellations along the top.
	for i in range(0, steps, 2):
		var m := pts[i].lerp(pts[i + 1], 0.5)
		draw_rect(Rect2(m.x - 0.6, m.y - h - 1.0, 1.2, 1.0), STONE_TOP)
	# Towers.
	var towers := 8 if capital else 6
	for t in towers:
		var a := t * TAU / towers + 0.2
		if fposmod(a, TAU) < a0 or fposmod(a, TAU) > a1:
			continue
		var c := Vector2(cos(a) * _rx, _cy + sin(a) * _ry)
		var tw := 3.4
		var th := h + 3.0
		_poly([c + Vector2(-tw * 0.5, 0.5), c + Vector2(tw * 0.5, 0.5), c + Vector2(tw * 0.5, -th), c + Vector2(-tw * 0.5, -th)], STONE)
		_poly([c + Vector2(tw * 0.5, 0.5), c + Vector2(tw * 0.5 + 1.2, -0.6), c + Vector2(tw * 0.5 + 1.2, -th - 1.1), c + Vector2(tw * 0.5, -th)], STONE_SHADE)
		_poly([c + Vector2(-tw * 0.5 - 0.4, -th), c + Vector2(tw * 0.5 + 0.4, -th), c + Vector2(tw * 0.5 + 1.6, -th - 1.1), c + Vector2(-tw * 0.5 + 0.8, -th - 1.1)], STONE_TOP)
		draw_rect(Rect2(c.x - 0.4, c.y - th + 1.5, 0.8, 1.4), GATE)
	if not back:
		# The gatehouse, front and centre.
		var g := Vector2(0, _cy + _ry)
		_poly([g + Vector2(-4.5, 0.5), g + Vector2(4.5, 0.5), g + Vector2(4.5, -h - 3.5), g + Vector2(-4.5, -h - 3.5)], STONE)
		_poly([g + Vector2(4.5, 0.5), g + Vector2(5.8, -0.5), g + Vector2(5.8, -h - 4.5), g + Vector2(4.5, -h - 3.5)], STONE_SHADE)
		_poly([g + Vector2(-1.6, 0.5), g + Vector2(1.6, 0.5), g + Vector2(1.6, -2.8), g + Vector2(0, -3.8), g + Vector2(-1.6, -2.8)], GATE)
		draw_line(g + Vector2(-4.5, -h - 3.5), g + Vector2(4.5, -h - 3.5), STONE_TOP, 1.0, true)


func _poly(points: Array, col: Color) -> void:
	var pv := PackedVector2Array(points)
	draw_colored_polygon(pv, col)
	pv.append(pv[0])
	draw_polyline(pv, Color(col.darkened(0.35), 0.6), 0.4, true)


func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 32:
		var a := i * TAU / 32.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


## A cloth banner on a pole, drawn white with folds; tint it with modulate. Origin = foot of the pole.
class Banner:
	extends Node2D
	var height := 30.0
	var _t := 0.0

	func _init(pole_height := 30.0) -> void:
		height = pole_height

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var top := Vector2(0, -height)
		draw_line(Vector2(0.6, 0), top + Vector2(0.6, 0), Color(0.0, 0.0, 0.0, 0.3), 1.6, true)
		draw_line(Vector2.ZERO, top, Color(0.36, 0.25, 0.15), 1.4, true)
		draw_circle(top + Vector2(0, -0.8), 1.1, Color(0.85, 0.7, 0.35))
		# The cloth hangs from a crossbar and ripples a little in the wind.
		var w := height * 0.42
		var h := height * 0.46
		var cols := 8
		for i in cols:
			var u0 := i / float(cols)
			var u1 := (i + 1) / float(cols)
			var s0 := sin(u0 * 5.0 - _t * 2.2) * 1.2 * u0
			var s1 := sin(u1 * 5.0 - _t * 2.2) * 1.2 * u1
			var shade := 0.78 + 0.22 * cos(u0 * 5.0 - _t * 2.2)
			var a := top + Vector2(1.0 + u0 * w, 1.0 + s0)
			var b := top + Vector2(1.0 + u1 * w, 1.0 + s1)
			var tail0 := h - (3.0 if i == cols - 1 else 0.0)
			draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(0, h - (4.0 if i >= cols - 2 else 0.0)), a + Vector2(0, tail0)]),
				Color(shade, shade, shade))
		draw_line(top + Vector2(0, 1.0), top + Vector2(w + 1.5, 1.0), Color(0.36, 0.25, 0.15), 1.0, true)
