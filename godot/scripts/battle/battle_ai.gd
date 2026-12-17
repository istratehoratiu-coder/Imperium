class_name BattleAI
extends RefCounted
## Simple enemy commander: gives each class a sensible order, makes defenders advance once the enemy
## is close (or after a while; it only knows about enemies its regiments can see), and keeps the general behind the battle line, out of the fighting.

const THINK_INTERVAL := 1.0
const DEFENDER_ADVANCE_TIME := 120.0
const REFORM_SAFE_DISTANCE := 30.0 ## halt to re-form only with no enemy this close
const REFORM_UNTIL := 50.0 ## cohesion at which a halted regiment moves on
const MAX_REFORM_TIME := 12.0

var _sim: BattleSimulation
var _side: BattleSide
var _timer := 0.0
## Regiments halted to re-form their ranks (BattleUnit -> battle time they stopped).
var _reforming := {}


func _init(sim: BattleSimulation, side: BattleSide) -> void:
	_sim = sim
	_side = side


func assign_initial_orders() -> void:
	for u in _side.units:
		_sim.set_order(u, BattleSimulation.default_order(u, _side.is_attacker))


func update(dt: float) -> void:
	_timer -= dt
	if _timer > 0.0:
		return
	_timer = THINK_INTERVAL

	for u in _side.units:
		if not u.is_fighting() or u.is_general:
			continue
		if _reform(u):
			continue
		# Holding infantry goes forward when the enemy gets close, or when waiting has gone on too long.
		if u.order == BattleUnit.Order.HOLD and u.unit_class != UnitDef.UnitClass.MISSILE:
			var e := _sim.nearest_enemy(u)
			if (e != null and e.position.distance_to(u.position) < 45.0) or _sim.time > DEFENDER_ADVANCE_TIME:
				_sim.set_order(u, BattleUnit.Order.ATTACK)
		# Out of ammunition: missile troops join the melee.
		if u.order == BattleUnit.Order.SKIRMISH and u.missile_range > 0.0 and u.ammo == 0:
			_sim.set_order(u, BattleUnit.Order.ATTACK)

	_update_general()


## A disordered regiment out of contact halts to dress its ranks before going back in. Returns true while it does.
func _reform(u: BattleUnit) -> bool:
	if _reforming.has(u):
		var waited: float = _sim.time - _reforming[u]
		var e := _sim.nearest_enemy(u, REFORM_SAFE_DISTANCE * 0.5)
		if u.melee_opponent != null or u.cohesion >= REFORM_UNTIL or waited > MAX_REFORM_TIME or e != null:
			_reforming.erase(u)
			_sim.set_order(u, BattleSimulation.default_order(u, true))
			return false
		return true
	if u.melee_opponent == null and u.cohesion_band() == BattleUnit.Band.LOW and u.order != BattleUnit.Order.HOLD \
			and _sim.nearest_enemy(u, REFORM_SAFE_DISTANCE) == null:
		_reforming[u] = _sim.time
		_sim.set_order(u, BattleUnit.Order.HOLD)
		return true
	return false


func _update_general() -> void:
	var g := _side.general
	if g == null or not g.is_fighting() or g.melee_opponent != null:
		return

	var centre := Vector2.ZERO
	var count := 0
	for u in _side.units:
		if u.is_fighting() and not u.is_general:
			centre += u.position
			count += 1
	if count == 0:
		_sim.set_order(g, BattleUnit.Order.ATTACK) # last stand
		return

	# Stay behind the centre of our troops; step back if enemies come close.
	centre /= count
	var spot := centre - _side.forward * 30.0
	var threat := _sim.nearest_enemy(g, 25.0)
	if threat != null:
		spot = g.position + (g.position - threat.position).normalized() * 20.0
	if g.position.distance_to(spot) > 6.0:
		_sim.move_to(g, spot)
