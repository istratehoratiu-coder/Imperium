class_name CampaignManager
extends Node
## Owns the campaign state and is the single place that changes it.
## Views (map, HUD) listen to its signals and never modify the state directly.

## Anything in the state changed (income, owners, buildings...).
signal state_changed
signal selection_changed
signal turn_ended(report: CampaignState.TurnReport)
signal battle_pending(setup: BattleResolver.Setup)
signal battle_resolved(result: BattleResolver.Result)
## Notable things that happened outside of turn end (e.g. a conquest), for the HUD to show.
signal events_happened(events: Array[String])
## The player chose to fight on the battlefield; Main opens the battle screen and later calls apply_field_battle_outcome.
signal field_battle_requested(request: BattleTypes.Request)

var state: CampaignState
var selected: ProvinceState
## Selected army, if any. When set, `selected` is the province it stands in.
var selected_army: ArmyState
## An attack waiting for the player to confirm or cancel.
var pending_battle: BattleResolver.Setup
## True while the battle screen is open for the pending battle.
var battle_in_progress := false


func setup(db: GameDatabase, player_faction: FactionDef) -> void:
	state = CampaignState.create(db, player_faction)


## Selects a province (or nothing) and clears any army selection.
func select(province: ProvinceState) -> void:
	if province == selected and selected_army == null:
		return
	selected = province
	selected_army = null
	selection_changed.emit()


## Selects an army and its province. Null clears the army but keeps the province.
func select_army(army: ArmyState) -> void:
	if army == selected_army:
		return
	selected_army = army
	if army != null:
		selected = army.province
	selection_changed.emit()


func end_turn() -> void:
	if pending_battle != null:
		return
	var report := state.end_turn()
	if selected_army != null and not state.armies.has(selected_army):
		selected_army = null
	turn_ended.emit(report)
	state_changed.emit()


# ------------------------------------------------------------------ armies

func is_player_army(army: ArmyState) -> bool:
	return army != null and army.owner == state.player


## Empty if the selected army can move (or attack) into the target, otherwise the reason.
func can_move_selected_to(target: ProvinceState) -> String:
	if not is_player_army(selected_army):
		return "Selectează una din armatele tale"
	return state.can_move(selected_army, target)


## Moves the selected army. If enemies stand there, the battle is prepared and waits for confirmation.
func move_selected_army(target: ProvinceState) -> String:
	var reason := can_move_selected_to(target)
	if reason != "":
		return reason
	var army := selected_army
	if state.is_attack(army, target):
		pending_battle = BattleResolver.prepare(state, army, target)
		battle_pending.emit(pending_battle)
		return ""
	var result := state.move(army, target)
	selected = army.province
	selection_changed.emit()
	if not result.events.is_empty():
		events_happened.emit(result.events)
	state_changed.emit()
	return ""


## Quick resolution of the pending battle (no battlefield).
func resolve_pending_battle() -> void:
	if pending_battle == null or battle_in_progress:
		return
	var s := pending_battle
	pending_battle = null
	_finish_battle(BattleResolver.resolve(state, s))


func fight_pending_battle() -> void:
	if pending_battle == null or battle_in_progress:
		return
	battle_in_progress = true
	field_battle_requested.emit(make_battle_request(pending_battle))


## Applies the fought battle's result; a null outcome means the battle couldn't run, so it is quick-resolved.
func apply_field_battle_outcome(outcome: BattleTypes.Outcome) -> void:
	if pending_battle == null:
		return
	battle_in_progress = false
	if outcome == null:
		resolve_pending_battle()
		return
	var s := pending_battle
	pending_battle = null
	_finish_battle(BattleResolver.apply_outcome(state, s, outcome))


func cancel_pending_battle() -> void:
	if not battle_in_progress:
		pending_battle = null


func make_battle_request(s: BattleResolver.Setup) -> BattleTypes.Request:
	var r := BattleTypes.Request.new()
	r.location = s.province.name()
	r.defender_home_bonus = s.defender_home_bonus
	r.attacker = BattleTypes.SideRequest.new()
	r.attacker.faction = s.attacker.owner
	r.attacker.general_name = s.attacker.general_name
	r.attacker.units.assign(s.attacker.units)
	r.attacker.is_player = s.attacker.owner == state.player
	r.defender = BattleTypes.SideRequest.new()
	r.defender.faction = s.defender_faction()
	r.defender.is_player = s.defender_faction() == state.player
	var names: Array[String] = []
	for d in s.defenders:
		names.append(d.general_name)
		r.defender.units.append_array(d.units)
	r.defender.general_name = names[0] if not names.is_empty() else "General"
	return r


func _finish_battle(result: BattleResolver.Result) -> void:
	if selected_army != null and not state.armies.has(selected_army):
		selected_army = null
	if selected_army != null:
		selected = selected_army.province
	battle_resolved.emit(result)
	selection_changed.emit()
	state_changed.emit()


func merge_armies(into: ArmyState, from: ArmyState) -> String:
	if not is_player_army(into) or not is_player_army(from):
		return "Poți uni doar armatele tale"
	var reason := state.merge(into, from)
	if reason != "":
		return reason
	if not state.armies.has(from) and selected_army == from:
		selected_army = into
	selection_changed.emit()
	state_changed.emit()
	return ""


func split_army(army: ArmyState, picked: Array) -> ArmyState:
	if not is_player_army(army):
		return null
	var created := state.split(army, picked)
	if created != null:
		state_changed.emit()
	return created


# ------------------------------------------------------------------ player commands
# Each returns "" on success, or the reason it was refused.

func try_build(p: ProvinceState, b: BuildingDef) -> String:
	if not is_player_province(p):
		return "Nu e provincia ta"
	var reason := state.can_build(p, b)
	if reason == "" and state.start_construction(p, b):
		state_changed.emit()
	return reason


func cancel_construction(p: ProvinceState) -> void:
	if not is_player_province(p):
		return
	state.cancel_construction(p)
	state_changed.emit()


func try_recruit(p: ProvinceState, u: UnitDef) -> String:
	if not is_player_province(p):
		return "Nu e provincia ta"
	var reason := state.can_recruit(p, u)
	if reason == "" and state.queue_recruit(p, u):
		state_changed.emit()
	return reason


func cancel_recruit(p: ProvinceState, index: int) -> void:
	if not is_player_province(p):
		return
	state.cancel_recruit(p, index)
	state_changed.emit()


func is_player_province(p: ProvinceState) -> bool:
	return p != null and p.owner != null and p.owner == state.player
