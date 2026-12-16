class_name FactionState
extends RefCounted
## Runtime state of one faction.

var definition: FactionDef
var is_player: bool
var gold: int
var food: int
var _generals_created := 0


func _init(def: FactionDef, player: bool) -> void:
	definition = def
	is_player = player
	gold = def.starting_gold
	food = def.starting_food


func name() -> String:
	return definition.display_name


func color() -> Color:
	return definition.color


func next_general_name() -> String:
	var names := definition.general_names
	var i := _generals_created
	_generals_created += 1
	if names.is_empty():
		return "General %d" % (i + 1)
	var round_ := i / names.size()
	return names[i % names.size()] if round_ == 0 else "%s %d" % [names[i % names.size()], round_ + 1]
