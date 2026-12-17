class_name BattleTypes
extends RefCounted
## Hand-off between the campaign and the battle screen. The campaign fills a Request and gets an Outcome
## back. The battle never edits campaign state directly: it reports survivors and the campaign applies them.

class SideRequest:
	var faction: FactionState
	var general_name: String
	var units: Array[UnitState] = []
	var is_player := false


class Request:
	var location: String
	var attacker: SideRequest
	var defender: SideRequest
	var defender_home_bonus := false
	## Seed for the battlefield's hills and woods; -1 picks a random field.
	var terrain_seed := -1


class Outcome:
	var attacker_won := false
	var player_retreated := false
	## UnitState -> men left. Units missing from the map were wiped out.
	var survivors := {}
