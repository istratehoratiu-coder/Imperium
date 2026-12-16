class_name BuildingDef
extends Resource
## A building that can be constructed in a province's settlement.

@export var id: String
@export var display_name: String
@export_multiline var description: String

@export_group("Construction")
@export var cost := 500
@export_range(1, 20) var build_turns := 2
## Upgrade chain: this building can only be built where `requires` stands, and replaces it when finished.
## Null = base building.
@export var requires: BuildingDef

@export_group("Effects per turn")
@export var gold_per_turn := 0
@export var food_per_turn := 0
## Extra unit recruitment slots per turn in this province.
@export var recruit_slots := 0
