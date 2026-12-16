class_name ProvinceState
extends RefCounted

var definition: ProvinceDef
var owner: FactionState
var buildings: Array[BuildingDef] = []
var neighbors: Array[ProvinceState] = []

var under_construction: BuildingDef
var construction_turns_left := 0
var recruit_queue: Array[UnitDef] = []


func _init(def: ProvinceDef) -> void:
	definition = def
	for b in def.starting_buildings:
		if b != null:
			buildings.append(b)


func name() -> String:
	return definition.display_name


func gold_per_turn() -> int:
	var total := definition.base_gold
	for b in buildings:
		total += b.gold_per_turn
	return total


func food_per_turn() -> int:
	var total := definition.base_food
	for b in buildings:
		total += b.food_per_turn
	return total


func building_slots() -> int:
	return definition.building_slots + (2 if definition.is_capital else 0)


func recruit_slots() -> int:
	var total := 1
	for b in buildings:
		total += b.recruit_slots
	return total


func is_neighbor_of(other: ProvinceState) -> bool:
	return neighbors.has(other)


## True if the building, or an upgrade of it, stands here (a Granary counts as a Farm).
func has_building(building: BuildingDef) -> bool:
	for b in buildings:
		var c := b
		var guard := 0
		while c != null and guard < 16:
			if c == building:
				return true
			c = c.requires
			guard += 1
	return false
