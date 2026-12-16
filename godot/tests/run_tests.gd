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
