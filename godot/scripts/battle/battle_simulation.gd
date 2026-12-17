class_name BattleSimulation
extends RefCounted
## The battle rules. Runs in fixed steps; knows nothing about rendering or input.
## Side 0 is always the player and deploys at the bottom (negative z), facing +z.

# ---- tuning ----------------------------------------------------------------
const FIELD_HALF_WIDTH := 220.0
const FIELD_HALF_DEPTH := 180.0
const DEPLOY_FRONT := 80.0 ## deployment zone: |z| between DEPLOY_FRONT and DEPLOY_BACK
const DEPLOY_BACK := 164.0
const DEPLOY_HALF_WIDTH := 200.0
const COMMAND_RADIUS := 45.0
const TIME_LIMIT := 1200.0 ## seconds of battle; then the defender holds the field

# Terrain: line of sight and missile range
const SIGHT_RANGE := 230.0 ## farthest a regiment can make out an enemy, given a clear line of sight
const SPOT_RANGE := 12.0 ## enemies this close are always seen, woods or not
const VISIBILITY_INTERVAL := 0.5
const MAX_OBSERVERS := 6 ## nearest friendly regiments checked for line of sight to each enemy
const RANGE_PER_HEIGHT := 0.025 ## missile range gained (or lost) per unit of height above (below) the target
const MIN_RANGE_FACTOR := 0.75
const MAX_RANGE_FACTOR := 1.5

const SPEED_SCALE := 1.6
const RANGE_SCALE := 4.0
const MELEE_RATE := 0.6 ## damage per front-rank fighter per second, scaled by att/(att+def)
const RANGED_RATE := 0.7 ## damage per shooter per volley
const VOLLEY_COOLDOWN := 4.0
const STARTING_AMMO := 12
const CHARGE_DURATION := 3.0
# Being caught in the flank or rear: a morale shock when the attack lands, then a steady drain while it goes on.
const FLANK_SHOCK := 12.0
const REAR_SHOCK := 20.0
const FLANK_DRAIN := 4.0 ## morale per second
const REAR_DRAIN := 8.0
const ROUT_AT_STRENGTH := 0.12

# Pace and stamina
const MIN_STAMINA_TO_RUN := 15.0
const RUN_MULTIPLIER := 1.7
const CHARGE_DISTANCE := 30.0 ## attackers break into a run this close to their target
const RUN_DRAIN := 3.2 ## stamina per second while running
const MELEE_DRAIN := 1.2
const WALK_RECOVERY := 0.4
const REST_RECOVERY := 2.0

# Turning. A block of men can't spin like a plank: its flanks would have to sprint. The turn rate is capped so the
# flanks of a regiment pivoting on its centre never walk faster than WHEEL_FLANK_SHARE of its pace, and a regiment
# turning on the move slows down so its inner flank marks time while the outer one keeps pace, as in a real wheel.
# Turns sharper than ABOUT_FACE_ANGLE are made by every man turning round where he stands instead.
const MAX_TURN_RATE := 2.0944 ## 120 degrees a second, for small units
const WHEEL_FLANK_SHARE := 0.5
const ABOUT_FACE_ANGLE := 2.0944 ## 120 degrees
const ABOUT_FACE_TIME := 1.2 ## seconds the men need to turn round and dress their ranks
const MAX_OBLIQUE := 0.6 ## radians a marching regiment may drift off its facing (oblique step) while it wheels

# Cohesion: how much the men act as one body (0-100, BattleUnit.cohesion). Losses per second unless noted.
const COHESION_WALK_DRAIN := 0.5
const COHESION_RUN_DRAIN := 2.5
const COHESION_TURN_DRAIN := 8.0 ## per radian wheeled on the move
const COHESION_ABOUT_FACE := 10.0 ## once, when the men turn round
const COHESION_WOODS_DRAIN := 4.0 ## at full forest density, while moving
const COHESION_CLIMB_DRAIN := 3.0 ## per unit of height climbed
const COHESION_MISSILE_HIT := 4.0 ## once per volley that lands on the unit
const COHESION_MELEE_DRAIN := 0.6
const COHESION_REFORM := 2.0 ## per second when standing, plus discipline * COHESION_REFORM_PER_DISCIPLINE
const COHESION_REFORM_PER_DISCIPLINE := 0.06
const COHESION_REFORM_NEAR_GENERAL := 1.5 ## officers and musicians near the general dress the ranks faster
const LOW_COHESION_CHARGE := 1.3 ## damage from a charge that hits a disordered (low-cohesion) unit
# Pushing in melee: the heavier body (men in the front ranks x cohesion) slowly drives the lighter one back.
const PUSH_START_RATIO := 1.3
const PUSH_STOP_RATIO := 1.15
const PUSH_SPEED := 0.8 ## units per second at a 2:1 weight advantage
const PUSH_MORALE := 5.0 ## gained by the pusher and lost by the pushed, once when a push starts
const CAVALRY_WEIGHT := 2.5 ## a horseman weighs this many foot soldiers
# Rout: units that broke with their ranks still (fairly) closed rally if not pursued; a mob is shattered for good.
const RALLY_TIME_SHORT := 10.0
const RALLY_TIME_LONG := 20.0
const PURSUIT_RADIUS := 25.0 ## an enemy this close keeps a broken unit running
const RALLY_MORALE := 35.0

const Order := BattleUnit.Order
const Status := BattleUnit.Status


## A volley of missiles in flight, for the renderer.
class Volley:
	var from: Vector2
	var to: Vector2
	var time: float
	var count: int
	var shooter_seen := true ## whether the player could see who shot it


var sides: Array[BattleSide] = []
var units: Array[BattleUnit] = []
var volleys: Array[Volley] = []
var log: Array[String] = []
var location: String
var time := 0.0
var is_over := false
var winner: BattleSide
var player_retreated := false
var rng := RandomNumberGenerator.new()
var terrain: BattleTerrain

var _enemy_ai: BattleAI
var _next_id := 1
var _visibility_timer := 0.0


func player() -> BattleSide:
	return sides[0]


func enemy() -> BattleSide:
	return sides[1]


func _init(request: BattleTypes.Request) -> void:
	location = request.location
	rng.randomize()

	# Player always side 0 (bottom). If neither side is the player (shouldn't happen), the attacker takes that slot.
	var attacker_is_player := request.attacker.is_player or not request.defender.is_player
	var bottom := request.attacker if attacker_is_player else request.defender
	var top := request.defender if attacker_is_player else request.attacker

	sides.append(_create_side(0, bottom, attacker_is_player, Vector2(0, 1), -FIELD_HALF_DEPTH - 5.0))
	sides.append(_create_side(1, top, not attacker_is_player, Vector2(0, -1), FIELD_HALF_DEPTH + 5.0))

	if request.defender_home_bonus:
		for s in sides:
			if not s.is_attacker:
				s.defense_multiplier = 1.1

	# Hills anywhere; woods kept out of the middle of each deployment zone so the armies start in the open.
	var depth := DEPLOY_BACK - DEPLOY_FRONT + 6.0
	var keep_clear: Array[Rect2] = [
		Rect2(-120.0, DEPLOY_FRONT - 6.0, 240.0, depth),
		Rect2(-120.0, -DEPLOY_BACK, 240.0, depth)]
	var terrain_seed := request.terrain_seed if request.terrain_seed >= 0 else rng.randi()
	terrain = BattleTerrain.new(FIELD_HALF_WIDTH, FIELD_HALF_DEPTH, terrain_seed, keep_clear)

	for s in sides:
		_auto_deploy(s)
	_enemy_ai = BattleAI.new(self, enemy())
	_enemy_ai.assign_initial_orders()
	# The player's regiments stand where they deploy until given an order.
	for u in player().units:
		u.order = Order.HOLD
	update_visibility()


func _create_side(index: int, r: BattleTypes.SideRequest, attacker: bool, fwd: Vector2, edge: float) -> BattleSide:
	var side := BattleSide.new()
	side.index = index
	side.name = CampaignState.owner_name(r.faction)
	side.color = CampaignState.owner_color(r.faction)
	side.faction_id = r.faction.definition.id if r.faction != null else ""
	side.is_player = index == 0
	side.is_attacker = attacker
	side.forward = fwd
	side.edge_z = edge
	for source in r.units:
		if source != null and source.men > 0:
			_add_unit(side, _create_unit(side, source))
	side.general = _create_general(side, r.general_name)
	_add_unit(side, side.general)
	return side


func _add_unit(side: BattleSide, unit: BattleUnit) -> void:
	side.units.append(unit)
	units.append(unit)


func _create_unit(side: BattleSide, source: UnitState) -> BattleUnit:
	var d := source.definition
	var u := BattleUnit.new()
	u.id = _next_id
	_next_id += 1
	u.side = side
	u.source = source
	u.definition = d
	u.name = d.display_name
	u.unit_class = d.unit_class
	u.max_men = d.men
	u.start_men = source.men
	u.men = source.men
	u.health_per_man = d.health_per_man
	u.attack = d.attack
	u.defense = d.defense
	u.base_morale = d.morale
	u.morale = d.morale
	u.discipline = d.discipline
	u.speed = d.speed * SPEED_SCALE
	u.missile_range = d.missile_range * RANGE_SCALE
	u.ammo = STARTING_AMMO if d.missile_range > 0.0 else 0
	u.forward = side.forward
	_set_formation(u)
	return u


func _create_general(side: BattleSide, general_name: String) -> BattleUnit:
	var u := BattleUnit.new()
	u.id = _next_id
	_next_id += 1
	u.side = side
	u.is_general = true
	u.name = "General" if general_name.is_empty() else general_name
	u.unit_class = UnitDef.UnitClass.CAVALRY
	u.max_men = 30
	u.start_men = 30
	u.men = 30
	u.health_per_man = 16.0
	u.attack = 14
	u.defense = 14
	u.base_morale = 95
	u.morale = 95
	u.discipline = 85
	u.speed = 4.5 * SPEED_SCALE
	u.missile_range = 0.0
	u.forward = side.forward
	u.order = Order.HOLD
	_set_formation(u)
	return u


static func _set_formation(u: BattleUnit) -> void:
	if u.is_cavalry():
		u.spacing = 2.0
		u.files = clampi(roundi(sqrt(u.max_men * 2.5)), 6, 16)
	else:
		u.spacing = 1.1
		u.files = clampi(roundi(sqrt(u.max_men * 3.0)), 8, 26)


# ------------------------------------------------------------------ deployment

static func side_sign(side: BattleSide) -> float:
	return -1.0 if side.index == 0 else 1.0


## Default layout: missile troops in front, infantry in one or two lines, cavalry on the wings, general behind.
func _auto_deploy(side: BattleSide) -> void:
	var s := side_sign(side)
	var missile: Array[BattleUnit] = []
	var cavalry: Array[BattleUnit] = []
	var infantry: Array[BattleUnit] = []
	for u in side.units:
		if u.is_general:
			continue
		if u.unit_class == UnitDef.UnitClass.MISSILE:
			missile.append(u)
		elif u.unit_class == UnitDef.UnitClass.CAVALRY:
			cavalry.append(u)
		else:
			infantry.append(u)
	# Light troops in front of the heavy ones; stable sort keeps the army order otherwise.
	var light := infantry.filter(func(u: BattleUnit) -> bool: return u.unit_class != UnitDef.UnitClass.HEAVY_INFANTRY)
	var heavy := infantry.filter(func(u: BattleUnit) -> bool: return u.unit_class == UnitDef.UnitClass.HEAVY_INFANTRY)
	infantry.assign(light + heavy)

	# Split infantry into two lines if one would be too wide.
	var line1: Array[BattleUnit] = []
	var line2: Array[BattleUnit] = []
	var width := 0.0
	for u in infantry:
		var w := u.half_width() * 2.0 + 4.0
		if width + w > 150.0:
			line2.append(u)
		else:
			line1.append(u)
			width += w

	_place_line(missile, s * (DEPLOY_FRONT + 4.0))
	var line1_z := s * (DEPLOY_FRONT + 16.0)
	var line1_width := _place_line(line1, line1_z)
	_place_line(line2, s * (DEPLOY_FRONT + 30.0))

	# Cavalry alternates left and right wings beside the main line.
	var left := -line1_width * 0.5 - 6.0
	var right := line1_width * 0.5 + 6.0
	for i in cavalry.size():
		var u := cavalry[i]
		if i % 2 == 0:
			u.position = Vector2(maxf(-DEPLOY_HALF_WIDTH + u.half_width(), left - u.half_width()), line1_z)
			left -= u.half_width() * 2.0 + 4.0
		else:
			u.position = Vector2(minf(DEPLOY_HALF_WIDTH - u.half_width(), right + u.half_width()), line1_z)
			right += u.half_width() * 2.0 + 4.0

	side.general.position = Vector2(0.0, s * (DEPLOY_FRONT + 42.0))
	for u in side.units:
		u.position = clamp_to_deploy_zone(side, u, u.position)
		u.move_point = u.position


static func _place_line(line: Array[BattleUnit], z: float) -> float:
	const GAP := 4.0
	var total := GAP * maxi(0, line.size() - 1)
	for u in line:
		total += u.half_width() * 2.0
	var x := -total * 0.5
	for u in line:
		u.position = Vector2(x + u.half_width(), z)
		x += u.half_width() * 2.0 + GAP
	return total


static func clamp_to_deploy_zone(side: BattleSide, u: BattleUnit, p: Vector2) -> Vector2:
	var s := side_sign(side)
	var z_min := minf(s * DEPLOY_FRONT, s * DEPLOY_BACK) + u.half_depth()
	var z_max := maxf(s * DEPLOY_FRONT, s * DEPLOY_BACK) - u.half_depth()
	return Vector2(
		clampf(p.x, -DEPLOY_HALF_WIDTH + u.half_width(), DEPLOY_HALF_WIDTH - u.half_width()),
		clampf(p.y, z_min, z_max))


static func default_order(u: BattleUnit, attacker: bool) -> BattleUnit.Order:
	if u.is_general:
		return Order.HOLD
	if u.unit_class == UnitDef.UnitClass.MISSILE:
		return Order.SKIRMISH
	if u.unit_class == UnitDef.UnitClass.CAVALRY:
		return Order.FLANK
	return Order.ATTACK if attacker else Order.HOLD


# ------------------------------------------------------------------ commands

## Can the player give this unit a new order right now? Any of his regiments still fighting can be commanded; the
## general's presence only steadies their morale.
func is_commandable(u: BattleUnit) -> bool:
	return u != null and u.side == player() and u.is_fighting()


func set_order(u: BattleUnit, order: BattleUnit.Order, target: BattleUnit = null) -> void:
	u.order = order
	u.order_target = target
	u.path.clear()
	u.flank_done = false
	u.flank_sign = 0
	u.flank_target = null
	u.final_facing = Vector2.ZERO
	if order == Order.HOLD:
		u.move_point = u.position


## Walk to a point and hold there; with a facing, turn to face that way on arrival (and keep it while holding).
func move_to(u: BattleUnit, point: Vector2, facing := Vector2.ZERO) -> void:
	set_order(u, Order.MOVE_TO)
	u.move_point = clamp_to_field(point)
	u.final_facing = facing.normalized()


## Move along a drawn path (at least one point). The unit holds at the last point.
func move_along(u: BattleUnit, points: Array[Vector2], facing := Vector2.ZERO) -> void:
	set_order(u, Order.MOVE_TO)
	u.final_facing = facing.normalized()
	for p in points:
		u.path.append(clamp_to_field(p))
	u.move_point = u.path[u.path.size() - 1]


## The player gives up: every unit routs and the battle ends as a defeat.
func retreat() -> void:
	if is_over:
		return
	for u in player().units:
		if u.is_fighting():
			u.status = Status.ROUTING
			u.rout_kind = BattleUnit.RoutKind.SHATTERED
	player_retreated = true
	_end(enemy())


# ------------------------------------------------------------------ simulation step

func tick(dt: float) -> void:
	if is_over:
		return
	time += dt

	_update_command_ranges()
	_visibility_timer -= dt
	if _visibility_timer <= 0.0:
		_visibility_timer = VISIBILITY_INTERVAL
		update_visibility()
	_enemy_ai.update(dt)

	for u in units:
		if u.is_active():
			_update_unit(u, dt)
	for u in units:
		if u.is_fighting() and u.melee_opponent != null:
			_apply_melee(u, dt)
	_update_pushing(dt)
	for u in units:
		if u.is_fighting():
			_update_shooting(u, dt)

	_update_morale(dt)
	_separate(dt)
	volleys.assign(volleys.filter(func(v: Volley) -> bool: return time - v.time <= 2.0))

	if player().defeated():
		_end(enemy())
	elif enemy().defeated():
		_end(player())
	elif time >= TIME_LIMIT:
		_end(sides[0] if not sides[0].is_attacker else sides[1])


func _end(w: BattleSide) -> void:
	is_over = true
	winner = w


func _update_command_ranges() -> void:
	for u in units:
		var g := u.side.general
		var alive := u.side.general_alive()
		u.near_general = alive and not u.is_general and u.position.distance_to(g.position) <= COMMAND_RADIUS
		u.in_command_range = alive if u.is_general else u.near_general


func _update_unit(u: BattleUnit, dt: float) -> void:
	u.charge_time = maxf(0.0, u.charge_time - dt)
	u.about_face_time = maxf(0.0, u.about_face_time - dt)
	u.recent_movement *= exp(-dt)

	if u.status == Status.ROUTING:
		var flee := Vector2(u.position.x, u.side.edge_z)
		u.is_running_now = true # panic: runs regardless of fatigue
		_step(u, flee, dt, RUN_MULTIPLIER * 0.9, true)
		_update_stamina(u, dt, true)
		if absf(u.position.y) >= FIELD_HALF_DEPTH:
			u.status = Status.FLED
		elif u.rout_kind != BattleUnit.RoutKind.SHATTERED and time >= u.rally_time:
			if _pursuer(u) == null:
				_rally(u)
			else:
				u.rally_time = time + 2.0 # chased: keeps running a while longer
		return

	# Keep fighting the current opponent while still in contact; otherwise look for a new one.
	if u.melee_opponent != null and (not u.melee_opponent.is_fighting() or not overlaps(u, u.melee_opponent, 1.5)):
		u.melee_opponent = null
	if u.melee_opponent == null:
		var contact := _find_contact(u)
		if contact != null:
			_enter_melee(u, contact)
	if u.melee_opponent != null:
		u.status = Status.MELEE
		u.is_running_now = false
		u.stamina = maxf(0.0, u.stamina - MELEE_DRAIN * dt)
		lose_cohesion(u, COHESION_MELEE_DRAIN * dt)
		_face(u, u.melee_opponent.position - u.position, dt)
		return

	if u.about_face_time > 0.0:
		# The men are turning round: stand while they do.
		u.is_running_now = false
		u.status = Status.READY
		_update_stamina(u, dt, false)
		return

	var has_destination := false
	var destination := Vector2.ZERO
	var speed_factor := 1.0
	var charge := false # close enough to the target to break into a run
	var face_movement := true
	var face_target: BattleUnit = null

	match u.order:
		Order.ATTACK:
			var t := _valid_target(u.order_target, u.side)
			if t == null:
				t = nearest_enemy(u)
			if t != null:
				var dist := u.position.distance_to(t.position)
				if u.can_shoot() and dist <= effective_range(u, t) * 0.85:
					face_target = t
				else:
					has_destination = true
					destination = t.position
					charge = dist < CHARGE_DISTANCE + t.half_depth()
			else:
				# No enemy in sight: go where one was last seen, or advance towards the enemy's side.
				has_destination = true
				destination = _search_point(u)
		Order.FLANK:
			var t := _valid_target(u.order_target, u.side)
			if t == null:
				t = nearest_enemy(u)
			if t == null:
				has_destination = true
				destination = _search_point(u)
			else:
				if t != u.flank_target:
					u.flank_target = t
					u.flank_done = false
					u.flank_sign = 0
				if not u.flank_done:
					if u.flank_sign == 0:
						u.flank_sign = 1 if (u.position - t.position).dot(t.right()) >= 0.0 else -1
					var flank_point := t.position + t.right() * (u.flank_sign * (t.half_width() + u.half_width() + 14.0)) \
						- t.forward * (t.half_depth() + 6.0)
					flank_point = clamp_to_field(flank_point)
					if u.position.distance_to(flank_point) < 6.0 \
							or (t.status == Status.MELEE and u.position.distance_to(t.position) < 30.0):
						u.flank_done = true
					else:
						has_destination = true
						destination = flank_point
				if u.flank_done:
					has_destination = true
					destination = t.position
					charge = u.position.distance_to(t.position) < CHARGE_DISTANCE + t.half_depth()
		Order.SKIRMISH:
			var e := nearest_enemy(u)
			if e != null:
				var d := u.position.distance_to(e.position)
				var shooter := u.can_shoot()
				var reach := effective_range(u, e)
				var too_close := reach * 0.55 if shooter else 30.0
				var too_far := reach * 0.9 if shooter else 45.0
				if d < too_close:
					# Fall back, facing the enemy, towards our own side.
					var away := (u.position - e.position).normalized() + Vector2(0.0, side_sign(u.side)) * 0.5
					has_destination = true
					destination = clamp_to_field(u.position + away.normalized() * 10.0)
					charge = true # skirmishers run to keep their distance
					face_movement = false
					face_target = e
				elif d > too_far:
					has_destination = true
					destination = e.position
				else:
					face_target = e
		Order.MOVE_TO:
			while u.path.size() > 1 and u.position.distance_to(u.path[0]) < 2.0:
				u.path.remove_at(0)
			if u.position.distance_to(u.move_point) < 1.5:
				u.order = Order.HOLD
				u.path.clear()
			else:
				has_destination = true
				destination = u.path[0] if not u.path.is_empty() else u.move_point
		Order.HOLD:
			if u.position.distance_to(u.move_point) > 2.0:
				has_destination = true
				destination = u.move_point
			elif u.final_facing == Vector2.ZERO:
				face_target = nearest_enemy(u, 70.0)

	if has_destination:
		# Run when ordered to, or for the final charge; never when exhausted.
		u.is_running_now = (u.running or charge) and u.can_run()
		if u.is_running_now:
			speed_factor *= RUN_MULTIPLIER
		elif u.stamina < 30.0:
			speed_factor *= 0.85
		if not face_movement and face_target != null:
			_face(u, face_target.position - u.position, dt, u.speed * speed_factor)
		var before := u.position
		_step(u, destination, dt, speed_factor, face_movement)
		u.status = Status.MOVING
		_update_stamina(u, dt, true)
		_march_cohesion(u, before, dt)
	else:
		u.is_running_now = false
		if face_target != null:
			_face(u, face_target.position - u.position, dt, u.speed)
		elif u.order == Order.HOLD and u.final_facing != Vector2.ZERO:
			_face(u, u.final_facing, dt, u.speed) # the facing the player ordered
		u.status = Status.READY
		_update_stamina(u, dt, false)
		reform_cohesion(u, dt)


## Marching loosens the ranks, running more so; woods and climbing break them up further.
func _march_cohesion(u: BattleUnit, before: Vector2, dt: float) -> void:
	var moved := u.position.distance_to(before)
	if moved < 0.001:
		return
	var loss := (COHESION_RUN_DRAIN if u.is_running_now else COHESION_WALK_DRAIN) * dt
	if terrain != null:
		loss += COHESION_WOODS_DRAIN * clampf(terrain.forest_at(u.position), 0.0, 1.0) * dt
		loss += COHESION_CLIMB_DRAIN * maxf(0.0, terrain.height_at(u.position) - terrain.height_at(before))
	lose_cohesion(u, loss)


## Standing still out of melee, the men dress their ranks: faster with good drill and near the general.
static func reform_cohesion(u: BattleUnit, dt: float) -> void:
	var rate := COHESION_REFORM + u.discipline * COHESION_REFORM_PER_DISCIPLINE
	if u.near_general:
		rate *= COHESION_REFORM_NEAR_GENERAL
	u.cohesion = minf(100.0, u.cohesion + rate * dt)


## Takes cohesion away, never below the unit's floor (a unit already under it, e.g. just rallied, stays where it is).
static func lose_cohesion(u: BattleUnit, amount: float) -> void:
	u.cohesion = maxf(minf(u.cohesion, u.cohesion_floor()), u.cohesion - amount)


func _update_stamina(u: BattleUnit, dt: float, moved: bool) -> void:
	var change := -RUN_DRAIN if u.is_running_now else (WALK_RECOVERY if moved else REST_RECOVERY)
	u.stamina = clampf(u.stamina + change * dt, 0.0, 100.0)


func _step(u: BattleUnit, destination: Vector2, dt: float, speed_factor: float, face_movement: bool) -> void:
	var delta := destination - u.position
	var dist := delta.length()
	if dist < 0.05:
		return
	var pace := u.speed * speed_factor
	var dir := delta / dist
	# Close to the spot (or ordered to keep facing elsewhere): shuffle straight there without wheeling.
	if face_movement and dist > u.half_depth() + 3.0:
		var turned := _face(u, delta, dt, pace)
		if u.about_face_time > 0.0:
			return # turning round first
		# Wheel: march along the facing (with a little oblique drift), slowed by the turn so the inner flank holds.
		var off := u.forward.angle_to(dir)
		dir = u.forward.rotated(clampf(off, -MAX_OBLIQUE, MAX_OBLIQUE))
		pace = maxf(pace * 0.3, pace - u.half_width() * absf(turned) / maxf(dt, 0.0001))
	var step := minf(dist, pace * dt)
	u.position = clamp_to_field(u.position + dir * step)
	u.recent_movement += step


## How fast (radians a second) the regiment can wheel at this pace without its flanks outrunning it.
static func turn_rate(u: BattleUnit, pace: float) -> float:
	return minf(MAX_TURN_RATE, pace * WHEEL_FLANK_SHARE / maxf(1.0, u.half_width()))


## Turns the regiment towards a direction and returns the angle turned. With a pace, the turn is a wheel limited by
## turn_rate(), and a turn sharper than ABOUT_FACE_ANGLE becomes an about-face; without one (in melee, where the men
## simply turn to meet the threat) the old quick turn applies.
static func _face(u: BattleUnit, direction: Vector2, dt: float, pace := -1.0) -> float:
	if direction.length_squared() < 0.001:
		return 0.0
	var angle := u.forward.angle_to(direction.normalized())
	if pace > 0.0 and absf(angle) > ABOUT_FACE_ANGLE:
		u.forward = direction.normalized()
		u.about_face_time = ABOUT_FACE_TIME
		lose_cohesion(u, COHESION_ABOUT_FACE)
		return 0.0
	var max_turn := (turn_rate(u, pace) if pace > 0.0 else MAX_TURN_RATE) * dt
	var turned := clampf(angle, -max_turn, max_turn)
	u.forward = u.forward.rotated(turned).normalized()
	if pace > 0.0:
		lose_cohesion(u, absf(turned) * COHESION_TURN_DRAIN)
	return turned


func _enter_melee(u: BattleUnit, e: BattleUnit) -> void:
	u.melee_opponent = e
	if u.is_running_now:
		u.charge_time = CHARGE_DURATION # came in running: charge bonus
	# Hit from the side or behind: the men are shaken.
	var facing := attack_facing(u, e)
	if facing < -0.5:
		e.morale -= REAR_SHOCK
	elif facing < 0.5:
		e.morale -= FLANK_SHOCK
	if e.melee_opponent == null:
		e.melee_opponent = u


## Where an attack comes from, seen by the target: 1 straight ahead, 0 from the side, -1 from behind.
static func attack_facing(attacker: BattleUnit, target: BattleUnit) -> float:
	return target.forward.dot((attacker.position - target.position).normalized())


func _find_contact(u: BattleUnit) -> BattleUnit:
	var best: BattleUnit = null
	var best_dist := INF
	for e in units:
		if e.side == u.side or not e.is_fighting():
			continue
		if not overlaps(u, e, 0.8):
			continue
		var d := u.position.distance_squared_to(e.position)
		if d < best_dist:
			best_dist = d
			best = e
	return best


# ------------------------------------------------------------------ combat

func _apply_melee(a: BattleUnit, dt: float) -> void:
	var o := a.melee_opponent
	var fighters := mini(a.men, a.files * (1 if a.is_cavalry() else 2))
	var charge := (10.0 if a.is_cavalry() else 4.0) if a.charge_time > 0.0 else 0.0
	# Disordered men fight worse and guard each other worse.
	var att := (a.attack + a.bonus_against(o) + charge) * a.fatigue_factor() * a.cohesion_factor()
	var def := o.defense * o.side.defense_multiplier * o.fatigue_factor() * o.cohesion_factor() \
		* (1.2 if o.order == Order.HOLD and o.recent_movement < 1.0 else 1.0)

	# Hits on the flank or rear hurt more and shake morale.
	var facing := attack_facing(a, o)
	var angle := 1.0 if facing > 0.5 else (1.6 if facing > -0.5 else 2.2)
	# A charge into loose ranks goes deep.
	var shock := LOW_COHESION_CHARGE if charge > 0.0 and o.cohesion_band() == BattleUnit.Band.LOW else 1.0

	_damage(o, fighters * MELEE_RATE * att / (att + def) * angle * shock * dt)
	if angle > 1.0:
		o.morale -= (REAR_DRAIN if angle > 2.0 else FLANK_DRAIN) * dt


func _update_shooting(u: BattleUnit, dt: float) -> void:
	if not u.can_shoot() or u.melee_opponent != null:
		return
	u.fire_cooldown -= dt
	if u.fire_cooldown > 0.0:
		return

	var target := _valid_target(u.order_target, u.side)
	if target == null or u.position.distance_to(target.position) > effective_range(u, target) \
			or _engaged_with_friend(target, u.side):
		target = _nearest_in_range(u)
	if target == null:
		return

	u.fire_cooldown = VOLLEY_COOLDOWN
	u.ammo -= 1
	u.last_shot_time = time
	u.last_shot_at = target.position
	var att := u.attack + u.bonus_against(target)
	var def := target.defense * 0.6 * target.side.defense_multiplier
	_damage(target, u.men * RANGED_RATE * att / (att + def))
	lose_cohesion(target, COHESION_MISSILE_HIT)
	var v := Volley.new()
	v.from = u.position
	v.to = target.position
	v.time = time
	v.count = clampi(u.men / 6, 4, 20)
	v.shooter_seen = can_see(player(), u)
	volleys.append(v)


func _engaged_with_friend(e: BattleUnit, friends: BattleSide) -> bool:
	return e.melee_opponent != null and e.melee_opponent.side == friends


func _damage(u: BattleUnit, hp: float) -> void:
	u.last_hit_time = time
	u.damage_taken += hp
	var kills := floori(u.damage_taken / u.health_per_man)
	if kills <= 0:
		return
	kills = mini(kills, u.men)
	u.men -= kills
	u.damage_taken -= kills * u.health_per_man
	u.morale -= kills / float(u.max_men) * 100.0 * 0.9 * (0.75 if u.near_general else 1.0)

	if u.men <= 0:
		u.men = 0
		u.status = Status.DEAD
		_disengage(u)
		if u.is_general:
			_on_general_died(u.side)


func _on_general_died(side: BattleSide) -> void:
	side.general_died = true
	log.append("Generalul %s a căzut!" % side.general.name)
	for u in side.units:
		u.morale -= 25.0


func _update_morale(dt: float) -> void:
	for u in units:
		if not u.is_fighting():
			continue
		var calm := u.melee_opponent == null and time - u.last_hit_time > 4.0
		if calm:
			var cap := u.base_morale + (10.0 if u.near_general else 0.0)
			u.morale = minf(cap, u.morale + (1.0 + (1.5 if u.near_general else 0.0)) * dt)
		if u.morale <= 0.0 or u.men <= u.max_men * ROUT_AT_STRENGTH:
			_rout(u)


func _rout(u: BattleUnit) -> void:
	# How it ends depends on how well the men still held together when they broke. A general's flight is final.
	var band := u.cohesion_band()
	if u.is_general or band == BattleUnit.Band.LOW:
		u.rout_kind = BattleUnit.RoutKind.SHATTERED
	elif band == BattleUnit.Band.HIGH:
		u.rout_kind = BattleUnit.RoutKind.BROKEN_SHORT
		u.rally_time = time + RALLY_TIME_SHORT
	else:
		u.rout_kind = BattleUnit.RoutKind.BROKEN_LONG
		u.rally_time = time + RALLY_TIME_LONG
	u.status = Status.ROUTING
	u.morale = 0.0
	u.cohesion = minf(u.cohesion, u.cohesion_floor())
	u.pushing = false
	u.pushed_back = false
	_disengage(u)
	if u.is_general:
		log.append("Generalul %s fuge de pe câmp!" % u.name)
	elif u.rout_kind == BattleUnit.RoutKind.SHATTERED:
		log.append("%s s-a spulberat și fuge!" % u.name)
	# Panic spreads to friends nearby.
	for f in u.side.units:
		if f != u and f.is_fighting() and f.position.distance_to(u.position) < 45.0:
			f.morale -= 8.0


## Nearest fighting enemy close enough to chase a broken unit, or null.
func _pursuer(u: BattleUnit) -> BattleUnit:
	for e in units:
		if e.side != u.side and e.is_fighting() and e.position.distance_to(u.position) < PURSUIT_RADIUS:
			return e
	return null


## A broken unit stops running and turns to face the enemy again, shaken and in loose order. The player's regiments
## then hold where they rallied.
func _rally(u: BattleUnit) -> void:
	u.status = Status.READY
	u.morale = RALLY_MORALE
	u.cohesion = u.cohesion_floor()
	u.running = false
	u.is_running_now = false
	u.forward = u.side.forward
	# The player's regiments wait for orders; the enemy commander sends his back in.
	set_order(u, Order.HOLD if u.side.is_player else default_order(u, true))
	log.append("%s se regrupează!" % u.name)


## Weight of a unit pressing in melee: the men in its front ranks (horsemen weigh more), times its cohesion.
static func push_weight(u: BattleUnit) -> float:
	var front := mini(u.men, u.files * 3)
	return front * (CAVALRY_WEIGHT if u.is_cavalry() else 1.0) * u.cohesion_factor()


## In each melee pair the heavier body slowly drives the lighter one back; the winner follows. Gaining ground
## heartens the men, losing it shakes them (once, when the push starts).
func _update_pushing(dt: float) -> void:
	for u in units:
		if u.melee_opponent == null or not u.is_fighting():
			u.pushing = false
			u.pushed_back = false
	for a in units:
		var b := a.melee_opponent
		if b == null or not a.is_fighting() or not b.is_fighting() or b.melee_opponent != a or a.id > b.id:
			continue
		var wa := push_weight(a)
		var wb := push_weight(b)
		var winner: BattleUnit = null
		var loser: BattleUnit = null
		if wa >= wb * (PUSH_STOP_RATIO if a.pushing else PUSH_START_RATIO):
			winner = a
			loser = b
		elif wb >= wa * (PUSH_STOP_RATIO if b.pushing else PUSH_START_RATIO):
			winner = b
			loser = a
		if winner == null:
			for v in [a, b]:
				v.pushing = false
				v.pushed_back = false
			continue
		if not winner.pushing:
			winner.pushing = true
			winner.morale = minf(100.0, winner.morale + PUSH_MORALE)
		if not loser.pushed_back:
			loser.pushed_back = true
			loser.morale -= PUSH_MORALE
		winner.pushed_back = false
		loser.pushing = false
		var ratio := maxf(push_weight(winner) / maxf(1.0, push_weight(loser)), 1.0)
		var dir := loser.position - winner.position
		dir = dir.normalized() if dir.length_squared() > 0.001 else winner.forward
		var step := PUSH_SPEED * minf(1.0, ratio - 1.0) * dt
		loser.position = clamp_to_field(loser.position + dir * step)
		winner.position = clamp_to_field(winner.position + dir * step)
		for v in [winner, loser]:
			if v.order == Order.HOLD:
				v.move_point = v.position


func _disengage(u: BattleUnit) -> void:
	u.melee_opponent = null
	for other in units:
		if other.melee_opponent == u:
			other.melee_opponent = null


## Friendly regiments pass through each other's files freely while marching. Only two left standing on top of
## each other are gently eased apart (and a holding regiment keeps the spot it was eased to).
func _separate(dt: float) -> void:
	for i in units.size():
		var a := units[i]
		if a.status != Status.READY:
			continue
		for j in range(i + 1, units.size()):
			var b := units[j]
			if b.status != Status.READY or a.side != b.side or not overlaps(a, b, 0.0):
				continue
			var push := a.position - b.position
			if push.length_squared() < 0.01:
				push = Vector2.RIGHT
			push = push.normalized() * 3.0 * dt
			a.position += push
			b.position -= push
			for v in [a, b]:
				if v.order == Order.HOLD:
					v.move_point = v.position


# ------------------------------------------------------------------ queries

## The target if it still fights and the side can see it.
func _valid_target(t: BattleUnit, viewer: BattleSide) -> BattleUnit:
	return t if t != null and t.is_fighting() and can_see(viewer, t) else null


## Nearest enemy the unit's side can see.
func nearest_enemy(u: BattleUnit, max_distance := INF, skip_engaged := false) -> BattleUnit:
	var best: BattleUnit = null
	var best_dist := max_distance * max_distance
	for e in units:
		if e.side == u.side or not e.is_fighting() or not can_see(u.side, e):
			continue
		if skip_engaged and _engaged_with_friend(e, u.side):
			continue
		var d := u.position.distance_squared_to(e.position)
		if d < best_dist:
			best_dist = d
			best = e
	return best


## Nearest visible enemy within missile range (which depends on the height difference), not already in melee with a friend.
func _nearest_in_range(u: BattleUnit) -> BattleUnit:
	var best: BattleUnit = null
	var best_dist := INF
	for e in units:
		if e.side == u.side or not e.is_fighting() or not can_see(u.side, e) or _engaged_with_friend(e, u.side):
			continue
		var d := u.position.distance_to(e.position)
		if d < best_dist and d <= effective_range(u, e):
			best_dist = d
			best = e
	return best


## Missile range against a target: longer shooting downhill, shorter shooting uphill.
func effective_range(u: BattleUnit, target: BattleUnit) -> float:
	return range_to_point(u, target.position)


## Missile range against a target standing at a point.
func range_to_point(u: BattleUnit, p: Vector2) -> float:
	var dh := terrain.height_at(u.position) - terrain.height_at(p)
	return u.missile_range * clampf(1.0 + dh * RANGE_PER_HEIGHT, MIN_RANGE_FACTOR, MAX_RANGE_FACTOR)


## The edge of what the unit can hit, as a closed loop of points around it: along each direction, the farthest
## ground it reaches given the height there (farther over low ground, shorter towards hills).
func reach_outline(u: BattleUnit, directions := 96) -> PackedVector2Array:
	var outline := PackedVector2Array()
	var longest := u.missile_range * MAX_RANGE_FACTOR
	var step := 1.5
	for k in directions + 1:
		var a := TAU * (k % directions) / directions
		var dir := Vector2(cos(a), sin(a))
		var reach := 0.0
		var d := step
		while d <= longest:
			var p := u.position + dir * d
			if d <= range_to_point(u, p):
				reach = d
			d += step
		outline.append(u.position + dir * reach)
	return outline


## Where to go when no enemy is in sight: the nearest place an enemy was last seen, else towards the enemy's lines.
func _search_point(u: BattleUnit) -> Vector2:
	var known := u.side.last_known
	var preferred := u.order_target
	if preferred != null and preferred.is_fighting() and known.has(preferred):
		var p: Vector2 = known[preferred]
		if u.position.distance_to(p) > 8.0:
			return p
		known.erase(preferred)
	var best := Vector2.ZERO
	var best_dist := INF
	var stale: Array = []
	for e: BattleUnit in known:
		if not e.is_fighting():
			continue
		var p: Vector2 = known[e]
		var d := u.position.distance_to(p)
		if d < 8.0:
			stale.append(e) # we're standing where it was: it has gone
		elif d < best_dist:
			best_dist = d
			best = p
	for e in stale:
		known.erase(e)
	if best_dist < INF:
		return best
	return Vector2(u.position.x * 0.6, -side_sign(u.side) * (DEPLOY_FRONT + 30.0))


# ------------------------------------------------------------------ line of sight

## Does this side see the unit? Your own units are always visible.
func can_see(viewer: BattleSide, u: BattleUnit) -> bool:
	return u.side == viewer or u.seen_by[viewer.index]


## Works out which enemy regiments each side can see: an enemy is seen when one of our regiments has a clear line of
## sight to it (not behind a hill, not deep in a wood) within SIGHT_RANGE, or is right next to it or fighting it.
func update_visibility() -> void:
	for side in sides:
		var other := sides[1 - side.index]
		for u in side.units:
			u.seen_by[side.index] = true
		for e in other.units:
			if not e.is_active():
				e.seen_by[side.index] = false
				side.last_known.erase(e)
				continue
			var seen := _is_spotted(side, e)
			e.seen_by[side.index] = seen
			if seen:
				side.last_known[e] = e.position


func _is_spotted(side: BattleSide, e: BattleUnit) -> bool:
	if e.melee_opponent != null and e.melee_opponent.side == side:
		return true
	var near := SPOT_RANGE + maxf(e.half_width(), e.half_depth())
	var candidates: Array = []
	for o in side.units:
		if not o.is_active():
			continue
		if o.melee_opponent == e:
			return true
		var d := o.position.distance_to(e.position)
		if d <= near:
			return true
		if d <= SIGHT_RANGE:
			candidates.append([d, o])
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for k in mini(MAX_OBSERVERS, candidates.size()):
		var o: BattleUnit = candidates[k][1]
		if terrain.has_line_of_sight(o.position, e.position):
			return true
	return false


## Unit whose formation contains the point (with some margin), closest first.
func unit_at(point: Vector2, margin := 1.5) -> BattleUnit:
	var best: BattleUnit = null
	var best_dist := INF
	for u in units:
		if not u.is_active():
			continue
		var local := point - u.position
		var x := local.dot(u.right())
		var z := local.dot(u.forward)
		if absf(x) > u.half_width() + margin or absf(z) > u.half_depth() + margin:
			continue
		var d := local.length_squared()
		if d < best_dist:
			best_dist = d
			best = u
	return best


## Do the two formations (as oriented rectangles grown by margin) overlap? Separating-axis test.
static func overlaps(a: BattleUnit, b: BattleUnit, margin: float) -> bool:
	var d := b.position - a.position
	return not _separated(a, b, d, a.right(), margin) and not _separated(a, b, d, a.forward, margin) \
		and not _separated(a, b, d, b.right(), margin) and not _separated(a, b, d, b.forward, margin)


static func _separated(a: BattleUnit, b: BattleUnit, d: Vector2, axis: Vector2, margin: float) -> bool:
	return absf(d.dot(axis)) > _extent(a, axis) + _extent(b, axis) + margin


static func _extent(u: BattleUnit, axis: Vector2) -> float:
	return absf(u.right().dot(axis)) * u.half_width() + absf(u.forward.dot(axis)) * u.half_depth()


static func clamp_to_field(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, -FIELD_HALF_WIDTH, FIELD_HALF_WIDTH),
		clampf(p.y, -FIELD_HALF_DEPTH - 10.0, FIELD_HALF_DEPTH + 10.0))


# ------------------------------------------------------------------ result

## Breaks the unit <-> side references so the battle can be freed (RefCounted cycles don't free themselves).
func dispose() -> void:
	for u in units:
		u.side = null
		u.melee_opponent = null
		u.order_target = null
		u.flank_target = null
	for s in sides:
		s.units.clear()
		s.last_known.clear()
		s.general = null
	_enemy_ai = null

func build_outcome() -> BattleTypes.Outcome:
	var attacker := sides[0] if sides[0].is_attacker else sides[1]
	var outcome := BattleTypes.Outcome.new()
	outcome.attacker_won = winner == attacker
	outcome.player_retreated = player_retreated
	for u in units:
		if u.source == null:
			continue
		var men := 0 if u.status == Status.DEAD else u.men
		if player_retreated and u.side == player():
			men = roundi(men * 0.9) # cost of breaking off
		outcome.survivors[u.source] = men
	return outcome
