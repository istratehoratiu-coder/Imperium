class_name ArmyState
extends RefCounted

const MAX_UNITS := 12
## Risk-style: one move to a neighbouring region per turn. Conquering or attacking ends its movement.
const MAX_MOVEMENT := 1

var id: int
var movement_points := MAX_MOVEMENT
var owner: FactionState
var province: ProvinceState
var general_name: String
var units: Array[UnitState] = []


func _init(id_: int, owner_: FactionState, province_: ProvinceState, general: String) -> void:
	id = id_
	owner = owner_
	province = province_
	general_name = general


func total_men() -> int:
	var total := 0
	for u in units:
		total += u.men
	return total


func is_full() -> bool:
	return units.size() >= MAX_UNITS


func gold_upkeep() -> int:
	var total := 0
	for u in units:
		total += u.definition.upkeep_per_turn
	return total
