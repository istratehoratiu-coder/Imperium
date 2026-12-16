class_name FactionDef
extends Resource
## A playable / AI faction, e.g. Rome, Carthage or the Gauls.

@export var id: String
@export var display_name: String
@export_multiline var description: String
@export var color := Color.RED

@export_group("Start")
@export var starting_gold := 2000
@export var starting_food := 0

@export_group("Army")
## Units this faction can recruit (still subject to each unit's required building).
@export var roster: Array[UnitDef] = []
## Units given to the faction's first army at the start of the campaign.
@export var starting_army: Array[UnitDef] = []
## Names given, in order, to the generals of new armies.
@export var general_names: PackedStringArray = []
