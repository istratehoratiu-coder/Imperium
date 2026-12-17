class_name BattleHUD
extends CanvasLayer
## Battle interface: strength bars, clock, speed and retreat buttons, deployment panel, order panel,
## unit cards, name tags over the units, messages and the result screen (port of the Unity BattleHUD).

const ORDERS := [
	[BattleUnit.Order.ATTACK, "Atacă"],
	[BattleUnit.Order.FLANK, "Învăluire"],
	[BattleUnit.Order.SKIRMISH, "Hărțuiește"],
	[BattleUnit.Order.HOLD, "Ține poziția"],
]
const GENERAL_COLOR := Color(0.95, 0.8, 0.3)
const MEN_COLOR := Color8(217, 164, 65)
const MORALE_COLOR := Color8(120, 170, 230)
const STAMINA_COLOR := Color8(140, 200, 90)
const COHESION_COLOR := Color8(200, 140, 210)

var screen: BattleScreen
var sim: BattleSimulation

var _root: Control
var _player_bar: ProgressBar
var _player_men: Label
var _enemy_bar: ProgressBar
var _enemy_men: Label
var _time: Label
var _speed_buttons: Array[Button] = []
var _retreat: Button
var _toast_panel: PanelContainer
var _toast: Label
var _toast_timer: Timer
var _deploy_panel: PanelContainer
var _order_panel: PanelContainer
var _order_title: Label
var _order_status: Label
var _order_command: Label
var _order_buttons: HFlowContainer
var _unit_bar: HFlowContainer
var _cards := {} # BattleUnit -> {card, info, men, morale, stamina, cohesion, state}
var _tags: _TagLayer
var _minimap: BattleMinimap
var _result_overlay: ColorRect
var _result: VBoxContainer
var _refresh_timer := 0.0
var _shown_log := 0


func setup(owner: BattleScreen) -> void:
	screen = owner
	sim = owner.sim
	_build()
	_build_cards()
	on_selection_changed()


func _build() -> void:
	_root = Control.new()
	_root.theme = UiKit.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_tags = _TagLayer.new()
	_tags.hud = self
	_tags.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_tags)

	# Top bar: player strength · title, clock, speed, retreat · enemy strength
	var top := UiKit.panel()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	var bar := UiKit.hbox(16)
	top.add_child(bar)
	var p := _strength(sim.player())
	_player_bar = p.bar
	_player_men = p.men
	bar.add_child(p.box)
	var middle := UiKit.vbox(2)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := UiKit.label("Bătălia de la %s" % sim.location, "Title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(title)
	var controls := UiKit.hbox(6)
	controls.alignment = BoxContainer.ALIGNMENT_CENTER
	_time = UiKit.label("")
	_time.custom_minimum_size.x = 110
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_child(_time)
	for s in [1.0, 2.0, 4.0]:
		var b := UiKit.button("%dx" % int(s), screen.set_speed.bind(s), "SecondaryButton")
		_speed_buttons.append(b)
		controls.add_child(b)
	_retreat = UiKit.button("Retragere", screen.retreat, "SecondaryButton")
	_retreat.add_theme_color_override("font_color", UiKit.BAD)
	controls.add_child(_retreat)
	middle.add_child(controls)
	bar.add_child(middle)
	var e := _strength(sim.enemy())
	_enemy_bar = e.bar
	_enemy_men = e.men
	bar.add_child(e.box)
	_root.add_child(top)

	# Messages (the general fell, ...)
	_toast_panel = UiKit.panel()
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.position.y = 110
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast = UiKit.label("")
	_toast_panel.add_child(_toast)
	_root.add_child(_toast_panel)
	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.timeout.connect(func() -> void: _toast_panel.visible = false)
	add_child(_toast_timer)

	# Deployment panel (left)
	_deploy_panel = UiKit.panel()
	_deploy_panel.position = Vector2(12, 110)
	_deploy_panel.custom_minimum_size.x = 360
	var dbox := UiKit.vbox(8)
	_deploy_panel.add_child(dbox)
	dbox.add_child(UiKit.label("Desfășurare", "Title"))
	dbox.add_child(UiKit.label("Trage unitățile în zona verde. Selectează o unitate și alege-i ordinul inițial " +
		"(altfel așteaptă ordine pe loc). Poți comanda orice unitate oricând; cele din cercul galben al generalului au moral mai bun.\n" +
		"Vezi doar inamicii pe care îi zărește măcar una din unitățile tale: dealurile și pădurile ascund. " +
		"De pe deal, arcașii și praștierii bat mai departe.", "", true))
	dbox.add_child(UiKit.button("Începe bătălia (Enter)", screen.start_battle))
	_root.add_child(_deploy_panel)

	# Minimap (top right)
	_minimap = BattleMinimap.new()
	_minimap.setup(screen)
	_minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_minimap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_minimap.offset_right = -12
	_minimap.offset_left = -12 - _minimap.custom_minimum_size.x
	_minimap.offset_top = 110
	_minimap.offset_bottom = 110 + _minimap.custom_minimum_size.y
	_root.add_child(_minimap)

	# Order panel (right, under the minimap)
	_order_panel = UiKit.panel()
	_order_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_order_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_order_panel.offset_left = -400
	_order_panel.offset_right = -12
	_order_panel.offset_top = 110 + _minimap.custom_minimum_size.y + 10
	var obox := UiKit.vbox(6)
	_order_panel.add_child(obox)
	_order_title = UiKit.label("", "Title")
	obox.add_child(_order_title)
	_order_status = UiKit.label("", "", true)
	obox.add_child(_order_status)
	_order_command = UiKit.label("", "", true)
	_order_command.add_theme_color_override("font_color", UiKit.GOLD)
	obox.add_child(_order_command)
	_order_buttons = HFlowContainer.new()
	_order_buttons.add_theme_constant_override("h_separation", 6)
	_order_buttons.add_theme_constant_override("v_separation", 6)
	obox.add_child(_order_buttons)
	_root.add_child(_order_panel)

	# Unit cards (bottom)
	_unit_bar = HFlowContainer.new()
	_unit_bar.alignment = FlowContainer.ALIGNMENT_CENTER
	_unit_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_unit_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_unit_bar.offset_left = 12
	_unit_bar.offset_right = -12
	_unit_bar.offset_bottom = -30
	_unit_bar.add_theme_constant_override("h_separation", 6)
	_unit_bar.add_theme_constant_override("v_separation", 6)
	_unit_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_unit_bar)

	var help := UiKit.label("Click / trage cu stânga: selectează (Shift adaugă) · click dreapta pe inamic: atacă · pe teren: mergi acolo · trage cu dreapta din unitate: drum · din teren: poziție și orientare · dublu-click / R: fugă · G: general   ·   " +
		"WASD / marginea ecranului / trage cu dreapta fără unitate: cameră · Q/E sau rotița apăsată: rotește · rotiță: zoom · click pe hartă: mută camera   ·   1/2/3: viteză", "Muted")
	help.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	help.offset_top = -26
	help.offset_bottom = -6
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_color_override("font_outline_color", Color.BLACK)
	help.add_theme_constant_override("outline_size", 3)
	_root.add_child(help)

	# Result screen
	_result_overlay = ColorRect.new()
	_result_overlay.color = Color(0, 0, 0, 0.55)
	_result_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_overlay.visible = false
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_overlay.add_child(center)
	var rp := UiKit.panel()
	rp.custom_minimum_size.x = 640
	center.add_child(rp)
	_result = UiKit.vbox(8)
	rp.add_child(_result)
	_root.add_child(_result_overlay)


func _strength(side: BattleSide) -> Dictionary:
	var box := UiKit.vbox(2)
	box.custom_minimum_size.x = 360
	var head := UiKit.hbox(6)
	var sw := UiKit.swatch(side.color, 14)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(sw)
	head.add_child(UiKit.label(side.name + (" — Atacator" if side.is_attacker else " — Apărător")))
	box.add_child(head)
	var bar := _bar(side.color, 12)
	box.add_child(bar)
	var men := UiKit.label("", "Muted")
	box.add_child(men)
	return {"box": box, "bar": bar, "men": men}


static func _bar(color: Color, height: int) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size.y = height
	b.max_value = 100.0
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color8(50, 40, 30)
	bg.set_corner_radius_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(2)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fill)
	return b


# ------------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	if sim == null:
		return
	_tags.queue_redraw()
	_refresh_timer -= delta
	if _refresh_timer > 0.0:
		return
	_refresh_timer = 0.2 # cards and bars don't need 60 updates a second
	_update_top_bar()
	_update_cards()
	_refresh_order_panel()
	_show_new_log_entries()


func _update_top_bar() -> void:
	_set_strength(sim.player(), _player_bar, _player_men)
	_set_strength(sim.enemy(), _enemy_bar, _enemy_men)
	var seconds := floori(sim.time)
	_time.text = "Desfășurare" if screen.phase == BattleScreen.Phase.DEPLOY else "%d:%02d" % [seconds / 60, seconds % 60]
	var speeds := [1.0, 2.0, 4.0]
	for i in _speed_buttons.size():
		_speed_buttons[i].theme_type_variation = "ActiveButton" if is_equal_approx(screen.speed, speeds[i]) else "SecondaryButton"
	_retreat.disabled = screen.phase != BattleScreen.Phase.FIGHT
	_deploy_panel.visible = screen.phase == BattleScreen.Phase.DEPLOY


static func _set_strength(side: BattleSide, bar: ProgressBar, label: Label) -> void:
	var start := maxi(1, side.men_at_start())
	var alive := 0
	for u in side.units:
		if u.is_fighting() and not u.is_general:
			alive += u.men
	bar.value = 100.0 * alive / start
	label.text = "%d oameni în luptă din %d%s" % [alive, side.men_at_start(), "  ·  generalul a căzut" if side.general_died else ""]


# ------------------------------------------------------------------ unit cards

func _build_cards() -> void:
	UiKit.clear(_unit_bar)
	_cards.clear()
	var units: Array[BattleUnit] = sim.player().units.duplicate()
	units.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool:
		if a.is_general != b.is_general:
			return a.is_general
		return a.unit_class < b.unit_class)
	for u in units:
		var card := UiKit.card()
		card.custom_minimum_size.x = 150
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var box := UiKit.vbox(2)
		card.add_child(box)
		var name_label := UiKit.label("General %s" % u.name if u.is_general else u.name)
		name_label.add_theme_color_override("font_color", GENERAL_COLOR if u.is_general else UiKit.TITLE)
		name_label.add_theme_font_size_override("font_size", 13)
		name_label.clip_text = true
		name_label.custom_minimum_size.x = 130
		box.add_child(name_label)
		var info := UiKit.label("", "Muted")
		box.add_child(info)
		var men := _bar(MEN_COLOR, 5)
		var morale := _bar(MORALE_COLOR, 5)
		var stamina := _bar(STAMINA_COLOR, 5)
		var cohesion := _bar(COHESION_COLOR, 5)
		box.add_child(men)
		box.add_child(morale)
		box.add_child(stamina)
		box.add_child(cohesion)
		var state := UiKit.label("", "Muted")
		box.add_child(state)
		var unit := u
		card.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				if (ev as InputEventMouseButton).shift_pressed:
					screen.toggle_selected(unit)
				else:
					screen.select(unit))
		_unit_bar.add_child(card)
		_cards[u] = {"card": card, "info": info, "men": men, "morale": morale, "stamina": stamina, "cohesion": cohesion, "state": state}
	_update_cards()


func _update_cards() -> void:
	for u: BattleUnit in _cards:
		var c: Dictionary = _cards[u]
		(c.info as Label).text = "%d/%d oameni" % [u.men, u.start_men]
		(c.men as ProgressBar).value = 100.0 * u.men / maxi(1, u.start_men)
		(c.morale as ProgressBar).value = clampf(u.morale, 0.0, 100.0)
		(c.stamina as ProgressBar).value = u.stamina
		(c.cohesion as ProgressBar).value = u.cohesion
		(c.state as Label).text = status_text(u) + ("\n" + cohesion_label(u) if u.is_active() else "")
		var card: PanelContainer = c.card
		card.add_theme_stylebox_override("panel", UiKit.card_style(screen.is_selected(u)))
		var out := u.is_fighting() and screen.phase == BattleScreen.Phase.FIGHT and not sim.is_commandable(u)
		card.modulate = Color(1, 1, 1, 0.4) if not u.is_fighting() else Color(1, 1, 1, 0.7) if out else Color.WHITE


static func status_text(u: BattleUnit) -> String:
	match u.status:
		BattleUnit.Status.DEAD: return "Nimicită"
		BattleUnit.Status.FLED: return "A fugit"
		BattleUnit.Status.ROUTING: return "Fuge!"
		BattleUnit.Status.MELEE: return "În luptă"
	return order_name(u.order) + (" · fugă" if u.running else "")


## "Coeziune: Ridicată / Medie / Scăzută", or how a rout will end ("Rupt (scurt)", "Rupt (lung)", "Spulberat").
static func cohesion_label(u: BattleUnit) -> String:
	if u.status == BattleUnit.Status.ROUTING:
		return u.cohesion_text()
	return "Coeziune: %s" % u.cohesion_text()


static func fatigue_text(u: BattleUnit) -> String:
	if u.stamina >= 70.0:
		return "odihnită"
	if u.stamina >= 40.0:
		return "obosită"
	if u.stamina >= BattleSimulation.MIN_STAMINA_TO_RUN:
		return "foarte obosită"
	return "epuizată"


static func order_name(o: BattleUnit.Order) -> String:
	match o:
		BattleUnit.Order.ATTACK: return "Atacă"
		BattleUnit.Order.FLANK: return "Învăluire"
		BattleUnit.Order.SKIRMISH: return "Hărțuiește"
		BattleUnit.Order.HOLD: return "Ține poziția"
		BattleUnit.Order.MOVE_TO: return "Se deplasează"
	return str(o)


# ------------------------------------------------------------------ orders

func on_selection_changed() -> void:
	_refresh_order_panel()
	_update_cards()


func _refresh_order_panel() -> void:
	var u := screen.selected
	var show := u != null and u.side == sim.player() and u.is_active()
	_order_panel.visible = show
	if not show:
		return
	_order_title.text = "General %s" % u.name if u.is_general else u.name
	if screen.selection.size() > 1:
		_order_title.text += "  (+%d unități)" % (screen.selection.size() - 1)
	var cls := "Garda generalului" if u.is_general else UnitDef.class_name_ro(u.unit_class)
	_order_status.text = "%s  ·  %d oameni  ·  moral %d  ·  %s%s\nStamina %d (%s)  ·  Coeziune %d: %s (disciplină %d)" % [
		cls, u.men, roundi(maxf(0.0, u.morale)), status_text(u),
		"  ·  muniție %d" % u.ammo if u.missile_range > 0.0 else "",
		roundi(u.stamina), fatigue_text(u), roundi(u.cohesion), u.cohesion_text(), u.discipline]

	var can := screen.can_command(u)
	if u.is_general:
		_order_command.text = "Click dreapta pe un inamic: atacă-l · pe teren: mergi acolo · trage cu dreapta din unitate: drum · din teren: poziție și orientare. Unitățile din cercul galben au moral mai bun."
	elif screen.phase == BattleScreen.Phase.DEPLOY:
		_order_command.text = "Alege ordinul cu care pornește unitatea în bătălie (altfel așteaptă pe loc). Click dreapta pe teren o mută acolo."
	elif can:
		var morale_note := "În raza generalului: moral mai bun." if u.near_general else \
			("Generalul a căzut." if not sim.player().general_alive() else "Departe de general: fără bonus de moral.")
		_order_command.text = morale_note + " Click dreapta pe inamic = atac · pe teren = mergi acolo · trage cu dreapta din unitate = drum · din teren = poziție și orientare · dublu-click = fugă."
	else:
		_order_command.text = "Unitatea nu mai luptă."

	UiKit.clear(_order_buttons)
	# Pace: walking keeps stamina, running is faster and gives a charge but tires the men.
	for pace in [[false, "Mers"], [true, "Fugă (R)"]]:
		var b := UiKit.button(pace[1], screen.set_running.bind(pace[0]),
			"ActiveButton" if u.running == pace[0] else "")
		b.disabled = not (can and u.is_fighting())
		_order_buttons.add_child(b)
	if u.is_general:
		return
	var brk := Control.new()
	brk.custom_minimum_size = Vector2(400, 0)
	_order_buttons.add_child(brk)
	for o in ORDERS:
		var b := UiKit.button(o[1], screen.give_order.bind(o[0]), "ActiveButton" if u.order == o[0] else "")
		b.disabled = not (can and u.is_fighting())
		_order_buttons.add_child(b)


# ------------------------------------------------------------------ messages and result

func _show_new_log_entries() -> void:
	if sim.log.size() == _shown_log:
		return
	_toast.text = "\n".join(sim.log.slice(_shown_log))
	_shown_log = sim.log.size()
	_toast_panel.visible = true
	_toast_panel.reset_size()
	_toast_panel.position.x = (get_viewport().get_visible_rect().size.x - _toast_panel.size.x) * 0.5
	_toast_timer.start(4.0)


func show_result() -> void:
	_update_top_bar()
	_update_cards()
	_result_overlay.visible = true
	UiKit.clear(_result)

	var won := sim.winner == sim.player()
	var heading := UiKit.label("Retragere" if sim.player_retreated else "Victorie!" if won else "Înfrângere", "Big")
	heading.add_theme_color_override("font_color", UiKit.GOOD if won else UiKit.BAD)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.add_child(heading)

	var sides := UiKit.hbox(12)
	sides.add_child(_result_side(sim.player()))
	var vs := UiKit.label("vs", "Title")
	vs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sides.add_child(vs)
	sides.add_child(_result_side(sim.enemy()))
	_result.add_child(sides)

	if sim.player_retreated:
		_result.add_child(UiKit.label("Ți-ai retras armata: unitățile rămase scapă, cu pierderi suplimentare.", "", true))
	for entry in sim.log:
		_result.add_child(UiKit.label(entry, "", true))

	var buttons := UiKit.hbox()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_child(UiKit.button("Reia bătălia de test (Enter)" if screen.is_test_battle else "Înapoi la campanie (Enter)",
		screen.return_to_campaign))
	_result.add_child(buttons)


func _result_side(side: BattleSide) -> PanelContainer:
	var box := UiKit.card()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UiKit.card_style()
	sb.border_width_top = 4
	sb.border_color = side.color
	box.add_theme_stylebox_override("panel", sb)
	var v := UiKit.vbox(2)
	box.add_child(v)
	var head := UiKit.label(side.name + (" — Atacator" if side.is_attacker else " — Apărător"))
	head.add_theme_color_override("font_color", UiKit.TITLE)
	v.add_child(head)
	var start := side.men_at_start()
	var left := side.men_alive()
	var destroyed := 0
	for u in side.units:
		if not u.is_general and u.status == BattleUnit.Status.DEAD:
			destroyed += 1
	v.add_child(UiKit.label("Pierderi: %d din %d oameni" % [start - left, start]))
	v.add_child(UiKit.label("Unități nimicite: %d" % destroyed))
	v.add_child(UiKit.label("Generalul a căzut" if side.general_died else "Generalul a supraviețuit"))
	return box


## Name tags and bars over every unit the player can see, in screen space so they stay readable at any zoom.
class _TagLayer:
	extends Control
	var hud: BattleHUD

	func _draw() -> void:
		var box := hud.screen.box_rect
		if box.has_area():
			draw_rect(box, Color(BattleView.SELECTION, 0.12))
			draw_rect(box, Color(BattleView.SELECTION, 0.9), false, 1.0)
		var sim := hud.sim
		var screen := hud.screen
		var camera := screen.camera
		var font := get_theme_default_font()
		for u in sim.units:
			if not u.is_active() or not sim.can_see(sim.player(), u):
				continue
			var world := screen.view.ground(u.position, BattleView.sprite_height(u) + 1.5)
			if camera.is_position_behind(world):
				continue
			if camera.global_position.distance_to(world) > 520.0:
				continue
			var p := camera.unproject_position(world)
			var label_text := "General %s" % u.name if u.is_general else u.name
			var size := 12
			var text_w := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			var w := maxf(70.0, text_w + 10.0)
			var top_left := p - Vector2(w * 0.5, 34)
			var border := BattleHUD.GENERAL_COLOR if u.is_general else u.side.color
			var selected := screen.is_selected(u)
			var out := u.side == sim.player() and screen.phase == BattleScreen.Phase.FIGHT and not sim.is_commandable(u)
			var alpha := 0.55 if out else 1.0
			draw_rect(Rect2(top_left, Vector2(w, 30)), Color(0.09, 0.07, 0.05, 0.75 * alpha))
			draw_rect(Rect2(top_left + Vector2(0, 28), Vector2(w, 2)), Color(border, alpha))
			if selected:
				draw_rect(Rect2(top_left, Vector2(w, 30)), BattleView.SELECTION, false, 1.5)
			draw_string(font, top_left + Vector2((w - text_w) * 0.5, 12), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
				Color(UiKit.TITLE, alpha))
			_bar(top_left + Vector2(4, 15), w - 8, float(u.men) / maxi(1, u.start_men), BattleHUD.MEN_COLOR, alpha)
			_bar(top_left + Vector2(4, 19), w - 8, clampf(u.morale, 0.0, 100.0) / 100.0, BattleHUD.MORALE_COLOR, alpha)
			_bar(top_left + Vector2(4, 23), w - 8, u.stamina / 100.0, BattleHUD.STAMINA_COLOR, alpha)

	func _bar(at: Vector2, w: float, fraction: float, color: Color, alpha: float) -> void:
		draw_rect(Rect2(at, Vector2(w, 3)), Color(0.2, 0.16, 0.12, alpha))
		draw_rect(Rect2(at, Vector2(w * clampf(fraction, 0.0, 1.0), 3)), Color(color, alpha))
