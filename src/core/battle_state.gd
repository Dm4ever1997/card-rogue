class_name BattleState
extends RefCounted

var gd: GameData = null
var rng: BattleRng = null
var encounter_id: String = ""
var backdrop_override: String = ""
var starter_core_id: String = ""
var modules: Array[String] = []

var turn: int = 0
var phase: String = "init"
var result: String = "ongoing"
var goal_type: String = "defeat_all"
var goal_turns: int = 0
var survive_cleared_notified: bool = false
var grid_width: int = 6
var grid_height: int = 3
var grid_size: int = 18
var enemy_dmg_mult_pct: int = 100

# Player state
var player_hp: int = 10000
var player_max_hp: int = 10000
var player_shield: int = 0
var player_dodge: int = 0
var player_tile: int = 7
var ep: int = 4
var ep_max: int = 4
var current_element: String = "kinetic"
var previous_element: String = ""
var shifted_this_turn: bool = false
var shifts_count_this_turn: int = 0
var active_phase_bonus: String = ""
var phase_bonus_charges: int = 0
var phase_bonus_mult: int = 1
var phase_collision_mult_pct: int = 100
var element_lock_turns: int = 0
var player_statuses: Dictionary = {}
var played_element_counts: Dictionary = {}
var next_cost_minus: int = 0
var next_cost_scope_filter: String = ""
var next_damage_bonus_pct: int = 0
var next_damage_scope_filter: String = ""

# Capacitor
var capacitor_turns: int = 0
var capacitor_stored_ep: int = 0
var capacitor_bonus_pct: int = 100

# Overload / Overdrive
var overload: int = 0
var in_overdrive: bool = false
var pending_overdrive: bool = false
var shield_blocked_until_turn_start: bool = false

# Card zones
var draw_pile: Array[CardInstance] = []
var hand: Array[CardInstance] = []
var limbo: Array[CardInstance] = []
var discard_pile: Array[CardInstance] = []
var exhaust_pile: Array[CardInstance] = []
var next_instance_id: int = 1
var total_cards_created: int = 0

# Sky layer
var weather_pool_id: String = ""
var weather_queue: Array[String] = []
var current_weather_id: String = "calm"
var weather_overclock_id: String = ""
var weather_overclock_turns: int = 0
var weather_lock_turns: int = 0
var secondary_weather_id: String = ""
var secondary_weather_turns: int = 0

# Ground layer
var tile_effects: Array[Dictionary] = []
var obstacles: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var summons: Array[Dictionary] = []
var next_entity_uid: int = 1

# Passive, module & telemetry counters
var furnace_burn_bonus: int = 0
var catapult_triggered_this_turn: bool = false
var prism_free_shift_used: bool = false
var prism_draw_triggers_this_turn: int = 0
var collision_refund_used: int = 0
var phase_cap_used: int = 0
var grav_light_used: bool = false
var kinetic_refund_used: int = 0
var last_target_uid: int = -1
var tidal_lock_stacks: int = 0

var stats_collisions: int = 0
var stats_reactions: int = 0
var stats_overdrives: int = 0
var stats_red_box_hit: int = 0
var stats_red_box_dodged: int = 0
var stats_cards_played: int = 0
var stats_shifts: int = 0
var stats_pursuits: int = 0
var stats_enemy_actions: int = 0
var logs: Array[String] = []
var visual_events: Array[Dictionary] = []


func push_visual_event(ev: Dictionary) -> void:
	visual_events.append(ev)


func _init() -> void:
	init_empty_tiles(6, 3)


## 2D battlefield: width × height tiles, index = y * width + x (y = 0 back row, y = height - 1 front row).
func init_empty_tiles(width: int, height: int = 1) -> void:
	grid_width = maxi(1, width)
	grid_height = maxi(1, height)
	grid_size = grid_width * grid_height
	tile_effects = []
	for _i: int in range(grid_size):
		tile_effects.append({})


func tile_x(tile_idx: int) -> int:
	return posmod(tile_idx, grid_width)


func tile_y(tile_idx: int) -> int:
	return int(float(tile_idx - posmod(tile_idx, grid_width)) / float(grid_width))


func is_critical() -> bool:
	var threshold: int = int(roundf(float(gd.run_config.get("critical_threshold", 6000)))) if gd != null else 6000
	return overload >= threshold and not in_overdrive


func has_module(mod_id: String) -> bool:
	return modules.has(mod_id)


func get_alive_enemies() -> Array[Dictionary]:
	var alive: Array[Dictionary] = []
	for e: Dictionary in enemies:
		if bool(e.get("alive", false)) and int(e.get("hp", 0)) > 0:
			alive.append(e)
	return alive


func get_enemy_by_uid(uid: int) -> Dictionary:
	for e: Dictionary in enemies:
		if int(e.get("uid", -1)) == uid:
			return e
	return {}


func get_obstacle_by_uid(uid: int) -> Dictionary:
	for o: Dictionary in obstacles:
		if int(o.get("uid", -1)) == uid:
			return o
	return {}


func get_entity_at_tile(tile_idx: int) -> Dictionary:
	if tile_idx < 0 or tile_idx >= grid_size:
		return { "kind": "wall", "uid": -1 }
	if player_tile == tile_idx:
		return { "kind": "player", "uid": 0 }
	for e: Dictionary in enemies:
		if not bool(e.get("alive", false)):
			continue
		var etile: int = int(e.get("tile", -1))
		var sz: int = int(e.get("size_tiles", 1))
		# Multi-tile enemies span adjacent columns of the SAME row only.
		if etile >= 0 and tile_y(etile) == tile_y(tile_idx):
			var dx: int = tile_x(tile_idx) - tile_x(etile)
			if dx >= 0 and dx < sz:
				return { "kind": "enemy", "uid": int(e.get("uid", -1)) }
	for o: Dictionary in obstacles:
		if not bool(o.get("alive", false)):
			continue
		if int(o.get("tile", -1)) == tile_idx:
			return { "kind": "obstacle", "uid": int(o.get("uid", -1)) }
	return {}


func get_card_in_hand(instance_id: int) -> CardInstance:
	for ci: CardInstance in hand:
		if ci.instance_id == instance_id:
			return ci
	return null


func get_effective_weather_dict() -> Dictionary:
	if gd == null:
		return {}
	var base: Dictionary = gd.get_weather(current_weather_id).duplicate(true)
	if weather_overclock_turns > 0 and weather_overclock_id != "":
		var oc: Dictionary = gd.get_overclock(weather_overclock_id)
		for k_var: Variant in oc.keys():
			var k: String = str(k_var)
			base[k] = oc[k_var]
	if secondary_weather_turns > 0 and secondary_weather_id != "":
		var sec: Dictionary = gd.get_weather(secondary_weather_id)
		if not sec.is_empty():
			var base_mults: Dictionary = (base.get("element_mult_pct", {}) as Dictionary).duplicate(true)
			var sec_mults: Dictionary = sec.get("element_mult_pct", {}) as Dictionary
			for el_var: Variant in sec_mults.keys():
				var el: String = str(el_var)
				var bm: int = int(roundf(float(base_mults.get(el, 100))))
				var sm: int = int(roundf(float(sec_mults[el_var])))
				if sm > bm:
					base_mults[el] = sm
			base["element_mult_pct"] = base_mults
			base["bonus_draw"] = int(roundf(float(base.get("bonus_draw", 0)))) + int(roundf(float(sec.get("bonus_draw", 0))))
			base["fire_bonus_turns"] = int(roundf(float(base.get("fire_bonus_turns", 0)))) + int(roundf(float(sec.get("fire_bonus_turns", 0))))
			base["collision_splash_pct"] = maxi(int(roundf(float(base.get("collision_splash_pct", 0)))), int(roundf(float(sec.get("collision_splash_pct", 0)))))
			if int(roundf(float(sec.get("shift_ep_cost_override", -1)))) == 0:
				base["shift_ep_cost_override"] = 0
			base["phase_bonus_mult"] = maxi(int(roundf(float(base.get("phase_bonus_mult", 1)))), int(roundf(float(sec.get("phase_bonus_mult", 1)))))
	return base


func get_weather_forecast() -> Array[String]:
	var forecast: Array[String] = []
	var active_id: String = weather_overclock_id if (weather_overclock_turns > 0 and weather_overclock_id != "") else current_weather_id
	forecast.append(active_id)
	var q_idx: int = 0
	var lock_rem: int = weather_lock_turns
	for _i: int in range(3):
		if lock_rem > 0:
			forecast.append(active_id)
			lock_rem -= 1
		elif q_idx < weather_queue.size():
			forecast.append(weather_queue[q_idx])
			q_idx += 1
		else:
			forecast.append(current_weather_id)
	return forecast


func check_zone_invariant() -> Array[String]:
	var errors: Array[String] = []
	var seen: Dictionary[int, String] = {}
	var zones: Dictionary = {
		"draw_pile": draw_pile,
		"hand": hand,
		"limbo": limbo,
		"discard_pile": discard_pile,
		"exhaust_pile": exhaust_pile,
	}
	for z_name_var: Variant in zones.keys():
		var z_name: String = str(z_name_var)
		var arr: Array = zones[z_name_var] as Array
		for ci_var: Variant in arr:
			var ci: CardInstance = ci_var as CardInstance
			if ci == null:
				errors.append("Null CardInstance in %s" % z_name)
				continue
			if seen.has(ci.instance_id):
				errors.append("Duplicate instance_id %d in %s and %s" % [ci.instance_id, seen[ci.instance_id], z_name])
			else:
				seen[ci.instance_id] = z_name
	if seen.size() != total_cards_created:
		errors.append("Card count mismatch: seen %d != created %d" % [seen.size(), total_cards_created])
	return errors


func compute_state_hash() -> String:
	var enemies_canon: Array = []
	for e: Dictionary in enemies:
		enemies_canon.append({
			"uid": int(e.get("uid", 0)),
			"id": str(e.get("enemy_id", "")),
			"hp": int(e.get("hp", 0)),
			"shield": int(e.get("shield", 0)),
			"tile": int(e.get("tile", 0)),
			"alive": bool(e.get("alive", false)),
			"action_index": int(e.get("action_index", 0)),
			"statuses": e.get("statuses", {}),
		})
	var obs_canon: Array = []
	for o: Dictionary in obstacles:
		obs_canon.append({
			"uid": int(o.get("uid", 0)),
			"id": str(o.get("obstacle_id", "")),
			"hp": int(o.get("hp", 0)),
			"tile": int(o.get("tile", 0)),
			"turns": int(o.get("turns", 0)),
			"alive": bool(o.get("alive", false)),
		})
	var snap: Dictionary = {
		"turn": turn,
		"phase": phase,
		"result": result,
		"goal_type": goal_type,
		"goal_turns": goal_turns,
		"player_hp": player_hp,
		"player_shield": player_shield,
		"player_dodge": player_dodge,
		"player_tile": player_tile,
		"ep": ep,
		"ep_max": ep_max,
		"element": current_element,
		"prev_element": previous_element,
		"phase_bonus": active_phase_bonus,
		"overload": overload,
		"in_overdrive": in_overdrive,
		"shield_blocked": shield_blocked_until_turn_start,
		"weather": current_weather_id,
		"weather_oc": weather_overclock_id,
		"weather_oc_turns": weather_overclock_turns,
		"weather_lock": weather_lock_turns,
		"weather_queue": weather_queue,
		"tiles": tile_effects,
		"enemies": enemies_canon,
		"obstacles": obs_canon,
		"summons": summons,
		"draw": _canon_zone(draw_pile),
		"hand": _canon_zone(hand),
		"limbo": _canon_zone(limbo),
		"discard": _canon_zone(discard_pile),
		"exhaust": _canon_zone(exhaust_pile),
		"rng_state": rng.get_state() if rng != null else 0,
	}
	return JSON.stringify(snap, "", true).sha256_text()


func _canon_zone(arr: Array[CardInstance]) -> Array:
	var out: Array = []
	for ci: CardInstance in arr:
		out.append(ci.to_canonical_dict())
	return out
