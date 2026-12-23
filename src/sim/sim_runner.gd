extends SceneTree
## Headless balance simulator.
##   godot --headless --path . --script res://src/sim/sim_runner.gd                  -> 28 cells x 50 = 1400 battles
##   godot --headless --path . --script res://src/sim/sim_runner.gd -- --trials=100  -> exactly 100 battles,
##     dealt round-robin over the same 28 cells (16 Zone-1 starter cells + 12 built-deck boss cells).
##   Optional difficulty multipliers (default 100/100, never alters default data):
##     --hp-mult=135 --dmg-mult=125
##   Optional prologue 6-battle verification (B01..B04, O01..O02):
##     --prologue [--trials=20]

const RUNS_PER_BUCKET: int = 50
const CORES: Array[String] = ["furnace", "catapult", "singularity", "phase_prism"]
const Z1_ENCS: Array[String] = ["z1_riot_pair", "z1_alley_ambush", "z1_steam_elite", "z1_boss_sweeper"]
const BUILT_ENCS: Array[String] = ["z2_boss_smelter", "z2_boss_phase_hunter", "z3_boss_arbiter"]


func _initialize() -> void:
	var loaded: Dictionary = DataLoader.load_all("res://data")
	if not bool(loaded.get("ok", false)):
		push_error("DataLoader failed: %s" % str(loaded.get("errors", [])))
		quit(1)
		return
	var gd: GameData = loaded["data"] as GameData
	var bot: StrategyBot = StrategyBot.new()

	if _has_flag("--prologue"):
		_run_prologue_battles(gd, bot)
		quit(0)
		return

	var cells: Array[Dictionary] = []
	for core_id: String in CORES:
		for enc_id: String in Z1_ENCS:
			cells.append({ "bucket": "A", "core": core_id, "enc": enc_id, "deck": [], "mods": [] as Array[String], "seed_base": 10000 })
	for core_id: String in CORES:
		var cfg: Dictionary = _build_archetype(gd, core_id)
		for enc_id: String in BUILT_ENCS:
			cells.append({ "bucket": "B", "core": core_id, "enc": enc_id, "deck": cfg["deck"] as Array, "mods": cfg["modules"] as Array[String], "seed_base": 50000 })

	var trials: int = _parse_int_arg("--trials=", 0)
	var hp_mult: int = _parse_int_arg("--hp-mult=", 100)
	var dmg_mult: int = _parse_int_arg("--dmg-mult=", 100)
	var battle_opts: Dictionary = {}
	if hp_mult != 100 or dmg_mult != 100:
		battle_opts = {
			"enemy_hp_mult_pct": hp_mult,
			"boss_hp_mult_pct": hp_mult,
			"enemy_dmg_mult_pct": dmg_mult,
		}
	if trials <= 0:
		trials = cells.size() * RUNS_PER_BUCKET
	var diff_tag: String = "标准模式 (100% HP / 100% DMG)" if battle_opts.is_empty() else ("高压模式 (%d%% HP / %d%% DMG)" % [hp_mult, dmg_mult])
	print("=== 逆熵-候鸟 Headless Balance Simulator [%s] (total battles = %d over %d cells) ===" % [diff_tag, trials, cells.size()])

	var per_cell: Array[Dictionary] = []
	for _c: int in range(cells.size()):
		per_cell.append(_new_acc())
	var crashes: int = 0
	for i: int in range(trials):
		var ci: int = i % cells.size()
		var cell: Dictionary = cells[ci]
		var rep: int = int(float(i - ci) / float(cells.size()))
		var core_id: String = str(cell["core"])
		var enc_id: String = str(cell["enc"])
		var seed_val: int = int(cell["seed_base"]) + rep * 97 + core_id.hash() % 1000 + enc_id.hash() % 1000
		var eng: BattleEngine = BattleEngine.create_battle(gd, enc_id, core_id, seed_val, cell["deck"] as Array, cell["mods"] as Array[String], battle_opts)
		if eng == null:
			crashes += 1
			continue
		bot.play_battle(eng)
		var zone_errs: Array[String] = eng.state.check_zone_invariant()
		if not zone_errs.is_empty():
			crashes += 1
			push_error("ZONE INVARIANT %s/%s seed %d: %s" % [core_id, enc_id, seed_val, str(zone_errs)])
		_accumulate(per_cell[ci], eng.state)

	print("\nCore         | Encounter            | N  | Win%   | AvgHP% | AvgEP | AvgTurns | Pursuit/r | Pursuit% | OD/r | Col/r | React/r | RedHit/Dodge")
	print("-------------|----------------------|----|--------|--------|-------|----------|-----------|----------|------|-------|---------|-------------")
	for ci: int in range(cells.size()):
		var acc: Dictionary = per_cell[ci]
		if int(acc["n"]) == 0:
			continue
		_print_row("%-12s | %-20s" % [str(cells[ci]["core"]), str(cells[ci]["enc"])], acc)

	print("\n[Aggregates]")
	var total: Dictionary = _new_acc()
	var by_bucket: Dictionary = {}
	var by_core: Dictionary = {}
	var by_zone: Dictionary = {}
	for ci: int in range(cells.size()):
		var acc: Dictionary = per_cell[ci]
		var zone_key: String = "Zone %d" % int(roundf(float(gd.get_encounter(str(cells[ci]["enc"])).get("zone", 1))))
		_merge(total, acc)
		_merge(_bucket_acc(by_bucket, "Bucket %s" % str(cells[ci]["bucket"])), acc)
		_merge(_bucket_acc(by_core, str(cells[ci]["core"])), acc)
		_merge(_bucket_acc(by_zone, zone_key), acc)
	for k: Variant in by_bucket.keys():
		_print_row("%-35s" % str(k), by_bucket[k] as Dictionary)
	for k: Variant in by_zone.keys():
		_print_row("%-35s" % str(k), by_zone[k] as Dictionary)
	for k: Variant in by_core.keys():
		_print_row("%-35s" % str(k), by_core[k] as Dictionary)
	_print_row("%-35s" % "ALL", total)
	print("\nTotals: battles=%d wins=%d crashes/invariant_errors=%d pursuits=%d enemy_actions=%d" % [
		int(total["n"]), int(total["wins"]), crashes, int(total["pursuits"]), int(total["enemy_actions"]),
	])
	print("Simulation complete.")
	quit(0)


func _has_flag(flag: String) -> bool:
	for a: String in OS.get_cmdline_user_args():
		if a == flag:
			return true
	return false


func _parse_int_arg(prefix: String, default_val: int) -> int:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return int(a.get_slice("=", 1))
	return default_val


func _run_prologue_battles(gd: GameData, bot: StrategyBot) -> void:
	var pd_res: Dictionary = PrologueData.load_all("res://data/prologue", gd)
	if not bool(pd_res.get("ok", false)):
		push_error("PrologueData failed: %s" % str(pd_res.get("errors", [])))
		return
	var p_data: PrologueData = pd_res["data"] as PrologueData
	var bridge: PrologueBattleBridge = PrologueBattleBridge.new()
	var multi_trials: int = maxi(1, _parse_int_arg("--trials=", 20))
	var battle_ids: Array[String] = ["B01", "B02", "O01", "B03", "O02", "B04"]
	print("=== 逆熵-候鸟 序章《断光》6 场战斗无头验证 (固定种子 + %d 场变种子) ===" % multi_trials)
	print("Battle | Name                 | Goal          | FixedSeed | FixedRes | FixedT | FixedHP% | MultiWin% | AvgT  | AvgHP% | Errs")
	print("-------|----------------------|---------------|-----------|----------|--------|----------|-----------|-------|--------|-----")
	var total_errs: int = 0
	for bid: String in battle_ids:
		var ps: PrologueStateManager = PrologueStateManager.new()
		ps.set_prologue_data(p_data)
		ps.new_game(398001)
		# Advance realistic prologue progression deck/modules before each encounter
		if bid in ["B02", "O01", "B03", "O02", "B04"]:
			ps.record_battle_result("B01", "victory")
		if bid in ["O01", "B03", "O02", "B04"]:
			ps.record_battle_result("B02", "victory")
		if bid in ["B03", "O02", "B04"]:
			ps.claim_p5_upgrade()
		if bid == "B04":
			ps.record_battle_result("B03", "victory")
			ps.claim_b04_pre_supply()
		var bdef: Dictionary = p_data.get_battle(bid)
		var req: Dictionary = bridge.build_battle_request(bid, ps, p_data)
		var fixed_seed: int = int(req.get("seed", 39801))
		var fixed_eng: BattleEngine = bridge.create_headless_engine(bid, ps, p_data, gd)
		var b_errs: int = 0
		if fixed_eng == null:
			b_errs += 1
			total_errs += 1
			ps.free()
			continue
		bot.play_battle(fixed_eng)
		if not fixed_eng.state.check_zone_invariant().is_empty():
			b_errs += 1
		var fixed_res: String = fixed_eng.state.result
		var fixed_t: int = fixed_eng.state.turn
		var fixed_hp_pct: float = (float(fixed_eng.state.player_hp) / float(maxi(1, fixed_eng.state.player_max_hp))) * 100.0
		var goal_str: String = "生存%dT" % fixed_eng.state.goal_turns if fixed_eng.state.goal_type == "survive_turns" else "歼灭全敌"

		var wins: int = 0
		var sum_t: float = 0.0
		var sum_hp: float = 0.0
		var deck_arr: Array = req.get("deck_overrides", []) as Array
		var mod_arr: Array[String] = []
		for mv: Variant in (req.get("module_ids", []) as Array):
			mod_arr.append(str(mv))
		var bopts: Dictionary = req.get("battle_opts", {}) as Dictionary
		for rep: int in range(multi_trials):
			var eng2: BattleEngine = BattleEngine.create_battle(
				gd,
				str(req.get("encounter_id", "")),
				str(req.get("core_id", "furnace")),
				fixed_seed + rep * 97,
				deck_arr,
				mod_arr,
				bopts
			)
			if eng2 == null:
				b_errs += 1
				continue
			bot.play_battle(eng2)
			if not eng2.state.check_zone_invariant().is_empty():
				b_errs += 1
			if eng2.state.result == "victory":
				wins += 1
				sum_t += float(eng2.state.turn)
				sum_hp += (float(eng2.state.player_hp) / float(maxi(1, eng2.state.player_max_hp))) * 100.0
		total_errs += b_errs
		var wf: float = float(maxi(1, wins))
		print("%-6s | %-20s | %-13s | %9d | %-8s | %6d | %7.1f%% | %8.1f%% | %5.2f | %5.1f%% | %4d" % [
			bid, str(bdef.get("name", bid)).left(18), goal_str, fixed_seed,
			fixed_res, fixed_t, fixed_hp_pct,
			float(wins) / float(multi_trials) * 100.0,
			sum_t / wf if wins > 0 else 0.0,
			sum_hp / wf if wins > 0 else 0.0,
			b_errs,
		])
		ps.free()
	bridge.free()
	print("Prologue 6-battle verification complete. total_errors=%d" % total_errs)


func _new_acc() -> Dictionary:
	return {
		"n": 0, "wins": 0, "hp_pct": 0.0, "ep": 0.0, "turns": 0.0,
		"od": 0.0, "col": 0.0, "react": 0.0, "rh": 0.0, "rd": 0.0,
		"pursuits": 0, "enemy_actions": 0,
	}


func _bucket_acc(map: Dictionary, key: String) -> Dictionary:
	if not map.has(key):
		map[key] = _new_acc()
	return map[key] as Dictionary


func _accumulate(acc: Dictionary, st: BattleState) -> void:
	acc["n"] = int(acc["n"]) + 1
	if st.result == "victory":
		acc["wins"] = int(acc["wins"]) + 1
		acc["hp_pct"] = float(acc["hp_pct"]) + (float(st.player_hp) / float(st.player_max_hp)) * 100.0
		acc["ep"] = float(acc["ep"]) + float(st.ep)
		acc["turns"] = float(acc["turns"]) + float(st.turn)
	acc["od"] = float(acc["od"]) + float(st.stats_overdrives)
	acc["col"] = float(acc["col"]) + float(st.stats_collisions)
	acc["react"] = float(acc["react"]) + float(st.stats_reactions)
	acc["rh"] = float(acc["rh"]) + float(st.stats_red_box_hit)
	acc["rd"] = float(acc["rd"]) + float(st.stats_red_box_dodged)
	acc["pursuits"] = int(acc["pursuits"]) + st.stats_pursuits
	acc["enemy_actions"] = int(acc["enemy_actions"]) + st.stats_enemy_actions


func _merge(dst: Dictionary, src: Dictionary) -> void:
	for k: Variant in src.keys():
		if typeof(src[k]) == TYPE_INT:
			dst[k] = int(dst[k]) + int(src[k])
		else:
			dst[k] = float(dst[k]) + float(src[k])


func _print_row(label: String, acc: Dictionary) -> void:
	var n: int = int(acc["n"])
	if n <= 0:
		return
	var wins: int = int(acc["wins"])
	var nf: float = float(n)
	var wf: float = float(maxi(1, wins))
	var acts: int = int(acc["enemy_actions"])
	var pursuit_pct: float = (float(int(acc["pursuits"])) / float(acts)) * 100.0 if acts > 0 else 0.0
	print("%s | %2d | %5.1f%% | %5.1f%% | %5.2f | %8.2f | %9.2f | %7.1f%% | %4.2f | %5.2f | %7.2f | %4.1f / %4.1f" % [
		label, n, float(wins) / nf * 100.0,
		float(acc["hp_pct"]) / wf if wins > 0 else 0.0,
		float(acc["ep"]) / wf if wins > 0 else 0.0,
		float(acc["turns"]) / wf if wins > 0 else 0.0,
		float(int(acc["pursuits"])) / nf, pursuit_pct,
		float(acc["od"]) / nf, float(acc["col"]) / nf, float(acc["react"]) / nf,
		float(acc["rh"]) / nf, float(acc["rd"]) / nf,
	])


func _build_archetype(gd: GameData, core_id: String) -> Dictionary:
	var core: Dictionary = gd.get_starter_core(core_id)
	var deck: Array = []
	for cid_var: Variant in (core.get("starter_deck", []) as Array):
		var cid: String = str(cid_var)
		var muts: Array[String] = []
		if cid == "pulse" and deck.is_empty():
			muts.append("echo")
		elif cid == "backdraft" and deck.size() == 2:
			muts.append("vent_discard")
		deck.append({ "card_id": cid, "mutations": muts })

	var mods: Array[String] = []
	if core_id == "furnace":
		deck.append({ "card_id": "deflagration", "mutations": [] })
		deck.append({ "card_id": "solar_beacon", "mutations": [] })
		deck.append({ "card_id": "ember_furnace_card", "mutations": [] })
		deck.append({ "card_id": "field_patch", "mutations": [] })
		mods = ["oxy_amplifier", "white_hot"]
	elif core_id == "catapult":
		deck.append({ "card_id": "battering_ram", "mutations": [] })
		deck.append({ "card_id": "gale_generator", "mutations": [] })
		deck.append({ "card_id": "sentry_drone_card", "mutations": [] })
		deck.append({ "card_id": "field_patch", "mutations": [] })
		mods = ["collision_refund", "overram_weaken"]
	elif core_id == "singularity":
		deck.append({ "card_id": "singularity_crush", "mutations": [] })
		deck.append({ "card_id": "gravity_anchor", "mutations": [] })
		deck.append({ "card_id": "gravity_beacon_card", "mutations": [] })
		deck.append({ "card_id": "field_patch", "mutations": [] })
		mods = ["opening_wells", "grav_light_core"]
	else:
		deck.append({ "card_id": "focus", "mutations": ["phase_zero"] })
		deck.append({ "card_id": "collapse_form", "mutations": [] })
		deck.append({ "card_id": "vent_cannon", "mutations": [] })
		deck.append({ "card_id": "field_patch", "mutations": [] })
		mods = ["phase_capacitor", "entropy_expander"]

	return { "deck": deck, "modules": mods }
