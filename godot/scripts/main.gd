extends Node
## Entry point: faction choice, then the campaign. Opens the battle screen when the player chooses to
## fight, and hands the outcome back to the campaign (port of the Unity BattleLauncher scene switching).

var database: GameDatabase
var raster: MapRasterData
var manager: CampaignManager
var campaign: CampaignScreen
var battle: BattleScreen
var _menu: CanvasLayer


func _ready() -> void:
	database = DefaultData.create()
	raster = DefaultData.load_raster()
	if raster == null:
		push_error("[Imperium] Map raster missing. Run: godot --headless --path godot -s res://scripts/tools/build_map.gd")
		return
	var args := OS.get_cmdline_user_args()
	# Play in fullscreen (F11 or Alt+Enter toggles); not when a dev script drives the game or --windowed is given.
	if DisplayServer.get_name() != "headless" and get_tree().get_script() == null and not args.has("--windowed"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	if args.has("--battle-test"):
		_start_test_battle()
	elif args.has("--quick-start"):
		_start_campaign(database.factions[0])
	else:
		_show_menu()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo \
			and (key.keycode == KEY_F11 or (key.keycode == KEY_ENTER and key.alt_pressed)):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ start menu

func _show_menu() -> void:
	_menu = CanvasLayer.new()
	add_child(_menu)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.07, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.theme = UiKit.theme()
	_menu.add_child(center)
	var panel := UiKit.panel()
	panel.custom_minimum_size.x = 720
	center.add_child(panel)
	var box := UiKit.vbox(10)
	panel.add_child(box)
	var title := UiKit.label("IMPERIUM", "Big")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := UiKit.label("%d î.Hr. — Alege facțiunea pe care o conduci" % database.start_year_bc, "Muted")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	for f in database.factions:
		var row := UiKit.hbox(10)
		var sw := UiKit.swatch(f.color, 22)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(sw)
		var b := UiKit.button(f.display_name, _start_campaign.bind(f))
		b.custom_minimum_size.x = 220
		row.add_child(b)
		row.add_child(UiKit.label(f.description, "Muted"))
		box.add_child(row)
	var test := UiKit.button("Bătălie de test (Roma vs Cartagina)", _start_test_battle, "SecondaryButton")
	box.add_child(test)


func _start_campaign(faction: FactionDef) -> void:
	if _menu != null:
		_menu.queue_free()
		_menu = null
	manager = CampaignManager.new()
	manager.name = "CampaignManager"
	add_child(manager)
	manager.setup(database, faction)
	manager.field_battle_requested.connect(_open_battle)
	campaign = CampaignScreen.new()
	campaign.name = "Campaign"
	add_child(campaign)
	campaign.setup(manager, raster)


# ------------------------------------------------------------------ battles

func _open_battle(request: BattleTypes.Request) -> void:
	campaign.set_active(false)
	battle = BattleScreen.new()
	battle.name = "Battle"
	add_child(battle)
	battle.setup(request, false)
	battle.finished.connect(_on_battle_finished)


func _on_battle_finished(outcome: BattleTypes.Outcome) -> void:
	battle.queue_free()
	battle = null
	if campaign == null: # test battle from the menu
		get_tree().reload_current_scene()
		return
	campaign.set_active(true)
	manager.apply_field_battle_outcome(outcome)


## Rome vs Carthage with their full rosters (what the Unity Battle scene did when played on its own).
func _start_test_battle() -> void:
	if _menu != null:
		_menu.queue_free()
		_menu = null
	var a := database.factions[0]
	var b := database.factions[1]
	var request := BattleTypes.Request.new()
	request.location = "Câmpul de test"
	request.attacker = _test_side(a, true)
	request.defender = _test_side(b, false)
	request.defender_home_bonus = true
	battle = BattleScreen.new()
	add_child(battle)
	battle.setup(request, true)
	battle.finished.connect(_on_battle_finished)


func _test_side(f: FactionDef, player: bool) -> BattleTypes.SideRequest:
	var r := BattleTypes.SideRequest.new()
	r.faction = FactionState.new(f, player)
	r.general_name = f.general_names[0] if not f.general_names.is_empty() else "General"
	r.is_player = player
	for u in f.roster + f.starting_army:
		r.units.append(UnitState.new(u))
	return r
