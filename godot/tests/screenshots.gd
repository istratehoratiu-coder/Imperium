extends SceneTree
## Dev tool: plays a short scripted session and saves screenshots (needs a display, e.g. xvfb-run).
##   xvfb-run godot --path godot -s res://tests/screenshots.gd -- --out /tmp/shots

var main: Node
var frame := 0
var out_dir := "user://screenshots"
var _waited := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	match frame:
		20: _shot("01_menu")
		21: main._start_campaign(main.database.factions[0])
		45: _shot("02_campaign")
		46:
			var m: CampaignManager = main.manager
			m.select_army(m.state.armies_of(m.state.player)[0])
		60: _shot("03_army_selected")
		61:
			var m: CampaignManager = main.manager
			m.select(m.state.provinces_of(m.state.player)[0])
			main.campaign.hud.open_build_panel()
		67: _shot("04a_build")
		68:
			var m: CampaignManager = main.manager
			var p: ProvinceState = m.state.provinces_of(m.state.player)[0]
			m.try_recruit(p, m.state.recruit_options(p)[0])
			main.campaign.hud.open_recruit_panel()
		75: _shot("04_recruit")
		76:
			# Attack: move the Roman army to Sicily, then into Africa next to Carthage's army.
			var m: CampaignManager = main.manager
			var s := m.state
			var army: ArmyState = s.armies_of(s.player)[0]
			var carthage_army: ArmyState = s.armies_of(s.factions[1])[0]
			army.province = carthage_army.province.neighbors[0]
			if not army.province.is_neighbor_of(carthage_army.province):
				for n in carthage_army.province.neighbors:
					army.province = n
			m.select_army(army)
			m.move_selected_army(carthage_army.province)
		90: _shot("05_battle_prompt")
		91: main.campaign.hud.confirm_modal()
		110: _shot("06_battle_deploy")
		111:
			var b: BattleScreen = main.battle
			b.select(b.sim.player().units[0])
			b.start_battle()
			b.set_speed(4.0)
			for u in b.sim.player().units:
				if not u.is_general:
					b.sim.set_order(u, BattleUnit.Order.ATTACK)
		299:
			var b: BattleScreen = main.battle
			b.camera_distance = 160.0
			b.focus_camera(b.sim.player().units[0].position)
		300: _shot("07_battle_fight")
		301:
			var b: BattleScreen = main.battle
			b.camera_distance = 35.0
			b.camera_yaw = 0.6
			b.focus_camera(b.sim.player().units[0].position)
		320: _shot("08_battle_zoom")
		321:
			var b: BattleScreen = main.battle
			b.camera_distance = 340.0
			b.camera_yaw = 0.0
			b.focus_camera(Vector2.ZERO)
		340: _shot("08b_battle_overview")
		341:
			# Wait (up to ~40 s) for a melee, then look at it up close: the fighting animations.
			var b: BattleScreen = main.battle
			var fight: BattleUnit = null
			for u in b.sim.player().units:
				if u.status == BattleUnit.Status.MELEE:
					fight = u
			if fight == null and _waited < 2400:
				_waited += 1
				frame -= 1
			elif fight != null:
				b.camera_distance = 22.0
				b.camera_yaw = 0.9
				b.focus_camera(fight.position + fight.forward * fight.half_depth())
		350: _shot("08c_melee")
		356: _shot("08d_melee")
		362:
			var b: BattleScreen = main.battle
			while not b.sim.is_over:
				b.sim.tick(0.1)
		380: _shot("09_battle_result")
		381: main.battle.return_to_campaign()
		400: _shot("10_campaign_after_battle")
		401: return true
	return false


func _shot(name: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	var path := out_dir.path_join(name + ".png")
	img.save_png(path)
	print("saved ", path)
