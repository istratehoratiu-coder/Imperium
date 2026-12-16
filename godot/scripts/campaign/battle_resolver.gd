class_name BattleResolver
extends RefCounted
## Campaign side of battles: strength estimates, quick resolution, and applying any outcome
## (quick or fought on the battlefield) back to the campaign.
## Strength = men x (attack + defense) x morale factor; quick resolution rolls ±15% on each side.

const HOME_BONUS := 1.1
const RANDOM_SPREAD := 0.15


## Everything known before a battle: who fights where, and each side's estimated strength.
class Setup:
	var attacker: ArmyState
	var defenders: Array[ArmyState] = []
	var province: ProvinceState
	var attacker_power := 0.0
	var defender_power := 0.0
	var defender_home_bonus := false

	func defender_faction() -> FactionState:
		return defenders[0].owner if not defenders.is_empty() else null

	func attacker_chance() -> float:
		return attacker_power / maxf(1.0, attacker_power + defender_power)


class Result:
	var setup: Setup
	var attacker_won := false
	var attacker_men_before := 0
	var attacker_men_lost := 0
	var defender_men_before := 0
	var defender_men_lost := 0
	var attacker_destroyed := false
	var events: Array[String] = []


static func unit_power(u: UnitState) -> float:
	return u.men * (u.definition.attack + u.definition.defense) * (0.75 + u.definition.morale / 200.0)


static func army_power(army: ArmyState) -> float:
	var total := 0.0
	for u in army.units:
		total += unit_power(u)
	return total


static func prepare(state: CampaignState, attacker: ArmyState, target: ProvinceState) -> Setup:
	var s := Setup.new()
	s.attacker = attacker
	s.defenders = state.enemy_armies_in(target, attacker.owner)
	s.province = target
	s.defender_home_bonus = not s.defenders.is_empty() and target.owner == s.defenders[0].owner
	var defense := 0.0
	for d in s.defenders:
		defense += army_power(d)
	s.defender_power = defense * (HOME_BONUS if s.defender_home_bonus else 1.0)
	s.attacker_power = army_power(attacker)
	return s


## Quick resolution: computes the casualties from the two strengths and a random roll, then applies them.
static func resolve(state: CampaignState, s: Setup) -> Result:
	var a := s.attacker_power * _roll(state.rng)
	var d := s.defender_power * _roll(state.rng)
	var attacker_won := a > d

	# Close fights hurt both sides; lopsided ones mostly hurt the loser.
	var closeness := clampf(minf(a, d) / maxf(maxf(a, d), 1.0), 0.0, 1.0)
	var winner_loss := 0.10 + 0.30 * closeness
	var loser_loss := 0.45 + 0.35 * (1.0 - closeness)

	var outcome := BattleTypes.Outcome.new()
	outcome.attacker_won = attacker_won
	_add_survivors(outcome, s.attacker, winner_loss if attacker_won else loser_loss)
	for def in s.defenders:
		_add_survivors(outcome, def, loser_loss if attacker_won else winner_loss)
	return apply_outcome(state, s, outcome)


static func _add_survivors(outcome: BattleTypes.Outcome, army: ArmyState, loss_fraction: float) -> void:
	for u in army.units:
		outcome.survivors[u] = u.men - roundi(u.men * loss_fraction)


## Applies a battle outcome (from quick resolution or a fought battle) to the campaign:
## casualties, broken units, the loser's retreat and the winner taking the province.
static func apply_outcome(state: CampaignState, s: Setup, outcome: BattleTypes.Outcome) -> Result:
	var r := Result.new()
	r.setup = s
	r.attacker_won = outcome.attacker_won
	r.attacker_men_before = s.attacker.total_men()
	for d in s.defenders:
		r.defender_men_before += d.total_men()

	_apply_survivors(state, s.attacker, outcome, r.events)
	for def in s.defenders:
		_apply_survivors(state, def, outcome, r.events)

	r.attacker_men_lost = r.attacker_men_before - (s.attacker.total_men() if state.armies.has(s.attacker) else 0)
	var defenders_left := 0
	for d in s.defenders:
		if state.armies.has(d):
			defenders_left += d.total_men()
	r.defender_men_lost = r.defender_men_before - defenders_left
	s.attacker.movement_points = 0

	var defender_name := s.defender_faction().name() if s.defender_faction() != null else "Apărătorii"
	if outcome.attacker_won:
		r.events.insert(0, "%s a câștigat bătălia de la %s." % [s.attacker.owner.name(), s.province.name()])
		for def in s.defenders:
			if state.armies.has(def):
				_retreat(state, def, r.events)
		# The winner takes the field, and the province if it isn't theirs.
		if state.armies.has(s.attacker) and not state.has_enemy_army(s.province, s.attacker.owner):
			s.attacker.province = s.province
			if s.province.owner != s.attacker.owner:
				state.conquer(s.province, s.attacker.owner, r.events)
	else:
		if outcome.player_retreated and s.attacker.owner == state.player:
			r.events.insert(0, "%s s-a retras din bătălia de la %s." % [s.attacker.owner.name(), s.province.name()])
		else:
			r.events.insert(0, "%s a respins atacul de la %s." % [defender_name, s.province.name()])
		# A defender that broke off the fight still has to leave the province.
		if outcome.player_retreated and s.defender_faction() == state.player:
			for def in s.defenders:
				if state.armies.has(def):
					_retreat(state, def, r.events)

	r.attacker_destroyed = not state.armies.has(s.attacker)
	return r


static func _roll(rng: RandomNumberGenerator) -> float:
	return 1.0 - RANDOM_SPREAD + rng.randf() * RANDOM_SPREAD * 2.0


static func _apply_survivors(state: CampaignState, army: ArmyState, outcome: BattleTypes.Outcome, events: Array[String]) -> void:
	for u in army.units:
		u.men = clampi(int(outcome.survivors.get(u, 0)), 0, u.max_men())
	# Units reduced below 10% of their size are broken and disband.
	army.units.assign(army.units.filter(func(u: UnitState) -> bool: return u.men >= u.max_men() * 0.1))
	if army.units.is_empty():
		state.remove_army(army)
		events.append("Armata lui %s a fost nimicită." % army.general_name)


## The defeated army falls back to a friendly neighbour without enemies; if there is none it is destroyed.
static func _retreat(state: CampaignState, army: ArmyState, events: Array[String]) -> void:
	var to: ProvinceState = null
	for n in army.province.neighbors:
		if n.owner == army.owner and not state.has_enemy_army(n, army.owner):
			to = n
			break
	if to == null:
		state.remove_army(army)
		events.append("Armata lui %s a fost încercuită și distrusă." % army.general_name)
		return
	army.province = to
	army.movement_points = 0
	events.append("Armata lui %s s-a retras în %s." % [army.general_name, to.name()])
