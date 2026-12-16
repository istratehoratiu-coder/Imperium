class_name CampaignState
extends RefCounted
## Runtime state of a campaign, and all its rules. Plain objects (no nodes) so it is easy to test and,
## later, to save/load. CampaignManager wraps it and notifies the views.

class TurnReport:
	var new_turn := 0
	var player_gold_gained := 0
	var player_food_gained := 0
	var player_events: Array[String] = []


class MoveResult:
	var moved := false
	var conquered := false
	var events: Array[String] = []


var turn := 1
var database: GameDatabase
var factions: Array[FactionState] = []
var provinces: Array[ProvinceState] = []
var armies: Array[ArmyState] = []
var player: FactionState
var rng := RandomNumberGenerator.new()
var _next_army_id := 1


# ------------------------------------------------------------------ setup

static func create(db: GameDatabase, player_faction: FactionDef) -> CampaignState:
	var state := CampaignState.new()
	state.database = db
	state.rng.randomize()

	if player_faction == null and not db.factions.is_empty():
		player_faction = db.factions[0]

	for def in db.factions:
		var f := FactionState.new(def, def == player_faction)
		state.factions.append(f)
		if f.is_player:
			state.player = f

	var by_id := {}
	for def in db.provinces:
		var p := ProvinceState.new(def)
		p.owner = state.get_faction(def.start_owner)
		state.provinces.append(p)
		by_id[def.id] = p

	# Resolve links and make them two-way.
	for p in state.provinces:
		for id in p.definition.neighbors:
			if not by_id.has(id):
				push_warning("[Campaign] Province '%s' links to unknown province '%s'." % [p.definition.id, id])
				continue
			var n: ProvinceState = by_id[id]
			if not p.neighbors.has(n):
				p.neighbors.append(n)
			if not n.neighbors.has(p):
				n.neighbors.append(p)

	# Starting armies, in each faction's capital.
	for f in state.factions:
		var owned := state.provinces_of(f)
		if owned.is_empty() or f.definition.starting_army.is_empty():
			continue
		var home: ProvinceState = owned[0]
		for p in owned:
			if p.definition.is_capital:
				home = p
				break
		var army := state.create_army(f, home)
		for u in f.definition.starting_army:
			if u != null:
				army.units.append(UnitState.new(u))

	return state


func get_faction(def: FactionDef) -> FactionState:
	if def == null:
		return null
	for f in factions:
		if f.definition == def:
			return f
	return null


func provinces_of(faction: FactionState) -> Array[ProvinceState]:
	return provinces.filter(func(p: ProvinceState) -> bool: return p.owner == faction)


func armies_of(faction: FactionState) -> Array[ArmyState]:
	return armies.filter(func(a: ArmyState) -> bool: return a.owner == faction)


func armies_in(province: ProvinceState) -> Array[ArmyState]:
	return armies.filter(func(a: ArmyState) -> bool: return a.province == province)


func create_army(owner: FactionState, province: ProvinceState) -> ArmyState:
	var army := ArmyState.new(_next_army_id, owner, province, owner.next_general_name())
	_next_army_id += 1
	armies.append(army)
	return army


func remove_army(army: ArmyState) -> void:
	armies.erase(army)


func enemy_armies_in(p: ProvinceState, owner: FactionState) -> Array[ArmyState]:
	return armies.filter(func(a: ArmyState) -> bool: return a.province == p and a.owner != owner)


func has_enemy_army(p: ProvinceState, owner: FactionState) -> bool:
	for a in armies:
		if a.province == p and a.owner != owner:
			return true
	return false


## A faction with no provinces and no armies is out of the game.
func is_eliminated(f: FactionState) -> bool:
	return provinces_of(f).is_empty() and armies_of(f).is_empty()


# ------------------------------------------------------------------ movement

## Empty string if allowed, otherwise the reason (shown to the player).
func can_move(army: ArmyState, target: ProvinceState) -> String:
	if army == null or target == null:
		return "Nimic de mutat"
	if army.movement_points <= 0:
		return "Armata nu mai are puncte de mișcare tura asta"
	if not army.province.is_neighbor_of(target):
		return "Provincia nu e vecină"
	return ""


## Moving there means fighting the enemy armies that stand in it.
func is_attack(army: ArmyState, target: ProvinceState) -> bool:
	return has_enemy_army(target, army.owner)


## Peaceful move (no enemy army in the target). Entering a province you don't own conquers it and ends movement.
func move(army: ArmyState, target: ProvinceState) -> MoveResult:
	var result := MoveResult.new()
	if can_move(army, target) != "" or is_attack(army, target):
		return result
	army.province = target
	army.movement_points -= 1
	result.moved = true
	if target.owner != army.owner:
		conquer(target, army.owner, result.events)
		army.movement_points = 0
		result.conquered = true
	return result


## Hands the province to a new owner. Construction and recruitment in progress are lost.
func conquer(p: ProvinceState, new_owner: FactionState, events: Array[String]) -> void:
	var previous := p.owner
	p.owner = new_owner
	p.under_construction = null
	p.construction_turns_left = 0
	p.recruit_queue.clear()
	if previous != null:
		events.append("%s a cucerit %s de la %s." % [new_owner.name(), p.name(), previous.name()])
	else:
		events.append("%s a cucerit %s." % [new_owner.name(), p.name()])
	if previous != null and is_eliminated(previous):
		events.append("%s a fost eliminată din joc!" % previous.name())


# ------------------------------------------------------------------ merge / split

## Moves units from `from` into `into` until it is full. Empty string on success, otherwise the reason.
func merge(into: ArmyState, from: ArmyState) -> String:
	if into == null or from == null or into == from:
		return "Alege două armate diferite"
	if into.owner != from.owner or into.province != from.province:
		return "Armatele trebuie să fie în aceeași provincie"
	if into.is_full():
		return "Armata e plină"
	while not from.units.is_empty() and not into.is_full():
		into.units.append(from.units.pop_front())
	into.movement_points = mini(into.movement_points, from.movement_points)
	if from.units.is_empty():
		remove_army(from)
	return ""


## Moves the given units into a new army (new general) in the same province. Null if nothing valid to split.
func split(army: ArmyState, picked: Array) -> ArmyState:
	var moving: Array[UnitState] = army.units.filter(func(u: UnitState) -> bool: return picked.has(u))
	if moving.is_empty() or moving.size() == army.units.size():
		return null
	var created := create_army(army.owner, army.province)
	created.movement_points = army.movement_points
	for u in moving:
		army.units.erase(u)
		created.units.append(u)
	return created


# ------------------------------------------------------------------ economy

func gold_income(f: FactionState) -> int:
	var total := 0
	for p in provinces_of(f):
		total += p.gold_per_turn()
	return total


func gold_upkeep(f: FactionState) -> int:
	var total := 0
	for a in armies_of(f):
		total += a.gold_upkeep()
	return total


func net_gold(f: FactionState) -> int:
	return gold_income(f) - gold_upkeep(f)


func food_income(f: FactionState) -> int:
	var total := 0
	for p in provinces_of(f):
		total += p.food_per_turn()
	return total


func food_upkeep(f: FactionState) -> int:
	var units := 0
	for a in armies_of(f):
		units += a.units.size()
	return units * database.food_upkeep_per_unit


func net_food(f: FactionState) -> int:
	return food_income(f) - food_upkeep(f)


# ------------------------------------------------------------------ construction

## Buildings worth showing in the build menu: not built yet, and either a base building or an upgrade of one that stands here.
func build_options(p: ProvinceState) -> Array[BuildingDef]:
	return database.buildings.filter(func(b: BuildingDef) -> bool:
		return b != null and not p.has_building(b) and (b.requires == null or p.buildings.has(b.requires)))


func can_build(p: ProvinceState, b: BuildingDef) -> String:
	if p.owner == null:
		return "Provincia nu are stăpân"
	if p.under_construction != null:
		return "Se construiește deja ceva aici"
	if p.has_building(b):
		return "Există deja"
	if b.requires != null and not p.buildings.has(b.requires):
		return "Necesită %s" % b.requires.display_name
	if b.requires == null and p.buildings.size() >= p.building_slots():
		return "Nu mai sunt sloturi libere"
	if p.owner.gold < b.cost:
		return "Aur insuficient"
	return ""


func start_construction(p: ProvinceState, b: BuildingDef) -> bool:
	if can_build(p, b) != "":
		return false
	p.owner.gold -= b.cost
	p.under_construction = b
	p.construction_turns_left = b.build_turns
	return true


## Stops the current construction and refunds its full cost.
func cancel_construction(p: ProvinceState) -> void:
	if p.under_construction == null:
		return
	if p.owner != null:
		p.owner.gold += p.under_construction.cost
	p.under_construction = null
	p.construction_turns_left = 0


# ------------------------------------------------------------------ recruitment

func recruit_options(p: ProvinceState) -> Array[UnitDef]:
	if p.owner == null:
		return []
	return p.owner.definition.roster.filter(func(u: UnitDef) -> bool: return u != null)


func can_recruit(p: ProvinceState, u: UnitDef) -> String:
	if p.owner == null:
		return "Provincia nu are stăpân"
	if not p.owner.definition.roster.has(u):
		return "Unitatea nu aparține facțiunii"
	if u.required_building != null and not p.has_building(u.required_building):
		return "Necesită %s" % u.required_building.display_name
	if p.recruit_queue.size() >= p.recruit_slots():
		return "Toate sloturile de recrutare sunt ocupate"
	if p.owner.gold < u.recruit_cost:
		return "Aur insuficient"
	return ""


func queue_recruit(p: ProvinceState, u: UnitDef) -> bool:
	if can_recruit(p, u) != "":
		return false
	p.owner.gold -= u.recruit_cost
	p.recruit_queue.append(u)
	return true


## Removes a queued unit and refunds its cost.
func cancel_recruit(p: ProvinceState, index: int) -> void:
	if index < 0 or index >= p.recruit_queue.size():
		return
	if p.owner != null:
		p.owner.gold += p.recruit_queue[index].recruit_cost
	p.recruit_queue.remove_at(index)


# ------------------------------------------------------------------ turn

## Income and upkeep, then construction and recruitment progress, then the next turn begins.
func end_turn() -> TurnReport:
	var report := TurnReport.new()

	for f in factions:
		var gold := net_gold(f)
		var food := net_food(f)
		f.gold += gold
		f.food += food
		if f == player:
			report.player_gold_gained = gold
			report.player_food_gained = food
		if f.food < 0:
			_apply_starvation(f)
			f.food = 0
			if f == player:
				report.player_events.append("Foamete! Armatele tale au pierdut oameni.")

	for p in provinces:
		var player_owns := p.owner != null and p.owner == player

		if p.under_construction != null:
			p.construction_turns_left -= 1
			if p.construction_turns_left <= 0:
				var built := p.under_construction
				if built.requires != null:
					p.buildings.erase(built.requires)
				p.buildings.append(built)
				p.under_construction = null
				p.construction_turns_left = 0
				if player_owns:
					report.player_events.append("%s gata în %s." % [built.display_name, p.name()])

		if not p.recruit_queue.is_empty() and p.owner != null:
			for u in p.recruit_queue:
				_add_recruit(p, u)
			if player_owns:
				report.player_events.append("%d unități noi în %s." % [p.recruit_queue.size(), p.name()])
			p.recruit_queue.clear()

	for army in armies:
		army.movement_points = ArmyState.MAX_MOVEMENT

	turn += 1
	report.new_turn = turn
	return report


## A new unit joins the owner's first army in the province that has room, or forms a new army.
func _add_recruit(p: ProvinceState, u: UnitDef) -> void:
	var army: ArmyState = null
	for a in armies_in(p):
		if a.owner == p.owner and not a.is_full():
			army = a
			break
	if army == null:
		army = create_army(p.owner, p)
	army.units.append(UnitState.new(u))


## Every unit of the faction loses 10% of its full strength; empty units and armies disband.
func _apply_starvation(f: FactionState) -> void:
	for army in armies_of(f):
		for unit in army.units:
			unit.men -= maxi(1, ceili(unit.max_men() * 0.1))
		army.units.assign(army.units.filter(func(u: UnitState) -> bool: return u.men > 0))
		if army.units.is_empty():
			armies.erase(army)


func format_year(turn_: int) -> String:
	var year_bc := database.start_year_bc - (turn_ - 1)
	return "%d î.Hr." % year_bc if year_bc > 0 else "%d d.Hr." % (1 - year_bc)


static func owner_color(owner: FactionState) -> Color:
	return owner.color() if owner != null else Color(0.55, 0.55, 0.55)


static func owner_name(owner: FactionState) -> String:
	return owner.name() if owner != null else "Independenți"
