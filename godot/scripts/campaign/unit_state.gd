class_name UnitState
extends RefCounted
## One regiment in an army. Men can drop below the definition's size (losses, starvation).

var definition: UnitDef
var men: int


func _init(def: UnitDef) -> void:
	definition = def
	men = def.men


func max_men() -> int:
	return definition.men
