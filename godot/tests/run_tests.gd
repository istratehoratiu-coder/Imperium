extends SceneTree
## Headless rule tests for the campaign and battle logic.
##   godot --headless --path godot -s res://tests/run_tests.gd
## Exits with code 1 if any check fails.

var _failed := 0
var _passed := 0


func _initialize() -> void:
	_test_data()
	_test_economy_and_turns()
	_test_construction()
	_test_recruitment()
	_test_movement_and_conquest()
	_test_merge_split()
	_test_quick_battle()
	_test_field_battle()
	_test_terrain()
	_test_line_of_sight_battle()
	_test_wheeling()
	_test_command_and_flanking()
	_test_placement_and_facing()
	_test_reach_outline()
	_test_cohesion()
	_test_soldier_sprites()
	_test_ui_icons()
	print("\n%d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(cond: bool, what: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: ", what)


func _new_state() -> CampaignState:
	var s := CampaignState.create(DefaultData.create(), null)
	s.rng.seed = 42
	return s


func _province(s: CampaignState, id: String) -> ProvinceState:
	for p in s.provinces:
		if p.definition.id == id:
			return p
	return null


func _test_data() -> void:
	var db := DefaultData.create()
	_check(db.factions.size() == 6, "6 factions")
	_check(db.units.size() == 30, "30 units")
	_check(db.buildings.size() == 6, "6 buildings")
	_check(db.provinces.size() == 20, "20 provinces")
	for p in db.provinces:
		_check(not p.neighbors.is_empty(), "%s has neighbours" % p.id)
	_check(db.find_province("sicilia").neighbors.has("africa"), "sea link Sicilia-Africa")
	_check(db.find_province("italia").neighbors.has("cisalpina"), "land link Italia-Cisalpina")
	var raster := DefaultData.load_raster()
	_check(raster != null and raster.region_count == 20, "map raster loads")
	for i in 20:
		_check(raster.region_sizes[i] > 0, "region %d has land" % i)


func _test_economy_and_turns() -> void:
	var s := _new_state()
	_check(s.player.definition.id == "rome", "player defaults to Rome")
	_check(s.armies.size() == 6, "one starting army per faction")
	var expected := s.player.gold + s.net_gold(s.player)
	var r := s.end_turn()
	_check(s.player.gold == expected, "gold after a turn")
	_check(r.new_turn == 2 and s.turn == 2, "turn advances")
	_check(s.format_year(1) == "264 î.Hr." and s.format_year(2) == "263 î.Hr.", "year format")
	# Starvation: food below zero costs every unit 10% of its men.
	var army := s.armies_of(s.player)[0]
	var before := army.units[0].men
	s.player.food = -1000
	s.end_turn()
	_check(army.units[0].men == before - ceili(army.units[0].max_men() * 0.1), "starvation losses")
	_check(s.player.food == 0, "food reset to 0 after starvation")


func _test_construction() -> void:
	var s := _new_state()
	var italia := _province(s, "italia")
	var db := s.database
	var granary := db.buildings[1]
	var farm := db.buildings[0]
	_check(s.can_build(italia, farm) == "Există deja", "farm already there")
	_check(s.build_options(italia).has(granary), "granary offered as upgrade")
	var gold := s.player.gold
	_check(s.start_construction(italia, granary), "start granary")
	_check(s.player.gold == gold - granary.cost, "construction paid")
	_check(s.can_build(italia, db.buildings[5]) == "Se construiește deja ceva aici", "one construction at a time")
	s.cancel_construction(italia)
	_check(s.player.gold == gold, "cancel refunds")
	s.start_construction(italia, granary)
	for i in granary.build_turns:
		s.end_turn()
	_check(italia.buildings.has(granary) and not italia.buildings.has(farm), "upgrade replaces the base building")
	_check(italia.has_building(farm), "granary counts as a farm")


func _test_recruitment() -> void:
	var s := _new_state()
	var mg := _province(s, "magna_graecia")
	var roster := s.player.definition.roster
	var triarii := roster[3]
	_check(s.can_recruit(mg, triarii).begins_with("Necesită"), "triarii need barracks")
	_check(s.queue_recruit(mg, roster[1]), "queue hastati")
	_check(s.can_recruit(mg, roster[1]) == "Toate sloturile de recrutare sunt ocupate", "one slot without barracks")
	var armies_before := s.armies.size()
	s.end_turn()
	_check(s.armies.size() == armies_before + 1, "recruit forms a new army in an empty province")
	_check(s.armies_in(mg)[0].units.size() == 1, "new army has the unit")


func _test_movement_and_conquest() -> void:
	var s := _new_state()
	var army := s.armies_of(s.player)[0]
	var italia := army.province
	var cisalpina := _province(s, "cisalpina")
	var sardinia := _province(s, "sardinia")
	_check(s.can_move(army, _province(s, "aegyptus")) == "Provincia nu e vecină", "not a neighbour")
	_check(s.is_attack(army, cisalpina), "Gauls' army stands in Cisalpina")
	_check(not s.is_attack(army, sardinia), "Sardinia has no army")
	var r := s.move(army, sardinia)
	_check(r.moved and r.conquered and sardinia.owner == s.player, "conquer Sardinia")
	_check(army.movement_points == 0, "conquest ends movement")
	_check(s.can_move(army, italia) != "", "no movement left")


func _test_merge_split() -> void:
	var s := _new_state()
	var army := s.armies_of(s.player)[0]
	var created := s.split(army, [army.units[0], army.units[1]])
	_check(created != null and created.units.size() == 2 and army.units.size() == 2, "split 2 units off")
	_check(s.split(army, army.units.duplicate()) == null, "can't split every unit")
	_check(s.merge(army, created) == "" and army.units.size() == 4, "merge back")
	_check(not s.armies.has(created), "empty army removed")


func _test_quick_battle() -> void:
	var s := _new_state()
	var army := s.armies_of(s.player)[0]
	var cisalpina := _province(s, "cisalpina")
	var setup := BattleResolver.prepare(s, army, cisalpina)
	_check(setup.defender_home_bonus, "defender at home")
	_check(setup.attacker_chance() > 0.0 and setup.attacker_chance() < 1.0, "odds in range")
	var r := BattleResolver.resolve(s, setup)
	_check(r.attacker_men_lost > 0 and r.defender_men_lost > 0, "both sides lose men")
	_check(army.movement_points == 0, "attacking ends movement")
	if r.attacker_won:
		_check(cisalpina.owner == s.player, "winner takes the province")
	else:
		_check(cisalpina.owner != s.player, "loser doesn't")


func _test_field_battle() -> void:
	var s := _new_state()
	var m := CampaignManager.new()
	m.state = s
	var army := s.armies_of(s.player)[0]
	var cisalpina := _province(s, "cisalpina")
	m.select_army(army)
	m.move_selected_army(cisalpina)
	_check(m.pending_battle != null, "attack waits for confirmation")
	var req := m.make_battle_request(m.pending_battle)
	_check(req.attacker.is_player and not req.defender.is_player, "player is the attacker")
	var sim := BattleSimulation.new(req)
	sim.rng.seed = 7
	_check(sim.player().units.size() == army.units.size() + 1, "units + general")
	for u in sim.player().units:
		_check(absf(u.position.y) >= BattleSimulation.DEPLOY_FRONT and absf(u.position.y) <= BattleSimulation.DEPLOY_BACK,
			"deployed in the zone")
	var steps := 0
	while not sim.is_over and steps < 10000:
		sim.tick(0.1)
		steps += 1
	_check(sim.is_over, "battle ends")
	var outcome := sim.build_outcome()
	_check(outcome.survivors.size() == req.attacker.units.size() + req.defender.units.size(), "survivors for every unit")
	m.battle_in_progress = true
	m.apply_field_battle_outcome(outcome)
	_check(m.pending_battle == null and not m.battle_in_progress, "outcome applied")
	sim.dispose()
	m.free()


func _test_terrain() -> void:
	var a := BattleTerrain.new(220.0, 180.0, 123)
	var b := BattleTerrain.new(220.0, 180.0, 123)
	_check(a.heights == b.heights and a.forest == b.forest, "same seed, same field")
	_check(a.hills.size() >= 5 and not a.woods.is_empty(), "field has hills and woods")
	var keep: Array[Rect2] = [Rect2(-120.0, 74.0, 240.0, 90.0)]
	var c := BattleTerrain.new(220.0, 180.0, 5, keep)
	var clear := true
	for z in range(80, 160, 5):
		for x in range(-110, 110, 5):
			if c.is_forest(Vector2(x, z)):
				clear = false
	_check(clear, "no woods in a kept-clear zone")

	# Line of sight over a flat field, then blocked by a hill and by a wood between the two points.
	var t := BattleTerrain.flat(220.0, 180.0)
	_check(t.has_line_of_sight(Vector2(0, -100), Vector2(0, 100)), "clear view over flat ground")
	t.hills.append(Vector4(0.0, 0.0, 30.0, 15.0))
	t._build_grids()
	_check(not t.has_line_of_sight(Vector2(0, -100), Vector2(0, 100)), "a hill blocks the view")
	_check(t.has_line_of_sight(Vector2(0, -100), Vector2(0, -5)), "the hill itself can be seen")
	_check(t.has_line_of_sight(Vector2(0, 0), Vector2(0, 150)), "a hilltop sees far")
	var w := BattleTerrain.flat(220.0, 180.0)
	w.woods.append(Vector3(0.0, 0.0, 35.0))
	w._build_grids()
	_check(w.is_forest(Vector2.ZERO) and not w.is_forest(Vector2(0, 60)), "forest where placed")
	_check(not w.has_line_of_sight(Vector2(0, -80), Vector2(0, 80)), "woods block the view")
	_check(not w.has_line_of_sight(Vector2(0, -80), Vector2(0, 0)), "units deep in woods are hidden")
	_check(w.has_line_of_sight(Vector2(0, -80), Vector2(0, -28)), "units at the wood's edge can be seen")


func _test_line_of_sight_battle() -> void:
	var s := _new_state()
	var m := CampaignManager.new()
	m.state = s
	var army := s.armies_of(s.player)[0]
	m.select_army(army)
	m.move_selected_army(_province(s, "cisalpina"))
	var req := m.make_battle_request(m.pending_battle)
	req.terrain_seed = 99
	var sim := BattleSimulation.new(req)
	sim.rng.seed = 3
	# Replace the field with a flat one and a high ridge between the armies.
	sim.terrain = BattleTerrain.flat(BattleSimulation.FIELD_HALF_WIDTH, BattleSimulation.FIELD_HALF_DEPTH)
	sim.terrain.hills.append(Vector4(0.0, 0.0, 40.0, 30.0))
	sim.terrain.hills.append(Vector4(-120.0, 0.0, 40.0, 30.0))
	sim.terrain.hills.append(Vector4(120.0, 0.0, 40.0, 30.0))
	sim.terrain.hills.append(Vector4(-220.0, 0.0, 40.0, 30.0))
	sim.terrain.hills.append(Vector4(220.0, 0.0, 40.0, 30.0))
	sim.terrain._build_grids()
	sim.update_visibility()
	var seen := 0
	for e in sim.enemy().units:
		if sim.can_see(sim.player(), e):
			seen += 1
	_check(seen == 0, "enemy behind the ridge is hidden")
	var u := sim.player().units[0]
	_check(sim.nearest_enemy(u) == null, "can't target what you can't see")
	var far: BattleUnit = sim.enemy().units[0]
	_check(sim.unit_at(far.position) == far, "unit_at still finds hidden units (the screen filters them)")
	# A shooter on a hill reaches farther than on flat ground.
	var archer: BattleUnit = null
	for p in sim.units:
		if p.missile_range > 0.0:
			archer = p
			break
	if archer != null:
		var target := sim.enemy().units[0] if archer.side == sim.player() else sim.player().units[0]
		archer.position = Vector2(0.0, 0.0)
		target.position = Vector2(0.0, 60.0)
		_check(sim.effective_range(archer, target) > archer.missile_range * 1.2, "longer range downhill")
		_check(sim.effective_range(target, archer) <= target.missile_range, "no bonus uphill")
	# Remove the ridge: now the armies see each other across the open field.
	sim.terrain = BattleTerrain.flat(BattleSimulation.FIELD_HALF_WIDTH, BattleSimulation.FIELD_HALF_DEPTH)
	for p in sim.units:
		p.position = p.move_point
	sim.update_visibility()
	seen = 0
	for e in sim.enemy().units:
		if sim.can_see(sim.player(), e):
			seen += 1
	_check(seen > 0, "enemy in the open is seen")
	var steps := 0
	while not sim.is_over and steps < 15000:
		sim.tick(0.1)
		steps += 1
	_check(sim.is_over, "battle on the big field ends")
	sim.dispose()
	m.free()


func _test_wheeling() -> void:
	var s := _new_state()
	var m := CampaignManager.new()
	m.state = s
	m.select_army(s.armies_of(s.player)[0])
	m.move_selected_army(_province(s, "cisalpina"))
	var sim := BattleSimulation.new(m.make_battle_request(m.pending_battle))
	sim.terrain = BattleTerrain.flat(BattleSimulation.FIELD_HALF_WIDTH, BattleSimulation.FIELD_HALF_DEPTH)
	var u: BattleUnit = null
	for p in sim.player().units:
		if not p.is_general and not p.is_cavalry():
			u = p
			break
	# A 90 degree turn on the move: the outer flank never outpaces the regiment's walk.
	u.position = Vector2(0.0, -120.0)
	u.forward = Vector2(0.0, 1.0)
	sim.move_to(u, Vector2(80.0, -120.0))
	var fastest := 0.0
	var dt := 0.1
	for k in 120:
		var left_before := u.position - u.right() * u.half_width()
		var right_before := u.position + u.right() * u.half_width()
		sim._update_unit(u, dt)
		var left_after := u.position - u.right() * u.half_width()
		var right_after := u.position + u.right() * u.half_width()
		fastest = maxf(fastest, maxf(left_before.distance_to(left_after), right_before.distance_to(right_after)) / dt)
	_check(fastest <= u.speed * 1.05, "wheeling flanks keep to marching pace (%.1f vs %.1f)" % [fastest, u.speed])
	_check(u.forward.dot(Vector2(1.0, 0.0)) > 0.9, "regiment has wheeled to its new heading")
	# Ordered to march straight back: the men about-face rather than swing the block round.
	sim.move_to(u, u.position - u.forward * 60.0)
	var before := u.forward
	sim._update_unit(u, dt)
	_check(u.about_face_time > 0.0 and u.forward.dot(before) < -0.9, "sharp turn is an about-face")
	sim.dispose()
	m.free()


func _test_command_and_flanking() -> void:
	var s := _new_state()
	var m := CampaignManager.new()
	m.state = s
	m.select_army(s.armies_of(s.player)[0])
	m.move_selected_army(_province(s, "cisalpina"))
	var sim := BattleSimulation.new(m.make_battle_request(m.pending_battle))
	sim.terrain = BattleTerrain.flat(BattleSimulation.FIELD_HALF_WIDTH, BattleSimulation.FIELD_HALF_DEPTH)
	var a: BattleUnit = null
	var b: BattleUnit = null
	for p in sim.player().units:
		if not p.is_general:
			if a == null:
				a = p
			elif b == null:
				b = p
	_check(sim.player().units.all(func(p: BattleUnit) -> bool: return p.order == BattleUnit.Order.HOLD),
		"player's regiments wait for orders at the start")
	var start := a.position
	for k in 20:
		sim.tick(0.1)
	_check(a.position.distance_to(start) < 1.0, "a holding regiment stays put")
	# Far from the general, a regiment still takes orders.
	a.position = Vector2(-150.0, -40.0)
	sim._update_command_ranges()
	_check(not a.near_general and sim.is_commandable(a), "regiments obey away from the general")
	# Friendly regiments march through each other.
	b.position = Vector2(0.0, -60.0)
	b.forward = Vector2(0.0, 1.0)
	a.position = Vector2(0.0, -40.0)
	a.forward = Vector2(0.0, 1.0)
	sim.move_to(a, Vector2(0.0, -70.0))
	sim.set_order(b, BattleUnit.Order.HOLD)
	var b_pos := b.position
	for k in 120:
		sim._update_unit(a, 0.1)
		sim._update_unit(b, 0.1)
		sim._separate(0.1)
	_check(a.position.y < -65.0 and b.position.distance_to(b_pos) < 0.5, "friendly regiments pass through each other")
	# A charge into the flank shakes the target.
	var e: BattleUnit = sim.enemy().units[0]
	e.position = Vector2(0.0, 0.0)
	e.forward = Vector2(0.0, -1.0)
	e.melee_opponent = null
	var morale_before := e.morale
	a.position = Vector2(e.half_width() + 3.0, 0.0)
	sim._enter_melee(a, e)
	_check(e.morale <= morale_before - BattleSimulation.FLANK_SHOCK + 0.01, "a flank attack costs morale")
	sim.dispose()
	m.free()


func _test_cohesion() -> void:
	var db := DefaultData.create(false)
	var drilled: UnitDef = null
	for d in db.units:
		if d.id == "Macedonia_Phalangites":
			drilled = d
	var warband: UnitDef = null
	for d in db.units:
		if d.id == "Gauls_Warband":
			warband = d
	_check(drilled.discipline > warband.discipline, "phalangites are more disciplined than a warband")

	var s := _new_state()
	var m := CampaignManager.new()
	m.state = s
	m.select_army(s.armies_of(s.player)[0])
	m.move_selected_army(_province(s, "cisalpina"))
	var sim := BattleSimulation.new(m.make_battle_request(m.pending_battle))
	sim.terrain = BattleTerrain.flat(BattleSimulation.FIELD_HALF_WIDTH, BattleSimulation.FIELD_HALF_DEPTH)
	var a: BattleUnit = null
	for p in sim.player().units:
		if not p.is_general and not p.is_cavalry() and p.unit_class != UnitDef.UnitClass.MISSILE:
			a = p
			break
	var e: BattleUnit = null
	for p in sim.enemy().units:
		if not p.is_general:
			e = p
			break
	_check(a.cohesion == 100.0 and a.cohesion_band() == BattleUnit.Band.HIGH, "regiments start in closed ranks")

	# Marching loosens the ranks; running loosens them more.
	var drops := []
	for run in [false, true]:
		a.position = Vector2(-150.0, -150.0)
		a.forward = Vector2(0.0, 1.0)
		a.cohesion = 100.0
		a.stamina = 100.0
		sim.move_to(a, Vector2(-150.0, -60.0))
		a.running = run
		for k in 20:
			sim._update_unit(a, 0.1)
		drops.append(100.0 - a.cohesion)
	a.running = false
	_check(drops[0] > 0.0 and drops[1] > drops[0], "cohesion drains walking (%.2f) and more running (%.2f)" % drops)

	# Standing still re-forms the ranks.
	a.cohesion = 40.0
	sim.set_order(a, BattleUnit.Order.HOLD)
	for k in 30:
		sim._update_unit(a, 0.1)
	_check(a.cohesion > 45.0, "a holding regiment re-forms (%.1f)" % a.cohesion)

	# Never below the floor, which depends on discipline.
	a.cohesion = a.cohesion_floor() + 1.0
	BattleSimulation.lose_cohesion(a, 50.0)
	_check(is_equal_approx(a.cohesion, a.cohesion_floor()), "cohesion stops at its floor")
	var d_before := a.discipline
	a.discipline = 0
	var low_floor := a.cohesion_floor()
	a.discipline = 100
	_check(a.cohesion_floor() > low_floor, "discipline raises the cohesion floor")
	a.discipline = d_before

	# Loose ranks fight worse.
	e.position = Vector2(0.0, 0.0)
	e.forward = Vector2(0.0, -1.0)
	a.position = Vector2(0.0, -e.half_depth() - a.half_depth())
	a.forward = Vector2(0.0, 1.0)
	a.charge_time = 0.0
	a.melee_opponent = e
	var hurt := []
	for coh in [100.0, 0.0]:
		a.cohesion = coh
		e.men = e.max_men
		e.damage_taken = 0.0
		sim._apply_melee(a, 1.0)
		hurt.append((e.max_men - e.men) * e.health_per_man + e.damage_taken)
	_check(hurt[1] < hurt[0] * 0.9, "low cohesion lowers melee damage (%.1f vs %.1f)" % [hurt[1], hurt[0]])

	# The heavier body pushes the lighter one back: +5 morale for the winner, -5 for the loser, once.
	a.cohesion = 100.0
	a.men = a.max_men
	e.cohesion = 0.0
	e.men = 20
	a.status = BattleUnit.Status.MELEE
	e.status = BattleUnit.Status.MELEE
	a.melee_opponent = e
	e.melee_opponent = a
	a.morale = 50.0
	e.morale = 50.0
	var e_start := e.position
	sim._update_pushing(0.5)
	_check(is_equal_approx(a.morale, 55.0) and is_equal_approx(e.morale, 45.0), "push: +5 morale to the pusher, -5 to the pushed")
	_check(e.position.y > e_start.y, "the lighter regiment gives ground")
	sim._update_pushing(0.5)
	_check(is_equal_approx(a.morale, 55.0) and is_equal_approx(e.morale, 45.0), "push morale swing is not repeated")
	sim._disengage(a)

	# A regiment that breaks in good order rallies; a disordered one is shattered.
	a.position = Vector2(-150.0, -60.0)
	a.cohesion = 90.0
	sim._rout(a)
	_check(a.rout_kind == BattleUnit.RoutKind.BROKEN_SHORT and a.cohesion_text() == "Rupt (scurt)", "high cohesion: broken (short)")
	sim.time = a.rally_time + 0.1
	sim._update_unit(a, 0.1)
	_check(a.status == BattleUnit.Status.READY and a.order == BattleUnit.Order.HOLD and is_equal_approx(a.morale, BattleSimulation.RALLY_MORALE),
		"a broken regiment rallies when not pursued")
	_check(sim.log.any(func(l: String) -> bool: return l.ends_with("se regrupează!")), "rally is logged")
	a.discipline = 0
	a.cohesion = 50.0
	sim._rout(a)
	_check(a.rout_kind == BattleUnit.RoutKind.BROKEN_LONG, "medium cohesion: broken (long)")
	a.status = BattleUnit.Status.READY
	a.cohesion = 10.0
	sim._rout(a)
	_check(a.rout_kind == BattleUnit.RoutKind.SHATTERED and a.cohesion_text() == "Spulberat", "low cohesion: shattered")
	sim.time += 100.0
	sim._update_unit(a, 0.1)
	_check(a.status == BattleUnit.Status.ROUTING or a.status == BattleUnit.Status.FLED, "a shattered regiment never rallies")
	sim.dispose()
	m.free()


func _test_soldier_sprites() -> void:
	var db := DefaultData.create()
	var rome := db.factions[0]
	var gauls := db.factions[2]
	for cls in UnitDef.UnitClass.values():
		var s := SoldierSprites.sheet(cls, rome.color, false, rome.id)
		var size := s.texture.get_size()
		_check(size == Vector2(s.frame_size.x * SoldierSprites.FRAMES, s.frame_size.y * SoldierSprites.VARIANTS),
			"sprite sheet holds every frame and variant (class %d)" % cls)
		var img := s.texture.get_image()
		var idle := img.get_region(Rect2i(Vector2i(SoldierSprites.IDLE * s.frame_size.x, 0), s.frame_size))
		var strike := img.get_region(Rect2i(Vector2i((SoldierSprites.ATTACK + 1) * s.frame_size.x, 0), s.frame_size))
		var dead := img.get_region(Rect2i(Vector2i((SoldierSprites.DEATH + 2) * s.frame_size.x, 0), s.frame_size))
		_check(idle.get_data() != strike.get_data() and idle.get_data() != dead.get_data(),
			"attack and death frames differ from idle (class %d)" % cls)
	var r := SoldierSprites.sheet(UnitDef.UnitClass.LIGHT_INFANTRY, rome.color, false, rome.id)
	var g := SoldierSprites.sheet(UnitDef.UnitClass.LIGHT_INFANTRY, rome.color, false, gauls.id)
	_check(r.corpse.get_image().get_data() != g.corpse.get_image().get_data(), "factions dress differently")
	_check(r.has_shield and not SoldierSprites.sheet(UnitDef.UnitClass.MISSILE, gauls.color, false, gauls.id).has_shield,
		"Roman hastati carry shields, Gallic skirmishers don't")


func _test_ui_icons() -> void:
	var db := DefaultData.create()
	var seen := {}
	for b in db.buildings:
		var img := UiIcons.building(b).get_image()
		_check(img.get_width() == UiIcons.SIZE and img.get_height() == UiIcons.SIZE, "%s icon is 32x32" % b.id)
		_check(not img.is_invisible(), "%s icon has pixels" % b.id)
		seen[img.get_data()] = true
	_check(seen.size() == db.buildings.size(), "every building has its own pictogram")
	var s := _new_state()
	for f in s.factions:
		for u in f.definition.roster:
			_check(UiIcons.unit(u, f) != null, "%s icon" % u.id)
	var frame := UiIcons.framed(UiIcons.building(db.buildings[0]), 64)
	_check(frame.get_child_count() == 1, "framed icon holds its picture")
	frame.free()


func _test_placement_and_facing() -> void:
	var s := _new_state()
	var m := CampaignManager.new()
	m.state = s
	m.select_army(s.armies_of(s.player)[0])
	m.move_selected_army(_province(s, "cisalpina"))
	var sim := BattleSimulation.new(m.make_battle_request(m.pending_battle))
	sim.terrain = BattleTerrain.flat(BattleSimulation.FIELD_HALF_WIDTH, BattleSimulation.FIELD_HALF_DEPTH)
	var units: Array[BattleUnit] = []
	for p in sim.player().units:
		if not p.is_general and units.size() < 3:
			units.append(p)
	# Placed facing east: one line running north-south, centred on the point, nobody overlapping.
	var place := BattleScreen.line_placement(units, Vector2(0.0, -100.0), Vector2(1.0, 0.0))
	_check(place.size() == 3, "every unit gets a place")
	var centre := Vector2.ZERO
	for e: Array in place:
		centre += e[1]
		_check(absf((e[1] as Vector2).x) < 0.01 and (e[2] as Vector2).is_equal_approx(Vector2(1.0, 0.0)), "placed in a line facing the drag")
	_check((centre / 3.0).distance_to(Vector2(0.0, -100.0)) < 3.0, "line centred on the point")
	# A move with a facing: the unit arrives, then wheels to face that way.
	var u := units[0]
	u.position = Vector2(0.0, -120.0)
	u.forward = Vector2(0.0, 1.0)
	sim.move_to(u, Vector2(0.0, -110.0), Vector2(1.0, 0.0))
	for k in 300:
		sim._update_unit(u, 0.1)
	_check(u.position.distance_to(Vector2(0.0, -110.0)) < 2.5 and u.forward.dot(Vector2(1.0, 0.0)) > 0.97,
		"unit arrives and faces the ordered way")
	sim.dispose()
	m.free()


func _test_reach_outline() -> void:
	var s := _new_state()
	var m := CampaignManager.new()
	m.state = s
	m.select_army(s.armies_of(s.player)[0])
	m.move_selected_army(_province(s, "cisalpina"))
	var sim := BattleSimulation.new(m.make_battle_request(m.pending_battle))
	var archer: BattleUnit = null
	for p in sim.units:
		if p.missile_range > 0.0:
			archer = p
			break
	if archer == null:
		return
	sim.terrain = BattleTerrain.flat(BattleSimulation.FIELD_HALF_WIDTH, BattleSimulation.FIELD_HALF_DEPTH)
	archer.position = Vector2.ZERO
	var flat := sim.reach_outline(archer, 16)
	var round_ok := true
	for q in flat:
		if absf(q.length() - archer.missile_range) > 1.6:
			round_ok = false
	_check(round_ok, "on flat ground the reach is a circle of the unit's range")
	# On a hilltop it reaches farther than its range all round.
	sim.terrain.hills.append(Vector4(0.0, 0.0, 60.0, 20.0))
	sim.terrain._build_grids()
	var high := sim.reach_outline(archer, 16)
	_check(high[0].length() > archer.missile_range * 1.1, "from a hilltop the reach grows")
	# Beside a hill, it falls short towards the hill and reaches the full range away from it.
	archer.position = Vector2(-70.0, 0.0)
	var side := sim.reach_outline(archer, 4) # east, north, west, south
	_check(side[0].distance_to(archer.position) < side[2].distance_to(archer.position), "uphill the reach is shorter")
	sim.dispose()
	m.free()
