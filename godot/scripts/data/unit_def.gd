class_name UnitDef
extends Resource
## One recruitable unit type (a regiment), e.g. Hastati or Numidian Cavalry.

## Broad unit role, used for the rock-paper-scissors bonuses.
enum UnitClass { LIGHT_INFANTRY, HEAVY_INFANTRY, SPEARMEN, MISSILE, CAVALRY }

@export var id: String
@export var display_name: String
@export_multiline var description: String
@export var unit_class: UnitClass = UnitClass.LIGHT_INFANTRY
## Placeholder colour used until we have real art.
@export var color := Color.WHITE

@export_group("Recruitment")
@export var recruit_cost := 400
@export var upkeep_per_turn := 100
## Building needed in a province to recruit this unit. Null = always available.
@export var required_building: BuildingDef

@export_group("Combat")
@export_range(1, 500) var men := 120
## Hit points of each soldier.
@export_range(1, 100) var health_per_man := 10
@export var attack := 10
@export var defense := 10
## Morale 0-100: when it breaks, the unit routs.
@export_range(0, 100) var morale := 60
## Drill and training 0-100: how well the men keep together as one body (cohesion). Sets how far cohesion can
## fall (its floor) and how fast the ranks re-form. Drilled professionals are high, tribal warbands low.
@export_range(0, 100) var discipline := 50
## Battlefield movement speed (units per second).
@export var speed := 2.0
## 0 = melee only.
@export var missile_range := 0.0
## UnitClass -> extra attack when fighting units of that class.
@export var bonuses: Dictionary = {}


func attack_bonus_against(target: UnitClass) -> int:
	return int(bonuses.get(target, 0))


func is_ranged() -> bool:
	return missile_range > 0.0


static func class_name_ro(c: UnitClass) -> String:
	match c:
		UnitClass.LIGHT_INFANTRY: return "Infanterie ușoară"
		UnitClass.HEAVY_INFANTRY: return "Infanterie grea"
		UnitClass.SPEARMEN: return "Lăncieri"
		UnitClass.MISSILE: return "Trăgători"
		UnitClass.CAVALRY: return "Cavalerie"
	return str(c)
