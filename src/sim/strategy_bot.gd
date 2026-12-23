class_name StrategyBot
extends RefCounted

const MAX_TURNS: int = 40
const MAX_ACTIONS_PER_TURN: int = 25


func play_battle(engine: BattleEngine) -> void:
	while engine.state.result == "ongoing" and engine.state.turn <= MAX_TURNS:
		play_turn(engine)


func play_turn(engine: BattleEngine) -> void:
	if engine.state.result != "ongoing" or engine.state.phase != "player":
		return

	# 1. Consider element shift (free or high-value)
	_maybe_shift_element(engine)

	# 2. Play cards greedily by tactical score
	var actions: int = 0
	while engine.state.result == "ongoing" and engine.state.phase == "player" and actions < MAX_ACTIONS_PER_TURN:
		actions += 1
		var best: Dictionary = _pick_best_play(engine)
		if best.is_empty():
			if _maybe_shift_element(engine):
				continue
			break
		var inst_id: int = int(best.get("instance_id", -1))
		var target_info: Dictionary = best.get("target_info", {}) as Dictionary
		var res: Dictionary = engine.play_card(inst_id, target_info)
		if not bool(res.get("ok", false)):
			break

	# 3. Smart end-of-turn manual discard (0..2 cards)
	if engine.state.result == "ongoing" and engine.state.phase == "player":
		var disc: Array[int] = _pick_discards(engine)
		engine.end_turn(disc)


func _maybe_shift_element(engine: BattleEngine) -> bool:
	var st: BattleState = engine.state
	if st.element_lock_turns > 0:
		return false
	var shift_cost: int = engine.get_shift_ep_cost()
	if st.ep < shift_cost:
		return false
	if st.shifts_count_this_turn >= 2:
		return false

	var cur_score: int = _score_element_for_hand(engine, st.current_element)
	var best_el: String = st.current_element
	var best_score: int = cur_score
	for el: String in st.gd.element_order:
		if el == st.current_element:
			continue
		var s: int = _score_element_for_hand(engine, el)
		if s > best_score:
			best_score = s
			best_el = el

	var threshold: int = 1 if shift_cost == 0 else 28
	if st.starter_core_id == "phase_prism" and shift_cost == 0:
		threshold = -5
	if best_el != st.current_element and best_score - cur_score >= threshold:
		var r: Dictionary = engine.shift_element(best_el)
		return bool(r.get("ok", false))
	return false


func _score_element_for_hand(engine: BattleEngine, elem: String) -> int:
	var st: BattleState = engine.state
	var score: int = 0
	var weather: Dictionary = st.get_effective_weather_dict()
	var w_mults: Dictionary = weather.get("element_mult_pct", {}) as Dictionary
	var wm: int = int(roundf(float(w_mults.get(elem, 100))))
	score += int(floor(float(wm - 100) / 5.0))

	var has_heavy_shield: bool = false
	for e: Dictionary in st.get_alive_enemies():
		if str(e.get("weak", "")) == elem:
			score += 18
		elif str(e.get("resist", "")) == elem:
			score -= 12
		if int(e.get("shield", 0)) >= 800:
			has_heavy_shield = true
	if elem == "gravity" and has_heavy_shield:
		score += 20

	for ci: CardInstance in st.hand:
		var cdef: Dictionary = st.gd.get_card(ci.card_id)
		var sc: String = str(cdef.get("scope", ""))
		if sc == "element" and str(cdef.get("element", "")) == elem:
			var cost: int = engine.get_effective_card_cost(ci)
			if cost <= st.ep:
				score += 22
	return score


func _pick_best_play(engine: BattleEngine) -> Dictionary:
	var st: BattleState = engine.state
	var alive: Array[Dictionary] = st.get_alive_enemies()
	if alive.is_empty():
		return {}

	var danger: Array[int] = GridSystem.get_danger_tiles(st)
	var in_danger: bool = danger.has(st.player_tile)
	var best_score: int = -99999
	var best_play: Dictionary = {}

	for ci: CardInstance in st.hand:
		var cdef: Dictionary = st.gd.get_card(ci.card_id)
		var cid: String = ci.card_id
		if cid == "overheat_residue":
			if st.ep >= 1 and st.hand.size() <= 3:
				if 18 > best_score:
					best_score = 18
					best_play = { "instance_id": ci.instance_id, "target_info": {} }
			continue

		var scope: String = str(cdef.get("scope", "universal"))
		if scope == "element" and str(cdef.get("element", "")) != st.current_element:
			continue
		var cost: int = engine.get_effective_card_cost(ci)
		if cost > st.ep:
			continue

		var targets: Array[Dictionary] = _candidate_targets(engine, cdef)
		for tgt: Dictionary in targets:
			if not bool(engine.can_play_card(ci.instance_id, tgt).get("ok", false)):
				continue
			var s: int = _score_card_play(engine, ci, cdef, tgt, in_danger, danger)
			if s > best_score:
				best_score = s
				best_play = { "instance_id": ci.instance_id, "target_info": tgt }

	if best_score < 5:
		return {}
	return best_play


func _candidate_targets(engine: BattleEngine, cdef: Dictionary) -> Array[Dictionary]:
	if not bool(cdef.get("needs_target", false)):
		return [{}]
	var st: BattleState = engine.state
	var out: Array[Dictionary] = []
	var tgt_kind: String = _target_kind(cdef)
	if tgt_kind == "enemy":
		for e: Dictionary in st.get_alive_enemies():
			out.append({ "enemy_uid": int(e.get("uid", -1)), "tile": int(e.get("tile", 3)) })
	elif tgt_kind == "tile":
		var seen: Dictionary[int, bool] = {}
		for e: Dictionary in st.get_alive_enemies():
			var et: int = int(e.get("tile", 9))
			if not seen.has(et):
				seen[et] = true
				out.append({ "tile": et })
			# 2D gather centres: empty tiles orthogonally next to an enemy.
			if _has_op(cdef, "pull_to_center"):
				for ft: int in GridSystem.enemy_footprint(st, e):
					for n: int in GridSystem.neighbors4(st, ft):
						if not seen.has(n) and st.get_entity_at_tile(n).is_empty():
							seen[n] = true
							out.append({ "tile": n })
		if out.is_empty():
			out.append({ "tile": 9 })
	elif tgt_kind == "empty_tile":
		for t: int in range(st.grid_size):
			if st.get_entity_at_tile(t).is_empty():
				out.append({ "tile": t })
	elif tgt_kind == "move_tile":
		var max_st: int = engine._get_move_to_tile_max_steps(cdef)
		for t2: int in range(st.grid_size):
			var md: int = GridSystem.manhattan(st, st.player_tile, t2)
			if md >= 1 and md <= max_st and st.get_entity_at_tile(t2).is_empty():
				out.append({ "tile": t2 })
	return out


func _is_tile_polluted_for_player(st: BattleState, t: int) -> bool:
	if t < 0 or t >= st.grid_size:
		return false
	var tk: String = str(st.tile_effects[t].get("kind", ""))
	return tk == "fire" or tk == "lava" or tk == "emp_field"


func _has_out_of_range_attack_in_hand(engine: BattleEngine) -> bool:
	var st: BattleState = engine.state
	var alive: Array[Dictionary] = st.get_alive_enemies()
	if alive.is_empty():
		return false
	for ci: CardInstance in st.hand:
		var cdef: Dictionary = st.gd.get_card(ci.card_id)
		if str(cdef.get("category", "")) != "attack" or not bool(cdef.get("needs_target", false)):
			continue
		var rng: String = str(cdef.get("range", "global"))
		if rng == "global":
			continue
		var any_in_range: bool = false
		for e: Dictionary in alive:
			if GridSystem.is_in_range(st, rng, int(e.get("tile", 0)), int(e.get("size_tiles", 1))):
				any_in_range = true
				break
		if not any_in_range:
			return true
	return false


func _score_card_play(engine: BattleEngine, ci: CardInstance, cdef: Dictionary, tgt: Dictionary, in_danger: bool, danger: Array[int]) -> int:
	var st: BattleState = engine.state
	var cid: String = ci.card_id
	var cost: int = engine.get_effective_card_cost(ci)
	var cat: String = str(cdef.get("category", ""))
	var score: int = 30 - cost * 4
	var on_polluted: bool = _is_tile_polluted_for_player(st, st.player_tile)

	if cid == "backup_battery" or cid == "sky_jump" or cid == "instant_shift":
		score += 45
	elif cid == "tinder_boost" or cid == "overload_coil":
		score += 38
	elif cid == "entropy_capacitor":
		score += 12 if st.turn <= 2 else 0
	elif cid == "field_patch":
		score += 75 if st.player_hp <= int(float(st.player_max_hp) * 0.65) else -50
	elif cid == "vent_cannon" or cid == "coolant_shield":
		score += 48 if st.overload >= 5000 else -20
	elif cat == "summon":
		score += 50 if st.summons.size() < 2 else -10

	if _has_op(cdef, "move_to_tile"):
		var mt: int = int(tgt.get("tile", -1))
		var dst_danger: bool = danger.has(mt)
		var dst_polluted: bool = _is_tile_polluted_for_player(st, mt)
		var old_min_d: int = 999
		var new_min_d: int = 999
		for ae: Dictionary in st.get_alive_enemies():
			old_min_d = mini(old_min_d, GridSystem.enemy_distance_to_tile(st, ae, st.player_tile))
			new_min_d = mini(new_min_d, GridSystem.enemy_distance_to_tile(st, ae, mt))
		var moved_closer: bool = (new_min_d < old_min_d)
		if dst_danger:
			score -= 80
		if dst_polluted:
			score -= 55
		if (in_danger or on_polluted) and not dst_danger and not dst_polluted:
			score += 72 if in_danger else 58
		elif not dst_danger and not dst_polluted:
			if _has_out_of_range_attack_in_hand(engine) and moved_closer:
				score += 48
			elif moved_closer and st.ep >= cost + 1 and not st.in_overdrive:
				score += 24
			else:
				score -= 18
		return score

	if in_danger or on_polluted:
		var retreat_t: int = engine.preview_move_self_tile(-1)
		var retreat_safe: bool = retreat_t >= 0 and not danger.has(retreat_t) and not _is_tile_polluted_for_player(st, retreat_t)
		if cid == "phase_blink":
			score += 55 if (in_danger and retreat_safe) else (32 if (on_polluted and retreat_safe) else 18)
		elif cid == "backdraft":
			score += 50 if retreat_safe else 22
		elif cat == "defense":
			score += (35 if in_danger else 8) if not st.in_overdrive else -40
		elif cid == "force_wall_card":
			var wtile: int = int(tgt.get("tile", -1))
			if in_danger and wtile == engine.preview_move_self_tile(1):
				score += 42
	else:
		if cat == "defense" and cid != "backdraft":
			score -= 10
		if st.in_overdrive and cat == "defense":
			score -= 60

	if cid == "forward_lunge":
		var adv_t: int = engine.preview_move_self_tile(1)
		if adv_t >= 0 and danger.has(adv_t):
			score -= 22
		elif adv_t >= 0 and _is_tile_polluted_for_player(st, adv_t):
			score -= 18
		elif _has_out_of_range_attack_in_hand(engine) or st.next_damage_bonus_pct > 0:
			score += 24
		else:
			score += 10

	if cat == "attack":
		score += 24
		if st.in_overdrive:
			score += 45
		var euid: int = int(tgt.get("enemy_uid", -1))
		if euid != -1:
			var e: Dictionary = st.get_enemy_by_uid(euid)
			if not e.is_empty():
				var elem: String = st.current_element if str(cdef.get("scope", "")) != "universal" else "universal"
				if str(e.get("weak", "")) == elem:
					score += 22
				elif str(e.get("resist", "")) == elem:
					score -= 14
				if GridSystem.is_enemy_in_tile_kind(st, e, "emp_field"):
					score += 14
				if int(e.get("hp", 9999)) <= 1000:
					score += 26
				if cid == "deflagration" and (e.get("statuses", {}) as Dictionary).has("burn"):
					score += 40
				if cid == "singularity_crush" and GridSystem.is_enemy_in_well(st, e):
					score += 45
				if cid == "crushing_drop" and bool(e.get("displaced_this_turn", false)):
					score += 32

	if cid == "compressed_oxygen":
		var tidx: int = int(tgt.get("tile", -1))
		if tidx >= 0 and str(st.tile_effects[tidx].get("kind", "")) == "fire":
			score += 60
		else:
			score += 22
	if cid == "micro_well" or cid == "accel_track_card":
		score += 30
	if _has_op(cdef, "pull_to_center"):
		var ctile: int = int(tgt.get("tile", -1))
		if ctile >= 0:
			var gathered: int = 0
			for e: Dictionary in st.get_alive_enemies():
				var gd_e: int = GridSystem.enemy_distance_to_tile(st, e, ctile)
				if gd_e == 1:
					gathered += 1
			score += gathered * 8
	if cid == "solar_beacon" or cid == "gale_generator" or cid == "gravity_anchor":
		score += 36

	if ci.has_mutation("charged_retain") and ci.retain_turns < 2 and st.player_hp > 4000:
		score -= 22

	# Overdrive suicide guard vs aggressive burst window
	if not st.in_overdrive:
		var ov_gain: int = _card_overload_gain(st, cdef, ci)
		if ov_gain > 0 and st.overload + ov_gain >= 10000:
			var total_enemy_hp: int = 0
			for e: Dictionary in st.get_alive_enemies():
				total_enemy_hp += int(e.get("hp", 0)) + int(e.get("shield", 0))
			if in_danger and not _has_affordable_escape(engine, danger) and total_enemy_hp > 2500:
				score -= 140
			elif not in_danger or total_enemy_hp <= 2500:
				score += 25

	return score


func _card_overload_gain(st: BattleState, cdef: Dictionary, ci: CardInstance) -> int:
	var gain: int = 0
	for op_raw: Variant in (cdef.get("ops", []) as Array):
		var od: Dictionary = op_raw as Dictionary
		if str(od.get("op", "")) == "add_overload":
			gain += int(roundf(float(od.get("value", 0))))
	if ci.has_mutation("overclocked"):
		gain += 2000
	var weather: Dictionary = st.get_effective_weather_dict()
	gain += int(roundf(float(weather.get("overload_per_play", 0))))
	return gain


func _has_affordable_escape(engine: BattleEngine, danger: Array[int]) -> bool:
	var st: BattleState = engine.state
	var safe_tile: int = engine.preview_move_self_tile(-1)
	var retreat_ok: bool = (safe_tile >= 0 and not danger.has(safe_tile))
	for ci: CardInstance in st.hand:
		if (ci.card_id == "phase_blink" or ci.card_id == "backdraft") and retreat_ok:
			if engine.get_effective_card_cost(ci) <= st.ep:
				return true
		if ci.card_id == "tactical_dash" and engine.get_effective_card_cost(ci) <= st.ep:
			for t: int in range(st.grid_size):
				var md: int = GridSystem.manhattan(st, st.player_tile, t)
				if md >= 1 and md <= 2 and st.get_entity_at_tile(t).is_empty() and not danger.has(t):
					return true
	return false


func _pick_discards(engine: BattleEngine) -> Array[int]:
	var st: BattleState = engine.state
	var disc: Array[int] = []
	var scored: Array[Dictionary] = []
	for ci: CardInstance in st.hand:
		var cdef: Dictionary = st.gd.get_card(ci.card_id)
		var keep_val: int = 10
		if ci.has_mutation("vent_discard"):
			keep_val = -50 if st.overload >= 2000 else 0
		elif ci.card_id == "overheat_residue":
			keep_val = -40
		elif ci.card_id == "phase_blink" or ci.card_id == "backdraft" or ci.card_id == "tactical_dash":
			keep_val = 40
		elif ci.has_mutation("charged_retain"):
			keep_val = 45
		elif str(cdef.get("scope", "")) == "element" and str(cdef.get("element", "")) != st.current_element:
			keep_val = 2
		elif int(roundf(float(cdef.get("cost", 1)))) >= 4:
			keep_val = 8
		scored.append({ "id": ci.instance_id, "keep": keep_val })

	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["keep"]) < int(b["keep"]))
	for item: Dictionary in scored:
		if disc.size() >= 2:
			break
		if int(item["keep"]) <= 5:
			disc.append(int(item["id"]))
	return disc


func _target_kind(cdef: Dictionary) -> String:
	for op_raw: Variant in (cdef.get("ops", []) as Array):
		var od: Dictionary = op_raw as Dictionary
		var op_n: String = str(od.get("op", ""))
		if op_n == "move_to_tile":
			return "move_tile"
		if op_n == "spawn_obstacle":
			return "empty_tile"
		if op_n == "place_tile" and str(od.get("target", "")) == "tile":
			return "tile"
		if op_n == "pull_to_center" and str(od.get("center", "target_tile")) == "target_tile":
			return "tile"
		if str(od.get("target", "")) == "enemy":
			return "enemy"
	return "enemy"


func _has_op(cdef: Dictionary, op_name: String) -> bool:
	for op_raw: Variant in (cdef.get("ops", []) as Array):
		if str((op_raw as Dictionary).get("op", "")) == op_name:
			return true
	return false
