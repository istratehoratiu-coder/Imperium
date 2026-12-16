class_name CampaignScreen
extends Node2D
## The campaign screen: map, camera, HUD and input. Port of the Unity CampaignInputController and
## CampaignCameraController (a top-down 2D camera instead of the pitched 3D one).

const PAN_SPEED := 700.0 ## screen pixels per second
const ZOOM_STEP := 1.15
const MIN_ZOOM := 0.9
const MAX_ZOOM := 5.0
const START_ZOOM := 2.2

var manager: CampaignManager
var map: CampaignMap
var hud: CampaignHUD
var camera: Camera2D
var _dragging := false
var _focus_tween: Tween


func setup(m: CampaignManager, raster: MapRasterData) -> void:
	manager = m
	map = CampaignMap.new()
	map.name = "Map"
	add_child(map)
	map.setup(manager, raster)

	camera = Camera2D.new()
	camera.zoom = Vector2.ONE * START_ZOOM
	add_child(camera)
	camera.make_current()

	hud = CampaignHUD.new()
	add_child(hud)
	hud.setup(manager)

	var capital: ProvinceState = null
	for p in manager.state.provinces_of(manager.state.player):
		if p.definition.is_capital:
			capital = p
			break
	camera.position = map.province_center(capital) if capital != null else map.map_size() * 0.5
	_clamp_camera()


## Hides the campaign (camera, HUD, input) while a battle is open.
func set_active(active: bool) -> void:
	visible = active
	hud.visible = active
	process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	if active:
		camera.make_current()


func _process(delta: float) -> void:
	map.update_label_scale(camera.zoom.x)
	if hud.is_modal_open():
		map.set_hovered(null)
		return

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

	var over_ui := get_viewport().gui_get_hovered_control() != null
	map.set_hovered(null if over_ui else map.pick(get_global_mouse_position()).province)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event as InputEventKey)
		return
	if hud.is_modal_open():
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(ZOOM_STEP, mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(1.0 / ZOOM_STEP, mb.position)
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var hit := map.pick(get_global_mouse_position())
			_handle_click(hit.army, hit.province)
	elif event is InputEventMouseMotion and _dragging:
		camera.position -= (event as InputEventMouseMotion).relative / camera.zoom.x
		_clamp_camera()


func _handle_key(e: InputEventKey) -> void:
	if hud.is_modal_open():
		# Only the dialog's own keys work while it is open.
		match e.keycode:
			KEY_ESCAPE: hud.cancel_modal()
			KEY_ENTER, KEY_KP_ENTER: hud.confirm_modal()
			KEY_Q: hud.quick_resolve_modal()
		return
	match e.keycode:
		KEY_ESCAPE:
			# Esc steps back one level: open panel -> selected army -> selected province.
			if not hud.try_close_action_panel():
				if manager.selected_army != null:
					manager.select_army(null)
				else:
					manager.select(null)
		KEY_B: hud.open_build_panel()
		KEY_R: hud.open_recruit_panel()
		KEY_ENTER, KEY_KP_ENTER: manager.end_turn()
		KEY_F:
			if manager.selected != null:
				focus_on(map.province_center(manager.selected))


## With one of your armies selected, clicking a neighbouring province (or an enemy army in it) moves / attacks.
## Otherwise a click on an army selects it, and a click on a province selects the province.
func _handle_click(clicked_army: ArmyState, clicked_province: ProvinceState) -> void:
	var clicked_own_army := clicked_army != null and manager.is_player_army(clicked_army)
	if manager.is_player_army(manager.selected_army) and clicked_province != null and not clicked_own_army \
			and manager.can_move_selected_to(clicked_province) == "":
		manager.move_selected_army(clicked_province)
		return
	if clicked_army != null:
		manager.select_army(clicked_army)
	else:
		manager.select(clicked_province) # clicking the sea deselects


func focus_on(world: Vector2) -> void:
	if _focus_tween != null:
		_focus_tween.kill()
	_focus_tween = create_tween()
	_focus_tween.tween_property(camera, "position", world, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Zoom keeping the world point under the cursor fixed.
func _zoom_at(factor: float, screen_pos: Vector2) -> void:
	var before := get_global_mouse_position()
	var z := clampf(camera.zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	camera.zoom = Vector2(z, z)
	var viewport_center := get_viewport().get_visible_rect().size * 0.5
	var after := camera.position + (screen_pos - viewport_center) / z
	camera.position += before - after
	_clamp_camera()


func _clamp_camera() -> void:
	var size := map.map_size()
	camera.position = camera.position.clamp(Vector2.ZERO, size)
