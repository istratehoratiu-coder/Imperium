class_name BattleMinimap
extends Control
## Overhead map of the whole battlefield in the top right corner: shaded hills, woods, every regiment the player
## can see (in its side's colour, drawn to scale and turned the way it faces), the general's command radius and
## the outline of what the camera shows. Click or drag on it to move the camera; right-click to send the
## selected unit there.

const WIDTH := 300.0
const BORDER := Color8(138, 109, 59)
const VIEW_OUTLINE := Color(1.0, 1.0, 1.0, 0.85)

var screen: BattleScreen
var sim: BattleSimulation
var _texture: ImageTexture
var _dragging := false


func setup(owner: BattleScreen) -> void:
	screen = owner
	sim = owner.sim
	var aspect := BattleSimulation.FIELD_HALF_DEPTH / BattleSimulation.FIELD_HALF_WIDTH
	custom_minimum_size = Vector2(WIDTH, roundf(WIDTH * aspect))
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	clip_contents = true
	_texture = ImageTexture.create_from_image(_render_terrain(sim.terrain))


## Shaded relief of the field, drawn once: lighter on slopes facing the sun, darker green where the woods are.
static func _render_terrain(t: BattleTerrain) -> Image:
	var w := int(BattleSimulation.FIELD_HALF_WIDTH * 2.0 / BattleTerrain.CELL)
	var h := int(BattleSimulation.FIELD_HALF_DEPTH * 2.0 / BattleTerrain.CELL)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var light := Vector3(-0.5, 0.75, 0.45).normalized()
	for py in h:
		for px in w:
			# Image y grows downwards; battle z grows towards the enemy (top of the minimap).
			var p := Vector2(-BattleSimulation.FIELD_HALF_WIDTH + (px + 0.5) * BattleTerrain.CELL,
				BattleSimulation.FIELD_HALF_DEPTH - (py + 0.5) * BattleTerrain.CELL)
			var height := t.height_at(p)
			var n := t.normal_at(p)
			var shade := clampf(0.55 + n.dot(light) * 0.6, 0.5, 1.2)
			var col := BattleView.GROUND.lerp(BattleView.GROUND_HIGH, clampf(height / 16.0, 0.0, 1.0))
			col = col.lerp(Color(0.14, 0.24, 0.1), clampf(t.forest_at(p) * 1.2, 0.0, 1.0))
			# Contour every 4 units of height so hills read clearly.
			if fposmod(height, 4.0) < 0.35 and height > 1.5:
				col = col.darkened(0.18)
			img.set_pixel(px, py, Color(col.r * shade, col.g * shade, col.b * shade))
	return img


func _process(_delta: float) -> void:
	queue_redraw()


func to_map(p: Vector2) -> Vector2:
	return Vector2((p.x / BattleSimulation.FIELD_HALF_WIDTH * 0.5 + 0.5) * size.x,
		(0.5 - p.y / BattleSimulation.FIELD_HALF_DEPTH * 0.5) * size.y)


func to_battle(m: Vector2) -> Vector2:
	return Vector2((m.x / size.x - 0.5) * 2.0 * BattleSimulation.FIELD_HALF_WIDTH,
		(0.5 - m.y / size.y) * 2.0 * BattleSimulation.FIELD_HALF_DEPTH)


func _scale() -> float:
	return size.x / (BattleSimulation.FIELD_HALF_WIDTH * 2.0)


func _draw() -> void:
	if sim == null:
		return
	draw_texture_rect(_texture, Rect2(Vector2.ZERO, size), false)
	var k := _scale()

	if screen.phase == BattleScreen.Phase.DEPLOY:
		var a := to_map(Vector2(-BattleSimulation.DEPLOY_HALF_WIDTH, -BattleSimulation.DEPLOY_FRONT))
		var b := to_map(Vector2(BattleSimulation.DEPLOY_HALF_WIDTH, -BattleSimulation.DEPLOY_BACK))
		draw_rect(Rect2(a, b - a), Color(0.6, 0.9, 0.4, 0.18))
		draw_rect(Rect2(a, b - a), Color(0.8, 0.95, 0.6, 0.7), false, 1.0)

	var player := sim.player()
	if player.general_alive():
		draw_arc(to_map(player.general.position), BattleSimulation.COMMAND_RADIUS * k, 0.0, TAU, 48,
			Color(BattleView.COMMAND_RING, 0.6), 1.0, true)

	for u in sim.units:
		if not u.is_active() or not sim.can_see(player, u):
			continue
		_draw_unit(u, k)

	# What the camera shows.
	var corners := screen.view_corners()
	var outline := PackedVector2Array()
	for c in corners:
		outline.append(to_map(c))
	outline.append(outline[0])
	draw_polyline(outline, VIEW_OUTLINE, 1.5, true)

	draw_rect(Rect2(Vector2.ZERO, size), BORDER, false, 2.0)


## A regiment as a small rectangle to scale (at least a few pixels), facing its direction.
func _draw_unit(u: BattleUnit, k: float) -> void:
	var c := to_map(u.position)
	var right := Vector2(u.right().x, -u.right().y)
	var fwd := Vector2(u.forward.x, -u.forward.y)
	var hw := maxf(u.half_width() * k, 2.5)
	var hd := maxf(u.half_depth() * k, 1.5)
	var pts := PackedVector2Array([
		c - right * hw + fwd * hd, c + right * hw + fwd * hd, c + right * hw - fwd * hd, c - right * hw - fwd * hd])
	var col := u.side.color
	if u.status == BattleUnit.Status.ROUTING:
		col = col.lerp(Color.WHITE, 0.5)
	draw_colored_polygon(pts, col)
	var edge := pts.duplicate()
	edge.append(pts[0])
	var selected := screen.is_selected(u)
	draw_polyline(edge, BattleView.SELECTION if selected else Color(0, 0, 0, 0.8), 1.5 if selected else 1.0)
	if u.is_general:
		draw_circle(c, 2.5, BattleHUD.GENERAL_COLOR)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				screen.focus_camera(to_battle(mb.position))
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			screen.order_move_from_map(to_battle(mb.position))
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		screen.focus_camera(to_battle((event as InputEventMouseMotion).position))
		accept_event()
