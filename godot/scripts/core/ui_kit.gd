class_name UiKit
extends RefCounted
## Shared look for every screen (dark bronze panels, parchment text, gold accents) and small helpers to
## build Control trees in code, like the Unity UI Toolkit HUDs did with their UXML/USS.

const PANEL_BG := Color8(24, 19, 14, 240)
const PANEL_BORDER := Color8(138, 109, 59)
const TEXT := Color8(222, 208, 172)
const TITLE := Color8(243, 233, 210)
const GOLD := Color8(217, 164, 65)
const MUTED := Color8(160, 148, 120)
const BAD := Color8(220, 95, 70)
const GOOD := Color8(130, 200, 110)
const BUTTON := Color8(120, 82, 34)
const BUTTON_HOVER := Color8(150, 104, 44)
const BUTTON_SECONDARY := Color8(60, 48, 34)

static var _theme: Theme


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = 15
	t.set_color("font_color", "Label", TEXT)
	t.set_constant("outline_size", "Label", 0)

	t.set_stylebox("panel", "PanelContainer", panel_style())
	t.set_stylebox("panel", "Panel", panel_style())

	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var col := BUTTON
		match state:
			"hover": col = BUTTON_HOVER
			"pressed": col = BUTTON.darkened(0.2)
			"disabled": col = BUTTON_SECONDARY.darkened(0.2)
		var sb := _box(col, GOLD.darkened(0.3) if state != "disabled" else Color(0.3, 0.25, 0.2), 4, 1)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		if state == "focus":
			sb.draw_center = false
			sb.border_color = Color(0, 0, 0, 0)
		t.set_stylebox(state, "Button", sb)
	t.set_color("font_color", "Button", TITLE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", TITLE)
	t.set_color("font_disabled_color", "Button", MUTED)

	# Secondary button variation
	t.set_type_variation("SecondaryButton", "Button")
	for state in ["normal", "hover", "pressed"]:
		var col := BUTTON_SECONDARY if state == "normal" else BUTTON_SECONDARY.lightened(0.15)
		var sb := _box(col, PANEL_BORDER.darkened(0.2), 4, 1)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		t.set_stylebox(state, "SecondaryButton", sb)

	# Active (toggled) order button
	t.set_type_variation("ActiveButton", "Button")
	var active := _box(GOLD.darkened(0.15), TITLE, 4, 2)
	active.content_margin_left = 12
	active.content_margin_right = 12
	active.content_margin_top = 6
	active.content_margin_bottom = 6
	for state in ["normal", "hover", "pressed"]:
		t.set_stylebox(state, "ActiveButton", active)
	t.set_color("font_color", "ActiveButton", Color(0.1, 0.07, 0.04))
	t.set_color("font_hover_color", "ActiveButton", Color(0.1, 0.07, 0.04))

	t.set_type_variation("Title", "Label")
	t.set_color("font_color", "Title", TITLE)
	t.set_font_size("font_size", "Title", 22)
	t.set_type_variation("Section", "Label")
	t.set_color("font_color", "Section", GOLD)
	t.set_font_size("font_size", "Section", 13)
	t.set_type_variation("Muted", "Label")
	t.set_color("font_color", "Muted", MUTED)
	t.set_font_size("font_size", "Muted", 13)
	t.set_type_variation("Bad", "Label")
	t.set_color("font_color", "Bad", BAD)
	t.set_font_size("font_size", "Bad", 13)
	t.set_type_variation("Big", "Label")
	t.set_color("font_color", "Big", TITLE)
	t.set_font_size("font_size", "Big", 34)

	t.set_stylebox("panel", "TooltipPanel", panel_style())
	t.set_color("font_color", "TooltipLabel", TEXT)
	_theme = t
	return t


static func panel_style() -> StyleBoxFlat:
	var sb := _box(PANEL_BG, PANEL_BORDER, 6, 1)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


static func card_style(highlight := false) -> StyleBoxFlat:
	var sb := _box(Color8(40, 32, 24, 230) if not highlight else Color8(70, 56, 30, 240),
		PANEL_BORDER.darkened(0.3) if not highlight else GOLD, 4, 1)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


static func _box(bg: Color, border: Color, radius: int, width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb


# ------------------------------------------------------------------ builders

static func label(text: String, variation := "", wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if variation != "":
		l.theme_type_variation = variation
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 80
	return l


static func button(text: String, on_pressed: Callable, variation := "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(on_pressed)
	return b


static func swatch(color: Color, size := 16) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(size, size)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func hbox(separation := 8) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", separation)
	return b


static func vbox(separation := 4) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", separation)
	return b


static func panel() -> PanelContainer:
	return PanelContainer.new()


static func card(highlight := false) -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", card_style(highlight))
	return c


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


## Thousands separator, like C#'s N0 format ("12,345").
static func n0(value: float) -> String:
	var v := roundi(value)
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out
