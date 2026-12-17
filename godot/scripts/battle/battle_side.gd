class_name BattleSide
extends RefCounted

var index: int
var name: String
var color: Color
## Id of the faction (FactionDef.id) the side fights for, "" for independents: decides how its soldiers look.
var faction_id := ""
var is_player := false
var is_attacker := false
var defense_multiplier := 1.0
## Direction this side faces at the start (towards the enemy).
var forward := Vector2(0, 1)
## Z coordinate of this side's map edge, where routing units run to.
var edge_z := 0.0
var units: Array[BattleUnit] = []
var general: BattleUnit
var general_died := false
## Where enemy regiments were last seen (BattleUnit -> Vector2). Updated while they are in sight.
var last_known := {}


func general_alive() -> bool:
	return general != null and general.is_active() and general.status != BattleUnit.Status.ROUTING


func defeated() -> bool:
	for u in units:
		if u.is_fighting():
			return false
	return true


func men_alive() -> int:
	var total := 0
	for u in units:
		if u.is_active() and not u.is_general:
			total += u.men
	return total


func men_at_start() -> int:
	var total := 0
	for u in units:
		if not u.is_general:
			total += u.start_men
	return total
