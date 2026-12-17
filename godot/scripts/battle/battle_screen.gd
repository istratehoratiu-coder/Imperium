class_name BattleScreen
extends Node3D
## Runs a battle: builds the simulation from the campaign's request, steps it at the chosen speed, moves the 3D
## camera, and turns mouse/keyboard into orders (port of the Unity BattleController + BattleCameraController).

signal finished(outcome: BattleTypes.Outcome)

enum Phase { DEPLOY, FIGHT, ENDED }

const STEP := 0.1
const PATH_POINT_SPACING := 2.5
const MIN_PATH_LENGTH := 5.0
const DOUBLE_CLICK_TIME := 0.3
const DRAG_THRESHOLD := 8.0 ## pixels the mouse must travel with a button held before it counts as a drag
const PAN_SPEED := 1.1 ## fraction of the camera distance per second
const EDGE_PAN_MARGIN := 6.0 ## pixels from the window edge where the camera starts to pan
const ZOOM_STEP := 1.15
const MIN_DISTANCE := 18.0
const MAX_DISTANCE := 340.0
const ROTATE_SPEED := 1.6 ## radians per second with Q/E
const VISIBILITY_REFRESH := 0.3 ## during deployment, how often line of sight is recomputed (units get dragged)

var sim: BattleSimulation
var phase: Phase = Phase.DEPLOY
var selected: BattleUnit
var speed := 1.0
var is_test_battle := false

## The path being drawn with the mouse right now (empty when not drawing).
var path_preview: Array[Vector2] = []
var preview_running := false

var view: BattleView
var hud: BattleHUD
var camera: Camera3D
## Camera rig: the point on the ground it looks at (battle coordinates), its heading and its distance.
var camera_focus := Vector2(0, -120)
var camera_yaw := 0.0 ## 0 looks towards +z (the enemy, for the player)
var camera_distance := 150.0

var _accumulator := 0.0
var _dragging: BattleUnit
var _drag_offset := Vector2.ZERO
var _drawing_path := false
var _panning := false
var _rotating := false
var _visibility_timer := 0.0
var _last_click_time := -1.0
var _last_click_screen := Vector2.ZERO
# Right button: a click gives an order, a drag draws a path (or pans the camera when there is no one to order).
var _right_order := false ## the right button went down with a commandable unit selected
var _right_dragged := false
var _right_press_screen := Vector2.ZERO
var _right_press_ground: Variant = null
var _last_right_time := -1.0
var _last_right_screen := Vector2.ZERO
var _result_sent := false


func setup(request: BattleTypes.Request, test_battle: bool) -> void:
	is_test_battle = test_battle
	sim = BattleSimulation.new(request)
	view = BattleView.new()
	add_child(view)
	camera = Camera3D.new()
	camera.fov = 55.0
	camera.near = 0.5
	camera.far = 3000.0
	add_child(camera)
	camera.make_current()
	view.setup(sim, self)
	# Start behind the player's army, looking at the enemy.
	camera_focus = Vector2(0.0, -BattleSimulation.DEPLOY_FRONT - 25.0)
	_update_camera()
	hud = BattleHUD.new()
	add_child(hud)
	hud.setup(self)


func _exit_tree() -> void:
	if sim != null:
		sim.dispose()


func _process(delta: float) -> void:
	if sim == null:
		return
	_pan_camera(delta)
	_update_mouse_drag()
	if phase == Phase.DEPLOY:
		_visibility_timer -= delta
		if _visibility_timer <= 0.0:
			_visibility_timer = VISIBILITY_REFRESH
			sim.update_visibility()
	if phase != Phase.FIGHT:
		return
	_accumulator += delta * speed
	var guard := 0
	while _accumulator >= STEP and guard < 40:
		sim.tick(STEP)
		_accumulator -= STEP
		guard += 1
	if sim.is_over:
		_end_battle()


# ------------------------------------------------------------------ commands (also used by the HUD)

func start_battle() -> void:
	if phase != Phase.DEPLOY:
		return
	phase = Phase.FIGHT
	_dragging = null


func set_speed(s: float) -> void:
	speed = s


func retreat() -> void:
	if phase != Phase.FIGHT:
		return
	sim.retreat()
	_end_battle()


func select(unit: BattleUnit) -> void:
	selected = unit
	hud.on_selection_changed()


## Gives the selected unit an order. During deployment every unit accepts orders; in battle only those the general can reach.
func give_order(order: BattleUnit.Order) -> void:
	var u := selected
	if u == null or u.side != sim.player() or u.is_general or not can_command(u):
		return
	sim.set_order(u, order)
	if order == BattleUnit.Order.HOLD:
		u.move_point = u.position
	hud.on_selection_changed()


## Walk or run for the selected unit's movement (R key, or the buttons in the order panel).
func set_running(running: bool) -> void:
	var u := selected
	if u == null or not can_command(u):
		return
	u.running = running
	if _drawing_path:
		preview_running = running
	hud.on_selection_changed()


## Right-click on the minimap: send the selected unit there (or, while deploying, place it there).
func order_move_from_map(p: Vector2) -> void:
	var u := selected
	if u == null or not can_command(u):
		return
	if phase == Phase.DEPLOY:
		u.position = BattleSimulation.clamp_to_deploy_zone(sim.player(), u, p)
		u.move_point = u.position
	else:
		sim.move_to(u, p)
	hud.on_selection_changed()


func can_command(u: BattleUnit) -> bool:
	return u != null and u.side == sim.player() and (phase == Phase.DEPLOY or (phase == Phase.FIGHT and sim.is_commandable(u)))


## Back to the campaign with the result (or restart, for a test battle).
func return_to_campaign() -> void:
	if _result_sent:
		return
	_result_sent = true
	finished.emit(sim.build_outcome())


func _end_battle() -> void:
	if phase == Phase.ENDED:
		return
	phase = Phase.ENDED
	_cancel_path()
	hud.show_result()


# ------------------------------------------------------------------ input

func _pan_camera(delta: float) -> void:
	var move := Vector2.ZERO # x: right, y: forward
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		move.y += 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		move.y -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		move.x += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		move.x -= 1
	# Pan when the mouse rests at the edge of the window.
	var vp := get_viewport()
	var mouse := vp.get_mouse_position()
	var rect := vp.get_visible_rect()
	if rect.has_point(mouse) and DisplayServer.window_is_focused() and not _panning and not _rotating:
		if mouse.x <= EDGE_PAN_MARGIN:
			move.x -= 1
		elif mouse.x >= rect.size.x - EDGE_PAN_MARGIN:
			move.x += 1
		if mouse.y <= EDGE_PAN_MARGIN:
			move.y += 1
		elif mouse.y >= rect.size.y - EDGE_PAN_MARGIN:
			move.y -= 1
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		turn -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		turn += 1.0
	if move == Vector2.ZERO and turn == 0.0:
		return
	camera_yaw += turn * ROTATE_SPEED * delta
	if move != Vector2.ZERO:
		move = move.normalized() * PAN_SPEED * camera_distance * delta
		camera_focus += camera_right() * move.x + camera_forward() * move.y
	_update_camera()


## The camera's heading on the ground, in battle coordinates.
func camera_forward() -> Vector2:
	return Vector2(sin(camera_yaw), cos(camera_yaw))


func camera_right() -> Vector2:
	return Vector2(cos(camera_yaw), -sin(camera_yaw))


## Centres the camera on a battle position (used by the minimap).
func focus_camera(p: Vector2) -> void:
	camera_focus = p
	_update_camera()


## Places the camera from the rig: lower and closer to the horizon when zoomed in, steeper when zoomed out.
func _update_camera() -> void:
	var half := Vector2(BattleSimulation.FIELD_HALF_WIDTH + 20.0, BattleSimulation.FIELD_HALF_DEPTH + 20.0)
	camera_focus = camera_focus.clamp(-half, half)
	camera_distance = clampf(camera_distance, MIN_DISTANCE, MAX_DISTANCE)
	var k := inverse_lerp(MIN_DISTANCE, MAX_DISTANCE, camera_distance)
	var pitch := deg_to_rad(lerpf(28.0, 62.0, sqrt(k)))
	var target := view.ground(camera_focus)
	var back := -camera_forward() * cos(pitch) * camera_distance
	var pos := target + Vector3(back.x, sin(pitch) * camera_distance, -back.y)
	# Never dip into a hill.
	var floor_y := view.terrain.height_at(BattleView.to_battle(pos)) + 4.0
	pos.y = maxf(pos.y, floor_y)
	camera.position = pos
	camera.look_at(target + Vector3(0, 1.0, 0), Vector3.UP)


## Where the four corners of the screen meet the ground (for the minimap's view outline).
func view_corners() -> Array[Vector2]:
	var size := get_viewport().get_visible_rect().size
	var result: Array[Vector2] = []
	for c in [Vector2(0, 0), Vector2(size.x, 0), size, Vector2(0, size.y)]:
		var from := camera.project_ray_origin(c)
		var dir := camera.project_ray_normal(c)
		var hit: Variant = view.ray_to_ground(from, dir)
		if hit == null:
			# Looking above the horizon: take a point far away along the view.
			var flat := Vector2(dir.x, -dir.z)
			if flat.length_squared() < 0.0001:
				flat = camera_forward()
			hit = BattleView.to_battle(from) + flat.normalized() * 600.0
		result.append(hit)
	return result


func _ground_point() -> Variant:
	var mouse := get_viewport().get_mouse_position()
	return view.ray_to_ground(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))


## Dragging a unit during deployment (left button), or drawing a path in battle (right button), while held.
func _update_mouse_drag() -> void:
	if phase == Phase.ENDED:
		return
	var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT if _drawing_path else MOUSE_BUTTON_LEFT)
	var hit: Variant = _ground_point()
	if hit == null:
		if not held:
			_dragging = null
			if _drawing_path:
				_finish_path()
		return
	var point: Vector2 = hit
	if _dragging != null:
		if held:
			_dragging.position = BattleSimulation.clamp_to_deploy_zone(sim.player(), _dragging, point + _drag_offset)
			_dragging.move_point = _dragging.position
		else:
			_dragging = null
		return
	if _drawing_path:
		if held:
			if path_preview[path_preview.size() - 1].distance_to(point) >= PATH_POINT_SPACING:
				path_preview.append(point)
		else:
			_finish_path()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event as InputEventKey)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom(1.0 / ZOOM_STEP)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom(ZOOM_STEP)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_handle_right_button(mb)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_rotating = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and phase != Phase.ENDED:
			_handle_left_press(mb)
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		var rel := motion.relative
		if _right_order and not _right_dragged and motion.position.distance_to(_right_press_screen) > DRAG_THRESHOLD:
			_right_dragged = true
			_start_right_drag()
		if _panning:
			# Drag the ground: the world follows the mouse.
			var k := camera_distance * 0.0016
			camera_focus += -camera_right() * rel.x * k + camera_forward() * rel.y * k
			_update_camera()
		elif _rotating:
			camera_yaw += rel.x * 0.008
			_update_camera()


func _handle_key(e: InputEventKey) -> void:
	match e.keycode:
		KEY_ESCAPE:
			_cancel_path()
			select(null)
		KEY_R:
			if selected != null:
				set_running(not selected.running)
		KEY_G:
			if sim.player().general.is_active():
				select(sim.player().general)
		KEY_1: set_speed(1.0)
		KEY_2: set_speed(2.0)
		KEY_3: set_speed(4.0)
		KEY_ENTER, KEY_KP_ENTER:
			if phase == Phase.DEPLOY:
				start_battle()
			elif phase == Phase.ENDED:
				return_to_campaign()


func _handle_left_press(mb: InputEventMouseButton) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var double_click := now - _last_click_time < DOUBLE_CLICK_TIME and mb.position.distance_to(_last_click_screen) < 12.0
	_last_click_time = now
	_last_click_screen = mb.position
	var hit: Variant = _ground_point()
	if hit == null:
		return
	var point: Vector2 = hit
	var clicked := sim.unit_at(point, 2.5)
	if clicked != null and not sim.can_see(sim.player(), clicked):
		clicked = null # can't click what you can't see

	# Deployment: drag your units around inside the zone.
	if phase == Phase.DEPLOY:
		if clicked != null and clicked.side == sim.player():
			select(clicked)
			_dragging = clicked
			_drag_offset = clicked.position - point
		else:
			select(null)
		return
	_handle_battle_click(clicked, point, double_click)


## In battle the left button selects: click one of your units to select it, the ground to clear the selection.
func _handle_battle_click(clicked: BattleUnit, _point: Vector2, _double_click: bool) -> void:
	if clicked != null and clicked.side == sim.player():
		select(clicked)
	elif clicked == null:
		select(null)


## Right button with a unit selected: click an enemy to attack it, click the ground to go there, or press on the
## ground and drag to draw the path. Double-click runs. With nothing to command, right-drag pans the camera.
func _handle_right_button(mb: InputEventMouseButton) -> void:
	if mb.pressed:
		_right_dragged = false
		_right_press_screen = mb.position
		_right_order = phase != Phase.ENDED and can_command(selected)
		_right_press_ground = _ground_point() if _right_order else null
		_panning = not _right_order
		return
	_panning = false
	var was_order := _right_order
	_right_order = false
	if not was_order or _right_dragged:
		return # a pan, or a path (finished when the button came up, in _update_mouse_drag)
	var now := Time.get_ticks_msec() / 1000.0
	var double_click := now - _last_right_time < DOUBLE_CLICK_TIME and mb.position.distance_to(_last_right_screen) < 12.0
	_last_right_time = now
	_last_right_screen = mb.position
	if _right_press_ground == null:
		return
	var point: Vector2 = _right_press_ground
	var u := selected
	if phase == Phase.DEPLOY:
		order_move_from_map(point)
		return
	var clicked := sim.unit_at(point, 2.5)
	if clicked != null and (clicked.side == sim.player() or not sim.can_see(sim.player(), clicked)):
		clicked = null
	if clicked != null:
		var order := BattleUnit.Order.FLANK if u.order == BattleUnit.Order.FLANK and not u.is_general else BattleUnit.Order.ATTACK
		sim.set_order(u, order, clicked)
	else:
		sim.move_to(u, point)
	if double_click:
		u.running = true
	hud.on_selection_changed()


## The right button was dragged: draw a path in battle when it started on open ground, else pan the camera.
func _start_right_drag() -> void:
	var u := selected
	if phase != Phase.FIGHT or _right_press_ground == null or not can_command(u):
		_panning = true
		return
	var start: Vector2 = _right_press_ground
	var on := sim.unit_at(start, 2.5)
	if on != null and on.side != sim.player() and sim.can_see(sim.player(), on):
		_panning = true
		return
	_drawing_path = true
	preview_running = u.running
	path_preview.clear()
	path_preview.append(u.position)
	path_preview.append(start)


func _finish_path() -> void:
	_drawing_path = false
	var u := selected
	if u != null and sim.is_commandable(u) and path_preview.size() >= 2:
		u.running = preview_running
		var points: Array[Vector2] = path_preview.slice(1) # the first point is where the unit stands
		if _path_length(path_preview) < MIN_PATH_LENGTH:
			sim.move_to(u, points[points.size() - 1])
		else:
			sim.move_along(u, points)
		hud.on_selection_changed()
	path_preview.clear()


func _cancel_path() -> void:
	_drawing_path = false
	path_preview.clear()


static func _path_length(points: Array[Vector2]) -> float:
	var length := 0.0
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
	return length


func _zoom(factor: float) -> void:
	camera_distance *= factor
	_update_camera()
