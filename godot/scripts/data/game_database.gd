class_name GameDatabase
extends Resource
## Single entry point to all game data: factions, units, buildings and the campaign map.

@export var factions: Array[FactionDef] = []
@export var units: Array[UnitDef] = []
@export var buildings: Array[BuildingDef] = []
@export var provinces: Array[ProvinceDef] = []

## Year of turn 1, in years BC. Each turn is one year.
@export var start_year_bc := 264
## Food each unit eats per turn. If food goes negative, armies lose men.
@export var food_upkeep_per_unit := 2


func find_province(id: String) -> ProvinceDef:
	for p in provinces:
		if p.id == id:
			return p
	return null


func find_faction(id: String) -> FactionDef:
	for f in factions:
		if f.id == id:
			return f
	return null
