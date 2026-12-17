class_name CampaignHUD
extends CanvasLayer
## Campaign interface: top bar (resources, turn), province panel, build/recruit panel, army panel,
## end-turn button, turn messages and the battle dialogs. Port of the Unity CampaignHUD (UI Toolkit).

enum ActionMode { NONE, BUILD, RECRUIT }
enum ModalKind { NONE, BATTLE_PROMPT, BATTLE_RESULT }

const TOAST_SECONDS := 5.0
const COLUMN_WIDTH := 430.0

var manager: CampaignManager
var action_mode: ActionMode = ActionMode.NONE
var modal_kind: ModalKind = ModalKind.NONE

var _root: Control
var _faction_swatch: ColorRect
var _faction_name: Label
var _gold_value: Label
var _gold_income: Label
var _food_value: Label
var _food_income: Label
var _economy_detail: Label
var _turn_label: Label
var _column: VBoxContainer
var _province_panel: PanelContainer
var _province_swatch: ColorRect
var _province_name: Label
var _province_scroll: ScrollContainer
var _province_content: VBoxContainer
var _action_panel: PanelContainer
var _action_title: Label
var _action_subtitle: Label
var _action_scroll: ScrollContainer
var _action_list: VBoxContainer
var _army_panel: PanelContainer
var _army_swatch: ColorRect
var _army_title: Label
var _army_scroll: ScrollContainer
var _army_content: VBoxContainer
var _selection_hint: PanelContainer
var _toast_panel: PanelContainer
var _toast: Label
var _toast_timer: Timer
var _modal_overlay: ColorRect
var _modal: VBoxContainer

## Units picked for "split" in the selected army. Cleared when another army is selected.
var _split_selection: Array[UnitState] = []
var _split_owner: ArmyState


func setup(m: CampaignManager) -> void:
	manager = m
	_build()
	manager.state_changed.connect(refresh)
	manager.selection_changed.connect(_on_selection_changed)
	manager.turn_ended.connect(_show_turn_toast)
	manager.battle_pending.connect(_show_battle_prompt)
	manager.battle_resolved.connect(_show_battle_result)
	manager.events_happened.connect(func(events: Array[String]) -> void: show_toast("\n".join(events)))
	get_viewport().size_changed.connect(_fit_panels)
	refresh()


func is_modal_open() -> bool:
	return modal_kind != ModalKind.NONE


func open_build_panel() -> void:
	_open_action_panel(ActionMode.BUILD)


func open_recruit_panel() -> void:
	_open_action_panel(ActionMode.RECRUIT)


## Closes the build/recruit panel. Returns false if it was already closed.
func try_close_action_panel() -> bool:
	if action_mode == ActionMode.NONE:
		return false
	_close_action_panel()
	return true


# ------------------------------------------------------------------ layout

func _build() -> void:
	_root = Control.new()
	_root.name = "HUD"
	_root.theme = UiKit.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Top bar: faction, resources, turn
	var top := UiKit.panel()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 52
	var bar := UiKit.hbox(10)
	top.add_child(bar)
	_faction_swatch = UiKit.swatch(Color.WHITE, 22)
	_faction_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(_faction_swatch)
	_faction_name = UiKit.label("", "Title")
	bar.add_child(_faction_name)
	bar.add_child(_resource_icon(UiKit.GOLD))
	bar.add_child(UiKit.label("Aur", "Muted"))
	_gold_value = UiKit.label("0")
	_gold_value.add_theme_font_size_override("font_size", 18)
	bar.add_child(_gold_value)
	_gold_income = UiKit.label("")
	bar.add_child(_gold_income)
	bar.add_child(_resource_icon(Color(0.55, 0.75, 0.3)))
	bar.add_child(UiKit.label("Hrană", "Muted"))
	_food_value = UiKit.label("0")
	_food_value.add_theme_font_size_override("font_size", 18)
	bar.add_child(_food_value)
	_food_income = UiKit.label("")
	bar.add_child(_food_income)
	_economy_detail = UiKit.label("", "Muted")
	bar.add_child(_economy_detail)
	bar.add_child(UiKit.spacer())
	_turn_label = UiKit.label("", "Title")
	_turn_label.add_theme_font_size_override("font_size", 18)
	bar.add_child(_turn_label)
	_root.add_child(top)

	# Left column: province details, build/recruit list, army
	_column = UiKit.vbox(8)
	_column.position = Vector2(12, 64)
	_column.custom_minimum_size.x = COLUMN_WIDTH
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_column)

	var p := _make_panel(true)
	_province_panel = p.panel
	_province_swatch = p.swatch
	_province_name = p.title
	_province_scroll = p.scroll
	_province_content = p.content

	var a := _make_panel(false, _close_action_panel)
	_action_panel = a.panel
	_action_title = a.title
	_action_scroll = a.scroll
	_action_list = a.content
	_action_subtitle = UiKit.label("", "Muted", true)
	(a.box as VBoxContainer).add_child(_action_subtitle)
	(a.box as VBoxContainer).move_child(_action_subtitle, 1)

	var ar := _make_panel(true, func() -> void: manager.select_army(null))
	_army_panel = ar.panel
	_army_swatch = ar.swatch
	_army_title = ar.title
	_army_scroll = ar.scroll
	_army_content = ar.content

	_selection_hint = UiKit.panel()
	_selection_hint.add_child(UiKit.label("Click pe o provincie pentru detalii"))
	_column.add_child(_selection_hint)

	# Toast (turn report, conquests)
	_toast_panel = UiKit.panel()
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.position.y = 70
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	_toast = UiKit.label("")
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_panel.add_child(_toast)
	_root.add_child(_toast_panel)
	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.timeout.connect(func() -> void: _toast_panel.visible = false)
	add_child(_toast_timer)

	# End turn
	var end_turn := UiKit.button("Sfârșit de tură", manager.end_turn)
	end_turn.add_theme_font_size_override("font_size", 20)
	end_turn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	end_turn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	end_turn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	end_turn.offset_left = -220
	end_turn.offset_top = -100
	end_turn.offset_right = -16
	end_turn.offset_bottom = -44
	_root.add_child(end_turn)

	var help := UiKit.label("Click pe armată: selectează · click pe provincie evidențiată: mută / atacă   ·   WASD: cameră   ·   " +
		"Click dreapta + trage: mută harta   ·   Rotiță: zoom   ·   F: centrează   ·   B / R: construiește / recrutează   ·   " +
		"Esc: înapoi   ·   Enter: sfârșit de tură", "Muted")
	help.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	help.offset_top = -28
	help.offset_bottom = -6
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_color_override("font_outline_color", Color.BLACK)
	help.add_theme_constant_override("outline_size", 3)
	_root.add_child(help)

	# Battle dialog: blocks the map while open
	_modal_overlay = ColorRect.new()
	_modal_overlay.color = Color(0, 0, 0, 0.55)
	_modal_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_overlay.visible = false
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_overlay.add_child(center)
	var modal_panel := UiKit.panel()
	modal_panel.custom_minimum_size.x = 640
	center.add_child(modal_panel)
	_modal = UiKit.vbox(8)
	modal_panel.add_child(_modal)
	_root.add_child(_modal_overlay)


func _make_panel(with_swatch: bool, on_close: Callable = Callable()) -> Dictionary:
	var panel := UiKit.panel()
	panel.custom_minimum_size.x = COLUMN_WIDTH
	var box := UiKit.vbox(6)
	panel.add_child(box)
	var header := UiKit.hbox(8)
	var swatch: ColorRect = null
	if with_swatch:
		swatch = UiKit.swatch(Color.WHITE)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		header.add_child(swatch)
	var title := UiKit.label("", "Title")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(title)
	if on_close.is_valid():
		header.add_child(UiKit.button("X", on_close, "SecondaryButton"))
	box.add_child(header)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var content := UiKit.vbox(3)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	box.add_child(scroll)
	_column.add_child(panel)
	return {"panel": panel, "box": box, "swatch": swatch, "title": title, "scroll": scroll, "content": content}


func _resource_icon(color: Color) -> ColorRect:
	var icon := UiKit.swatch(color, 14)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return icon


## Scroll areas take their content's height, but together never more than the screen allows.
func _fit_panels() -> void:
	var scrolls: Array[ScrollContainer] = []
	for pair in [[_province_panel, _province_scroll], [_action_panel, _action_scroll], [_army_panel, _army_scroll]]:
		(pair[1] as ScrollContainer).custom_minimum_size.y = 0
		if (pair[0] as Control).visible:
			scrolls.append(pair[1])
	if scrolls.is_empty():
		return
	var available := get_viewport().get_visible_rect().size.y - _column.position.y - 130.0
	available -= scrolls.size() * 80.0 # headers and padding
	var each := maxf(80.0, available / scrolls.size())
	for s in scrolls:
		var content: Control = s.get_child(0)
		s.custom_minimum_size.y = minf(content.get_combined_minimum_size().y, each)
	_column.reset_size()


# ------------------------------------------------------------------ refresh

func _on_selection_changed() -> void:
	if not manager.is_player_province(manager.selected) or manager.selected_army != null:
		action_mode = ActionMode.NONE
	refresh()


func refresh() -> void:
	_refresh_top_bar()
	_refresh_province_panel(manager.selected)
	_refresh_action_panel(manager.selected)
	_refresh_army_panel()
	_fit_panels.call_deferred()


func _refresh_top_bar() -> void:
	var state := manager.state
	var player := state.player
	_faction_swatch.color = player.color()
	_faction_name.text = player.name()
	_gold_value.text = UiKit.n0(player.gold)
	_food_value.text = UiKit.n0(player.food)
	_set_income(_gold_income, state.net_gold(player))
	_set_income(_food_income, state.net_food(player))
	_economy_detail.text = "Venit %s − întreținere %s aur   ·   Producție %d − consum %d hrană" % [
		UiKit.n0(state.gold_income(player)), UiKit.n0(state.gold_upkeep(player)),
		state.food_income(player), state.food_upkeep(player)]
	_turn_label.text = "Tura %d  ·  %s" % [state.turn, state.format_year(state.turn)]


static func _set_income(label: Label, value: int) -> void:
	label.text = "(+%s)" % UiKit.n0(value) if value >= 0 else "(%s)" % UiKit.n0(value)
	label.add_theme_color_override("font_color", UiKit.BAD if value < 0 else UiKit.GOOD)


# ------------------------------------------------------------------ province panel

func _refresh_province_panel(p: ProvinceState) -> void:
	var has := p != null
	_province_panel.visible = has
	_selection_hint.visible = not has
	if not has:
		return

	var state := manager.state
	var def := p.definition
	var mine := manager.is_player_province(p)
	_province_swatch.color = CampaignState.owner_color(p.owner)
	_province_name.text = p.name()

	var c := _province_content
	UiKit.clear(c)
	c.add_child(UiKit.label("Așezare: %s%s" % [def.settlement_name, " (capitală)" if def.is_capital else ""]))
	c.add_child(UiKit.label("Stăpân: %s" % CampaignState.owner_name(p.owner)))
	var yields := UiKit.hbox(6)
	yields.add_child(_resource_icon(UiKit.GOLD))
	yields.add_child(UiKit.label("+%d aur" % p.gold_per_turn()))
	yields.add_child(_resource_icon(Color(0.55, 0.75, 0.3)))
	yields.add_child(UiKit.label("+%d hrană" % p.food_per_turn()))
	c.add_child(yields)

	# Buildings
	c.add_child(UiKit.label("Clădiri (%d/%d)" % [p.buildings.size(), p.building_slots()], "Section"))
	if p.buildings.is_empty():
		c.add_child(UiKit.label("— niciuna —", "Muted"))
	for b in p.buildings:
		var brow := UiKit.hbox(8)
		brow.add_child(UiIcons.framed(UiIcons.building(b), 28))
		var bl := UiKit.label("%s%s" % [b.display_name, _describe_effects(b)], "", true)
		bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		brow.add_child(bl)
		c.add_child(brow)

	if p.under_construction != null:
		var row := UiKit.hbox()
		var site := UiIcons.framed(UiIcons.building(p.under_construction), 28)
		site.modulate = Color(1, 1, 1, 0.6)
		row.add_child(site)
		var l := UiKit.label("În construcție: %s — %s" % [p.under_construction.display_name, _turns(p.construction_turns_left)], "", true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		if mine:
			row.add_child(UiKit.button("Anulează", func() -> void: manager.cancel_construction(p), "SecondaryButton"))
		c.add_child(row)

	# Recruitment queue
	if mine and not p.recruit_queue.is_empty():
		c.add_child(UiKit.label("Recrutare tura asta (%d/%d)" % [p.recruit_queue.size(), p.recruit_slots()], "Section"))
		for i in p.recruit_queue.size():
			var index := i
			var row := UiKit.hbox()
			row.add_child(UiIcons.framed(UiIcons.unit(p.recruit_queue[i], p.owner), 28, CampaignState.owner_color(p.owner)))
			var l := UiKit.label(p.recruit_queue[i].display_name)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(l)
			row.add_child(UiKit.button("Anulează", func() -> void: manager.cancel_recruit(p, index), "SecondaryButton"))
			c.add_child(row)

	# Player actions
	if mine:
		var buttons := UiKit.hbox()
		buttons.add_child(UiKit.button("Construiește (B)", open_build_panel))
		buttons.add_child(UiKit.button("Recrutează (R)", open_recruit_panel))
		c.add_child(buttons)

	# Armies: clickable rows select the army (same as clicking its figure on the map).
	var armies := state.armies_in(p)
	if not armies.is_empty():
		c.add_child(UiKit.label("Armate", "Section"))
		for army in armies:
			var stats := "%d/%d unități, %d oameni" % [army.units.size(), ArmyState.MAX_UNITS, army.total_men()]
			if manager.is_player_army(army):
				stats += ", mișcare %d/%d" % [army.movement_points, ArmyState.MAX_MOVEMENT]
			var row := _clickable_row(army == manager.selected_army, func() -> void: manager.select_army(army))
			var inner := UiKit.hbox(8)
			var sw := UiKit.swatch(CampaignState.owner_color(army.owner), 10)
			sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			inner.add_child(sw)
			var lines := UiKit.vbox(0)
			lines.add_child(UiKit.label(army.general_name))
			lines.add_child(UiKit.label(stats, "Muted"))
			inner.add_child(lines)
			row.add_child(inner)
			c.add_child(row)
		c.add_child(UiKit.label("Click pe o armată pentru detalii și ordine.", "Muted"))

	c.add_child(UiKit.label("Vecini", "Section"))
	var names: Array[String] = []
	for n in p.neighbors:
		names.append(n.name())
	c.add_child(UiKit.label(", ".join(names), "", true))


# ------------------------------------------------------------------ build / recruit panel

func _open_action_panel(mode: ActionMode) -> void:
	if not manager.is_player_province(manager.selected):
		return
	if manager.selected_army != null:
		manager.select_army(null)
	action_mode = mode
	_action_scroll.scroll_vertical = 0
	_refresh_action_panel(manager.selected)
	_fit_panels.call_deferred()


func _close_action_panel() -> void:
	action_mode = ActionMode.NONE
	_refresh_action_panel(manager.selected)
	_fit_panels.call_deferred()


func _refresh_action_panel(p: ProvinceState) -> void:
	var show := action_mode != ActionMode.NONE and manager.is_player_province(p)
	_action_panel.visible = show
	if not show:
		return
	var state := manager.state
	UiKit.clear(_action_list)

	if action_mode == ActionMode.BUILD:
		_action_title.text = "Construiește în %s" % p.name()
		_action_subtitle.text = "Sloturi: %d/%d  ·  Upgrade-urile înlocuiesc clădirea de bază și nu ocupă slot nou." % [
			p.buildings.size(), p.building_slots()]
		var options := state.build_options(p)
		if options.is_empty():
			_action_list.add_child(UiKit.label("Toate clădirile disponibile sunt deja construite.", "Muted"))
		for b in options:
			var stats := "%s%s" % [_turns(b.build_turns), _describe_effects(b)]
			if b.requires != null:
				stats += "  ·  înlocuiește %s" % b.requires.display_name
			_action_list.add_child(_make_card(UiIcons.framed(UiIcons.building(b), 64), b.display_name,
				"%s aur" % UiKit.n0(b.cost), b.description, stats, "Construiește", state.can_build(p, b), func() -> void: manager.try_build(p, b)))
	else:
		_action_title.text = "Recrutează în %s" % p.name()
		_action_subtitle.text = "Sloturi tura asta: %d/%d  ·  Unitățile apar la sfârșitul turei." % [
			p.recruit_queue.size(), p.recruit_slots()]
		for u in state.recruit_options(p):
			var stats := "%s  ·  %d oameni  ·  Atac %d  ·  Apărare %d  ·  Moral %d" % [
				UnitDef.class_name_ro(u.unit_class), u.men, u.attack, u.defense, u.morale]
			if u.is_ranged():
				stats += "  ·  Rază %d" % roundi(u.missile_range)
			stats += "\nÎntreținere %d aur / tură" % u.upkeep_per_turn
			_action_list.add_child(_make_card(UiIcons.framed(UiIcons.unit(u, p.owner), 64, CampaignState.owner_color(p.owner)),
				u.display_name, "%s aur" % UiKit.n0(u.recruit_cost), u.description, stats, "Recrutează", state.can_recruit(p, u), func() -> void: manager.try_recruit(p, u)))


func _make_card(icon: Control, title: String, cost: String, description: String, stats: String, action_text: String,
		blocked_reason: String, on_click: Callable) -> PanelContainer:
	var card := UiKit.card()
	if blocked_reason != "":
		card.modulate = Color(1, 1, 1, 0.7)
	var row := UiKit.hbox(10)
	card.add_child(row)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)
	var box := UiKit.vbox(2)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(box)
	var header := UiKit.hbox()
	var t := UiKit.label(title)
	t.add_theme_font_size_override("font_size", 17)
	t.add_theme_color_override("font_color", UiKit.TITLE)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(t)
	var c := UiKit.label(cost)
	c.add_theme_color_override("font_color", UiKit.GOLD)
	header.add_child(c)
	box.add_child(header)
	if description != "":
		box.add_child(UiKit.label(description, "Muted", true))
	box.add_child(UiKit.label(stats, "", true))
	var footer := UiKit.hbox()
	footer.alignment = BoxContainer.ALIGNMENT_END
	if blocked_reason != "":
		footer.add_child(UiKit.label(blocked_reason, "Bad"))
	else:
		footer.add_child(UiKit.button(action_text, on_click))
	box.add_child(footer)
	return card


# ------------------------------------------------------------------ army panel

func _refresh_army_panel() -> void:
	var army := manager.selected_army
	_army_panel.visible = army != null
	if army == null:
		return
	if _split_owner != army:
		_split_selection.clear()
		_split_owner = army
	_split_selection.assign(_split_selection.filter(func(u: UnitState) -> bool: return army.units.has(u)))

	var state := manager.state
	var mine := manager.is_player_army(army)
	_army_swatch.color = CampaignState.owner_color(army.owner)
	_army_title.text = army.general_name

	var c := _army_content
	UiKit.clear(c)
	c.add_child(UiKit.label("%s  ·  în %s" % [CampaignState.owner_name(army.owner), army.province.name()]))
	c.add_child(UiKit.label("%d/%d unități  ·  %d oameni  ·  putere ~%s" % [
		army.units.size(), ArmyState.MAX_UNITS, army.total_men(), UiKit.n0(BattleResolver.army_power(army))]))
	if mine:
		c.add_child(UiKit.label("Mișcare: %d/%d" % [army.movement_points, ArmyState.MAX_MOVEMENT]))
		c.add_child(UiKit.label("Întreținere: %d aur, %d hrană / tură" % [
			army.gold_upkeep(), army.units.size() * state.database.food_upkeep_per_unit]))
		var hint := UiKit.label("Click pe o provincie vecină evidențiată: verde = mutare, portocaliu = cucerire (oprește armata), roșu = atac."
			if army.movement_points > 0 else "Armata nu se mai poate mișca tura asta.", "", true)
		hint.add_theme_color_override("font_color", UiKit.GOLD)
		c.add_child(hint)

	c.add_child(UiKit.label("Unități (click pentru a le alege la separare)" if mine else "Unități", "Section"))
	for unit in army.units:
		var row_box := UiKit.hbox()
		row_box.add_child(UiIcons.framed(UiIcons.unit(unit.definition, army.owner), 28, CampaignState.owner_color(army.owner)))
		var n := UiKit.label(unit.definition.display_name)
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_box.add_child(n)
		row_box.add_child(UiKit.label(UnitDef.class_name_ro(unit.definition.unit_class), "Muted"))
		row_box.add_child(UiKit.label("%d/%d" % [unit.men, unit.max_men()]))
		for ch in row_box.get_children():
			(ch as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if mine:
			var u := unit
			var row := _clickable_row(_split_selection.has(u), func() -> void:
				if _split_selection.has(u):
					_split_selection.erase(u)
				else:
					_split_selection.append(u)
				_refresh_army_panel())
			row.add_child(row_box)
			c.add_child(row)
		else:
			c.add_child(row_box)

	if not mine:
		return

	var picked := _split_selection.size()
	if picked > 0 and picked < army.units.size():
		c.add_child(UiKit.button("Separă %d unități într-o armată nouă" % picked, func() -> void:
			var created := manager.split_army(army, _split_selection.duplicate())
			_split_selection.clear()
			if created != null:
				manager.select_army(created))
		)
	elif army.units.size() > 1:
		c.add_child(UiKit.label("Alege unități (nu pe toate) ca să le separi într-o armată nouă.", "Muted", true))

	for other in state.armies_in(army.province):
		if other != army and other.owner == army.owner:
			var o := other
			c.add_child(UiKit.button("Adu aici unitățile lui %s" % o.general_name,
				func() -> void: manager.merge_armies(army, o), "SecondaryButton"))


## A card-like row that reacts to clicks.
func _clickable_row(selected: bool, on_click: Callable) -> PanelContainer:
	var row := UiKit.card(selected)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			on_click.call())
	return row


# ------------------------------------------------------------------ battle dialogs

## Enter: fight the battle on the field (prompt), or close the result.
func confirm_modal() -> void:
	if modal_kind == ModalKind.BATTLE_PROMPT:
		_hide_modal()
		manager.fight_pending_battle() # the result dialog follows when the battle ends
	else:
		_hide_modal()


## Q: resolve the battle instantly from the two strengths.
func quick_resolve_modal() -> void:
	if modal_kind == ModalKind.BATTLE_PROMPT:
		manager.resolve_pending_battle()


## Esc: cancel the attack, or close the result.
func cancel_modal() -> void:
	if modal_kind == ModalKind.BATTLE_PROMPT:
		manager.cancel_pending_battle()
	_hide_modal()


func _hide_modal() -> void:
	modal_kind = ModalKind.NONE
	_modal_overlay.visible = false
	UiKit.clear(_modal)


func _open_modal(kind: ModalKind) -> void:
	modal_kind = kind
	UiKit.clear(_modal)
	_modal_overlay.visible = true


func _show_battle_prompt(s: BattleResolver.Setup) -> void:
	_open_modal(ModalKind.BATTLE_PROMPT)
	_modal.add_child(_centered(UiKit.label("Bătălia de la %s" % s.province.name(), "Title")))
	var sides := UiKit.hbox(12)
	sides.add_child(_make_side(s.attacker.owner, "Atacator", [
		"General: %s" % s.attacker.general_name,
		"%d unități · %d oameni" % [s.attacker.units.size(), s.attacker.total_men()],
		"Putere: %s" % UiKit.n0(s.attacker_power)]))
	sides.add_child(_vs())
	var names: Array[String] = []
	var units := 0
	var men := 0
	for d in s.defenders:
		names.append(d.general_name)
		units += d.units.size()
		men += d.total_men()
	sides.add_child(_make_side(s.defender_faction(), "Apărător", [
		"General: %s" % ", ".join(names),
		"%d unități · %d oameni" % [units, men],
		"Putere: %s%s" % [UiKit.n0(s.defender_power), "  (+10% pe teritoriul propriu)" if s.defender_home_bonus else ""]]))
	_modal.add_child(sides)
	var odds := UiKit.label("Șanse estimate: %s (%d%%)" % [_describe_odds(s.attacker_chance()), roundi(s.attacker_chance() * 100.0)])
	odds.add_theme_color_override("font_color", UiKit.GOLD)
	_modal.add_child(_centered(odds))
	var buttons := UiKit.hbox()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_child(UiKit.button("Luptă (Enter)", confirm_modal))
	buttons.add_child(UiKit.button("Rezolvă rapid (Q)", quick_resolve_modal, "SecondaryButton"))
	buttons.add_child(UiKit.button("Anulează (Esc)", cancel_modal, "SecondaryButton"))
	_modal.add_child(buttons)


static func _describe_odds(chance: float) -> String:
	if chance >= 0.65:
		return "Foarte favorabile"
	if chance >= 0.55:
		return "Favorabile"
	if chance >= 0.45:
		return "Echilibrate"
	if chance >= 0.35:
		return "Nefavorabile"
	return "Foarte nefavorabile"


func _show_battle_result(r: BattleResolver.Result) -> void:
	_open_modal(ModalKind.BATTLE_RESULT)
	var s := r.setup
	var player := manager.state.player
	var player_attacked := s.attacker.owner == player
	var player_won := r.attacker_won if player_attacked else not r.attacker_won

	var title := UiKit.label("Victorie!" if player_won else "Înfrângere", "Big")
	title.add_theme_color_override("font_color", UiKit.GOOD if player_won else UiKit.BAD)
	_modal.add_child(_centered(title))
	var sides := UiKit.hbox(12)
	sides.add_child(_make_side(s.attacker.owner, "Atacator", [
		"Pierderi: %d din %d oameni" % [r.attacker_men_lost, r.attacker_men_before],
		"Armata a fost nimicită" if r.attacker_destroyed else "Rămași: %d" % (r.attacker_men_before - r.attacker_men_lost)]))
	sides.add_child(_vs())
	sides.add_child(_make_side(s.defender_faction(), "Apărător", [
		"Pierderi: %d din %d oameni" % [r.defender_men_lost, r.defender_men_before],
		"Rămași: %d" % (r.defender_men_before - r.defender_men_lost)]))
	_modal.add_child(sides)
	for e in r.events:
		_modal.add_child(UiKit.label(e, "", true))
	var buttons := UiKit.hbox()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_child(UiKit.button("Continuă (Enter)", _hide_modal))
	_modal.add_child(buttons)


static func _make_side(faction: FactionState, role: String, lines: Array) -> PanelContainer:
	var side := UiKit.card()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UiKit.card_style()
	sb.border_width_top = 4
	sb.border_color = CampaignState.owner_color(faction)
	side.add_theme_stylebox_override("panel", sb)
	var box := UiKit.vbox(2)
	side.add_child(box)
	var head := UiKit.label("%s — %s" % [CampaignState.owner_name(faction), role])
	head.add_theme_color_override("font_color", UiKit.TITLE)
	box.add_child(head)
	for l in lines:
		box.add_child(UiKit.label(str(l), "", true))
	return side


static func _vs() -> Label:
	var l := UiKit.label("vs", "Title")
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


static func _centered(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return c


# ------------------------------------------------------------------ toast

func _show_turn_toast(report: CampaignState.TurnReport) -> void:
	var text := "Tura %d · %s:  %s aur,  %s hrană" % [report.new_turn, manager.state.format_year(report.new_turn),
		_signed(report.player_gold_gained), _signed(report.player_food_gained)]
	for e in report.player_events:
		text += "\n" + e
	show_toast(text)


func show_toast(text: String) -> void:
	_toast.text = text
	_toast_panel.visible = true
	_toast_panel.reset_size()
	_toast_panel.position.x = (get_viewport().get_visible_rect().size.x - _toast_panel.size.x) * 0.5
	_toast_timer.start(TOAST_SECONDS)


# ------------------------------------------------------------------ helpers

static func _signed(v: int) -> String:
	return "+%s" % UiKit.n0(v) if v >= 0 else UiKit.n0(v)


static func _turns(n: int) -> String:
	return "1 tură" if n == 1 else "%d ture" % n


static func _describe_effects(b: BuildingDef) -> String:
	var parts: Array[String] = []
	if b.gold_per_turn != 0:
		parts.append("+%d aur" % b.gold_per_turn)
	if b.food_per_turn != 0:
		parts.append("+%d hrană" % b.food_per_turn)
	if b.recruit_slots != 0:
		parts.append("+%d slot recrutare" % b.recruit_slots)
	return "  (%s)" % ", ".join(parts) if not parts.is_empty() else ""
