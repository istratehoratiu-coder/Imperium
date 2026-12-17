class_name BattleUnit
extends RefCounted
## One regiment on the battlefield. Position is the centre of its formation on the ground plane (x, z):
## x to the right, z towards the enemy for the player (side 0 deploys at negative z).

enum Order {
	ATTACK,   ## go for the nearest (or chosen) enemy
	FLANK,    ## swing around to the enemy's side or rear, then charge
	SKIRMISH, ## keep distance: shoot and fall back when enemies come close
	HOLD,     ## stay put and fight whoever comes (defence bonus)
	MOVE_TO,  ## walk to a point, then hold
}

enum Status { READY, MOVING, MELEE, ROUTING, FLED, DEAD }

var id: int
var side: BattleSide
var source: UnitState ## campaign unit, null for the general's bodyguard
var definition: UnitDef
var is_general := false

var name: String
var unit_class: UnitDef.UnitClass
var max_men: int
var start_men: int
var men: int
var health_per_man: float
var attack: int
var defense: int
var base_morale: float
var morale: float
var speed: float
var missile_range: float
var ammo := 0
var fire_cooldown := 0.0
## When (battle time) and where the regiment last loosed a volley, for the throwing and shooting animations.
var last_shot_time := -100.0
var last_shot_at := Vector2.ZERO

var position := Vector2.ZERO
var forward := Vector2(0, 1)
var order: Order = Order.HOLD
var order_target: BattleUnit
var move_point := Vector2.ZERO

var status: Status = Status.READY
var melee_opponent: BattleUnit
var damage_taken := 0.0
var charge_time := 0.0
## Seconds left while the men turn round (about-face) before the regiment moves again.
var about_face_time := 0.0
var recent_movement := 0.0
var last_hit_time := -100.0
var flank_sign := 0
var flank_done := false
var flank_target: BattleUnit
var in_command_range := false
## Whether each side (by index) can see this unit right now. Always true for its own side.
var seen_by: Array[bool] = [true, true]
var near_general := false

var files := 8
var spacing := 1.1

## Player's choice for this order: run instead of walk.
var running := false
## Whether the unit actually ran during the last step (for charges, drawing and the HUD).
var is_running_now := false
## 0 (exhausted) to 100 (fresh). Running and fighting drain it, rest restores it.
var stamina := 100.0
## Waypoints still to walk for a drawn move order; move_point is the last one.
var path: Array[Vector2] = []


func can_run() -> bool:
	return stamina >= BattleSimulation.MIN_STAMINA_TO_RUN


## Combat effectiveness from fatigue: 1 when fresh, 0.6 when exhausted.
func fatigue_factor() -> float:
	return 0.6 + 0.4 * stamina / 100.0


func is_cavalry() -> bool:
	return unit_class == UnitDef.UnitClass.CAVALRY


func can_shoot() -> bool:
	return missile_range > 0.0 and ammo > 0


func is_active() -> bool:
	return status != Status.DEAD and status != Status.FLED


func is_fighting() -> bool:
	return is_active() and status != Status.ROUTING


func ranks() -> int:
	return maxi(1, ceili(men / float(files)))


func half_width() -> float:
	return files * spacing * 0.5


func half_depth() -> float:
	return ranks() * spacing * 0.5


func right() -> Vector2:
	return Vector2(forward.y, -forward.x)


func bonus_against(other: BattleUnit) -> float:
	return definition.attack_bonus_against(other.unit_class) if definition != null else 0.0
