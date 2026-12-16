class_name BattleAI
extends RefCounted
## Simple enemy commander: gives each class a sensible order, makes defenders advance once the enemy
## is close (or after a while; it only knows about enemies its regiments can see), and keeps the general behind the battle line, out of the fighting.

const THINK_INTERVAL := 1.0
const DEFENDER_ADVANCE_TIME := 120.0

var _sim: BattleSimulation
var _side: BattleSide
var _timer := 0.0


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
		# Holding infantry goes forward when the enemy gets close, or when waiting has gone on too long.
		if u.order == BattleUnit.Order.HOLD and u.unit_class != UnitDef.UnitClass.MISSILE:
			var e := _sim.nearest_enemy(u)
			if (e != null and e.position.distance_to(u.position) < 45.0) or _sim.time > DEFENDER_ADVANCE_TIME:
				_sim.set_order(u, BattleUnit.Order.ATTACK)
		# Out of ammunition: missile troops join the melee.
		if u.order == BattleUnit.Order.SKIRMISH and u.missile_range > 0.0 and u.ammo == 0:
			_sim.set_order(u, BattleUnit.Order.ATTACK)

	_update_general()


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
