class_name ProvinceDef
extends Resource
## Static description of one province on the campaign map.

## Unique key, used by neighbour links. Lowercase, no spaces.
@export var id: String
@export var display_name: String
@export var settlement_name: String
@export var is_capital := false
## Settlement position: x = longitude (east), y = latitude (north).
@export var map_position: Vector2
## Centre the region's territory grows from (longitude, latitude). Usually inland, unlike a coastal city.
@export var region_center: Vector2
## Faction that owns it when the campaign starts. Null = independent.
@export var start_owner: FactionDef

@export_group("Economy")
@export var base_gold := 100
@export var base_food := 3
## How many base buildings fit in the settlement. Capitals get +2. Upgrades don't use extra slots.
@export var building_slots := 3
@export var starting_buildings: Array[BuildingDef] = []

## Ids of provinces an army can move to from here. Links are treated as two-way.
@export var neighbors: PackedStringArray = []
