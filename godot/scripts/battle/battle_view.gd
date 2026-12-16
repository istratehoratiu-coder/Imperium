class_name BattleView
extends Node2D
## Draws the battle (port of the Unity BattleRenderer, as a top-down 2D view with upright pixel-art soldiers):
## ground, deployment zone, every soldier, the fallen, missile volleys, move paths, the command radius and
## the selection. Each soldier has his own position that walks towards his slot in the formation, so wheeling,
## routing and filling gaps look smooth instead of the whole block jumping.
##
## Battle coordinates (x, z) map to the screen as x -> right, z -> up (so the player, at negative z, is at the bottom).

const SCALE := 8.0 ## screen pixels per battle unit (at zoom 1)
const FOOT_HEIGHT := 1.8
const HORSE_HEIGHT := 2.5
const MAX_FALLEN := 6000

const GROUND := Color(0.42, 0.5, 0.3)
const GROUND_DARK := Color(0.39, 0.475, 0.28)
const DEPLOY_ZONE := Color(0.5, 0.62, 0.36, 0.55)
const COMMAND_RING := Color(1.0, 0.85, 0.3, 0.8)
const SELECTION := Color(0.4, 1.0, 0.4)
const MISSILE := Color(0.2, 0.15, 0.1)
const WALK_PATH := Color(0.95, 0.92, 0.8)
const RUN_PATH := Color(1.0, 0.55, 0.15)

var sim: BattleSimulation
var screen: BattleScreen

## Visual state of one regiment's soldiers.
class Formation:
	var pos := PackedVector2Array()
	var count := 0
	var texture: Texture2D
	var height := FOOT_HEIGHT
	var size := Vector2.ZERO ## sprite size in battle units

var _formations := {} # BattleUnit -> Formation
var _fallen: _FallenLayer
var _clock := 0.0


func setup(simulation: BattleSimulation, owner: BattleScreen) -> void:
	sim = simulation
	screen = owner
	var ground := _Ground.new()
	add_child(ground)
	_fallen = _FallenLayer.new()
	add_child(_fallen)
	# Soldiers and overlays are drawn by this node, above the ground and the fallen.
	z_index = 0
	ground.z_index = -2
	_fallen.z_index = -1
	ground.show_behind_parent = true
	_fallen.show_behind_parent = true
	for u in sim.units:
		var tex := SoldierSprites.create(u.unit_class, u.side.color, u.is_general)
		var f := Formation.new()
		f.texture = tex
		f.height = HORSE_HEIGHT if SoldierSprites.is_mounted(u.unit_class, u.is_general) else FOOT_HEIGHT
		f.size = Vector2(f.height * tex.get_width() / float(tex.get_height()), f.height)
		f.count = u.men
		f.pos.resize(maxi(1, u.start_men))
		for i in f.count:
			f.pos[i] = _slot(u, i, f.count)
		_formations[u] = f


static func to_screen(p: Vector2) -> Vector2:
	return Vector2(p.x * SCALE, -p.y * SCALE)


static func to_battle(s: Vector2) -> Vector2:
	return Vector2(s.x / SCALE, -s.y / SCALE)


func _process(delta: float) -> void:
	if sim == null:
		return
	var fighting := screen.phase == BattleScreen.Phase.FIGHT
	var dt := delta * screen.speed if fighting else delta
	_clock += dt
	var snap := screen.phase == BattleScreen.Phase.DEPLOY
	for u in _formations:
		_update_formation(u, _formations[u], dt, snap)
	queue_redraw()


func _update_formation(u: BattleUnit, f: Formation, dt: float, snap: bool) -> void:
	# Soldiers lost since last frame fall where they stand; a man from the back steps into the gap.
	var alive := u.men if u.is_active() else 0
	while f.count > alive:
		var front := mini(f.count, u.files * 2)
		var victim := f.count - 1 if u.status == BattleUnit.Status.ROUTING or not u.is_active() else sim.rng.randi_range(0, front - 1)
		if u.status != BattleUnit.Status.FLED:
			_fallen.add(f, f.pos[victim], sim.rng.randf())
		f.pos[victim] = f.pos[f.count - 1]
		f.count -= 1
	if not u.is_active():
		return

	var run := 1.7 if u.is_running_now else 1.0
	var max_step := u.speed * run * 1.25 * dt
	for i in f.count:
		var target := _slot(u, i, f.count)
		if snap:
			f.pos[i] = target
			continue
		var d := target - f.pos[i]
		var dist := d.length()
		if dist < 0.001:
			continue
		# Catch up faster when far behind (e.g. after a sharp turn), never teleport.
		var step := max_step + dist * 1.5 * dt
		f.pos[i] = target if dist <= step else f.pos[i] + d / dist * step


## Where soldier i of n stands: a slot in the ranks, or a loose crowd when routing.
func _slot(u: BattleUnit, i: int, n: int) -> Vector2:
	var h1 := hash01(u.id * 7919 + i)
	var h2 := hash01(u.id * 104729 + i * 31)
	if u.status == BattleUnit.Status.ROUTING:
		# A loose crowd around the fleeing centre, each man keeping his own spot in it.
		var radius := sqrt(n) * u.spacing * 0.9
		var angle := h1 * TAU
		return u.position + Vector2(cos(angle), sin(angle)) * (sqrt(h2) * radius)
	var files := u.files
	var ranks := ceili(n / float(files))
	var file := i % files
	var rank := i / files
	var x := (file - (files - 1) * 0.5) * u.spacing + (h1 - 0.5) * u.spacing * 0.3
	var z := ((ranks - 1) * 0.5 - rank) * u.spacing + (h2 - 0.5) * u.spacing * 0.3
	if u.status == BattleUnit.Status.MELEE and rank < 2:
		z += sin(_clock * 5.0 + i) * 0.25
	return u.position + u.right() * x + u.forward * z


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if sim == null:
		return
	if screen.phase == BattleScreen.Phase.DEPLOY:
		_draw_deploy_zone()
	_draw_rings()
	_draw_paths()

	# Back to front: units farther up the screen first.
	var order: Array = _formations.keys().filter(func(u: BattleUnit) -> bool: return u.is_active())
	order.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return a.position.y > b.position.y)
	for u in order:
		_draw_formation(u, _formations[u])
	_draw_volleys()


func _draw_formation(u: BattleUnit, f: Formation) -> void:
	# Sprites are drawn facing right; mirror them when the unit faces left on screen.
	var flip := u.forward.x < -0.05
	var moving := u.status == BattleUnit.Status.MOVING or u.status == BattleUnit.Status.ROUTING
	var t := _clock * (13.0 if u.is_running_now or u.status == BattleUnit.Status.ROUTING else 8.0)
	var w := f.size.x * SCALE
	var h := f.size.y * SCALE
	var size := Vector2(-w if flip else w, h)
	for i in f.count:
		var bob := absf(sin(t + hash01(u.id * 31 + i) * 6.0)) * 0.12 * SCALE if moving else 0.0
		var p := to_screen(f.pos[i])
		var rect := Rect2(Vector2(p.x - size.x * 0.5, p.y - h - bob), size)
		draw_texture_rect(f.texture, rect, false)


func _draw_volleys() -> void:
	for v in sim.volleys:
		var k := (sim.time - v.time) / 1.2
		if k < 0.0 or k > 1.0:
			continue
		var from := to_screen(v.from)
		var to := to_screen(v.to)
		var dir := (to - from).normalized()
		var side := Vector2(-dir.y, dir.x)
		var length := maxf(1.0, from.distance_to(to))
		var arc := minf(18.0 * SCALE, length * 0.25)
		for i in v.count:
			var spread := (hash01(i * 13 + int(v.time * 10.0)) - 0.5) * 10.0 * SCALE
			var p := from.lerp(to, k) + side * spread * 0.1 + Vector2(0, -(1.5 * SCALE + sin(k * PI) * arc))
			var slope := cos(k * PI) * arc * PI / length
			var heading := (dir + Vector2(0, -slope)).normalized()
			draw_line(p - heading * 0.6 * SCALE, p + heading * 0.6 * SCALE, MISSILE, 1.5)


## Drawn paths: the one being drawn now, and the remaining route of every player unit on the move.
func _draw_paths() -> void:
	var preview := screen.path_preview
	if preview.size() > 1:
		var col := RUN_PATH if screen.preview_running else WALK_PATH
		_polyline(preview, col, 3.5)
		_marker(preview[preview.size() - 1], col)
	for u in sim.player().units:
		if not u.is_fighting() or u.order != BattleUnit.Order.MOVE_TO:
			continue
		var col := RUN_PATH if u.running else WALK_PATH
		var pts: Array[Vector2] = [u.position]
		if u.path.is_empty():
			pts.append(u.move_point)
		else:
			pts.append_array(u.path)
		_polyline(pts, col, 3.0 if u == screen.selected else 1.8)
		_marker(u.move_point, col)


func _polyline(points: Array[Vector2], col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for p in points:
		pts.append(to_screen(p))
	draw_polyline(pts, col, width, true)


func _marker(p: Vector2, col: Color) -> void:
	draw_arc(to_screen(p), 2.0 * SCALE, 0.0, TAU, 32, col, 2.0, true)


func _draw_rings() -> void:
	var g := sim.player().general
	if sim.player().general_alive():
		draw_arc(to_screen(g.position), BattleSimulation.COMMAND_RADIUS * SCALE, 0.0, TAU, 96, COMMAND_RING, 2.5, true)
	var s := screen.selected
	if s != null and s.is_active():
		var r := maxf(s.half_width(), s.half_depth()) + 2.0
		draw_arc(to_screen(s.position), r * SCALE, 0.0, TAU, 64, SELECTION, 2.5, true)


func _draw_deploy_zone() -> void:
	var top_left := to_screen(Vector2(-BattleSimulation.DEPLOY_HALF_WIDTH, -BattleSimulation.DEPLOY_FRONT))
	var size := Vector2(BattleSimulation.DEPLOY_HALF_WIDTH * 2.0, BattleSimulation.DEPLOY_BACK - BattleSimulation.DEPLOY_FRONT) * SCALE
	draw_rect(Rect2(top_left, size), DEPLOY_ZONE)
	draw_rect(Rect2(top_left, size), Color(0.8, 0.95, 0.6, 0.8), false, 2.0)


static func hash01(n: int) -> float:
	var x := n & 0xFFFFFFFF
	x ^= x >> 16
	x = (x * 0x7feb352d) & 0xFFFFFFFF
	x ^= x >> 15
	x = (x * 0x846ca68b) & 0xFFFFFFFF
	x ^= x >> 16
	return (x & 0xFFFFFF) / float(0x1000000)


## Grass, drawn once.
class _Ground:
	extends Node2D

	func _draw() -> void:
		var half := Vector2(BattleSimulation.FIELD_HALF_WIDTH + 60.0, BattleSimulation.FIELD_HALF_DEPTH + 60.0) * BattleView.SCALE
		draw_rect(Rect2(-half, half * 2.0), BattleView.GROUND)
		# A few darker patches so movement is easier to read.
		for i in 400:
			var p := Vector2((BattleView.hash01(i * 3 + 1) - 0.5) * half.x * 2.0, (BattleView.hash01(i * 7 + 2) - 0.5) * half.y * 2.0)
			var r := (0.6 + BattleView.hash01(i * 11 + 5) * 2.2) * BattleView.SCALE
			draw_set_transform(p, 0.0, Vector2(1.0, 0.6))
			draw_circle(Vector2.ZERO, r, BattleView.GROUND_DARK)
		draw_set_transform(Vector2.ZERO)
		# Field edge
		var field := Vector2(BattleSimulation.FIELD_HALF_WIDTH, BattleSimulation.FIELD_HALF_DEPTH) * BattleView.SCALE
		draw_rect(Rect2(-field, field * 2.0), Color(0.3, 0.36, 0.2, 0.6), false, 3.0)


## The fallen, redrawn only when someone falls (canvas items keep their draw commands).
class _FallenLayer:
	extends Node2D
	var _items: Array = [] # [texture, rect, rotation]
	var _dirty := false

	func add(f: BattleView.Formation, pos: Vector2, rnd: float) -> void:
		if _items.size() >= BattleView.MAX_FALLEN:
			return
		var w := f.size.x * BattleView.SCALE
		var h := f.size.y * BattleView.SCALE
		_items.append([f.texture, BattleView.to_screen(pos), Vector2(w, h), (rnd - 0.5) * 0.8 + PI * 0.5])
		_dirty = true

	func _process(_delta: float) -> void:
		if _dirty:
			_dirty = false
			queue_redraw()

	func _draw() -> void:
		for it in _items:
			var size: Vector2 = it[2]
			draw_set_transform(it[1], it[3], Vector2(1.0, 0.55))
			draw_texture_rect(it[0], Rect2(-size * 0.5, size), false, Color(0.45, 0.42, 0.4))
		draw_set_transform(Vector2.ZERO)
