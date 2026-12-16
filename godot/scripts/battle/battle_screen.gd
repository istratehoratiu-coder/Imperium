class_name BattleScreen
extends Node2D
## Runs a battle: builds the simulation from the campaign's request, steps it at the chosen speed, and turns
## mouse/keyboard into orders (port of the Unity BattleController + BattleCameraController).

signal finished(outcome: BattleTypes.Outcome)

enum Phase { DEPLOY, FIGHT, ENDED }

const STEP := 0.1
const PATH_POINT_SPACING := 2.5
const MIN_PATH_LENGTH := 5.0
const DOUBLE_CLICK_TIME := 0.3
const PAN_SPEED := 700.0
const ZOOM_STEP := 1.15
const MIN_ZOOM := 0.35
const MAX_ZOOM := 4.0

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
var camera: Camera2D

var _accumulator := 0.0
var _dragging: BattleUnit
var _drag_offset := Vector2.ZERO
var _drawing_path := false
var _panning := false
var _last_click_time := -1.0
var _last_click_screen := Vector2.ZERO
var _result_sent := false


func setup(request: BattleTypes.Request, test_battle: bool) -> void:
	is_test_battle = test_battle
	sim = BattleSimulation.new(request)
	view = BattleView.new()
	add_child(view)
	view.setup(sim, self)
	camera = Camera2D.new()
	camera.zoom = Vector2.ONE * 0.85
	camera.position = BattleView.to_screen(Vector2(0, -45))
	add_child(camera)
	camera.make_current()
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
	var move := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		move.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		move.y += 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		move.x += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		move.x -= 1
	if move != Vector2.ZERO:
		camera.position += move.normalized() * PAN_SPEED * delta / camera.zoom.x
		_clamp_camera()


func _ground_point() -> Vector2:
	return BattleView.to_battle(get_global_mouse_position())


## Dragging a unit during deployment, or drawing a path in battle, while the left button is held.
func _update_mouse_drag() -> void:
	if phase == Phase.ENDED:
		return
	var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var point := _ground_point()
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
			_zoom_at(ZOOM_STEP, mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(1.0 / ZOOM_STEP, mb.position)
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and phase != Phase.ENDED:
			_handle_left_press(mb)
	elif event is InputEventMouseMotion and _panning:
		camera.position -= (event as InputEventMouseMotion).relative / camera.zoom.x
		_clamp_camera()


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
	var point := _ground_point()
	var clicked := sim.unit_at(point)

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


## In battle: click your unit to select it. With a unit (or the general) selected: click an enemy to attack it,
## or press on the ground and drag to draw the path (a plain click goes straight there). Double-click = run.
func _handle_battle_click(clicked: BattleUnit, point: Vector2, double_click: bool) -> void:
	if clicked != null and clicked.side == sim.player():
		select(clicked)
		return
	var u := selected
	if u == null or not sim.is_commandable(u):
		if clicked == null:
			select(null)
		return
	if clicked != null: # enemy
		var order := BattleUnit.Order.FLANK if u.order == BattleUnit.Order.FLANK and not u.is_general else BattleUnit.Order.ATTACK
		sim.set_order(u, order, clicked)
		if double_click:
			u.running = true
		hud.on_selection_changed()
		return
	# Start drawing a path from the unit to the cursor.
	_drawing_path = true
	preview_running = u.running or double_click
	path_preview.clear()
	path_preview.append(u.position)
	path_preview.append(point)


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


func _zoom_at(factor: float, screen_pos: Vector2) -> void:
	var before := get_global_mouse_position()
	var z := clampf(camera.zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	camera.zoom = Vector2(z, z)
	var viewport_center := get_viewport().get_visible_rect().size * 0.5
	var after := camera.position + (screen_pos - viewport_center) / z
	camera.position += before - after
	_clamp_camera()


func _clamp_camera() -> void:
	var half := Vector2(BattleSimulation.FIELD_HALF_WIDTH, BattleSimulation.FIELD_HALF_DEPTH + 10.0) * BattleView.SCALE
	camera.position = camera.position.clamp(-half, half)
