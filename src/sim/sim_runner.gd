extends SceneTree

const RUNS_PER_BUCKET: int = 50


func _initialize() -> void:
	var loaded: Dictionary = DataLoader.load_all("res://data")
	if not bool(loaded.get("ok", false)):
		push_error("DataLoader failed: %s" % str(loaded.get("errors", [])))
		quit(1)
		return
	var gd: GameData = loaded["data"] as GameData
	var bot: StrategyBot = StrategyBot.new()

	print("=== Card Rogue Headless Balance Simulator (N=%d per cell) ===" % RUNS_PER_BUCKET)
	print("\n[Bucket A: Zone 1 Starter 10-Card Baseline]")
	print("Core         | Encounter        | Win%   | AvgHP% | AvgEP | AvgTurns | OD/r | Col/r | React/r | RedHit/Dodge")
	print("-------------|------------------|--------|--------|-------|----------|------|-------|---------|-------------")

	var cores: Array[String] = ["furnace", "catapult", "singularity", "phase_prism"]
	var z1_encs: Array[String] = ["z1_riot_pair", "z1_alley_ambush", "z1_steam_elite", "z1_boss_sweeper"]
	for core_id: String in cores:
		for enc_id: String in z1_encs:
			_run_bucket(gd, bot, core_id, enc_id, [], [], 10000)

	print("\n[Bucket B: Mid/Late Built Archetype Decks vs Zone 2/3 Bosses]")
	print("Core         | Encounter           | Win%   | AvgHP% | AvgEP | AvgTurns | OD/r | Col/r | React/r | RedHit/Dodge")
	print("-------------|---------------------|--------|--------|-------|----------|------|-------|---------|-------------")

	var built_encs: Array[String] = ["z2_boss_smelter", "z2_boss_phase_hunter", "z3_boss_arbiter"]
	for core_id: String in cores:
		var cfg: Dictionary = _build_archetype(gd, core_id)
		var deck: Array = cfg["deck"] as Array
		var mods: Array[String] = cfg["modules"] as Array[String]
		for enc_id: String in built_encs:
			_run_bucket(gd, bot, core_id, enc_id, deck, mods, 50000)

	print("\nSimulation complete.")
	quit(0)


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


func _run_bucket(
	gd: GameData,
	bot: StrategyBot,
	core_id: String,
	enc_id: String,
	deck: Array,
	mods: Array[String],
	seed_base: int
) -> void:
	var wins: int = 0
	var sum_hp_pct: float = 0.0
	var sum_ep: float = 0.0
	var sum_turns: float = 0.0
	var sum_od: float = 0.0
	var sum_col: float = 0.0
	var sum_react: float = 0.0
	var sum_rh: float = 0.0
	var sum_rd: float = 0.0

	for i: int in range(RUNS_PER_BUCKET):
		var seed_val: int = seed_base + i * 97 + core_id.hash() % 1000 + enc_id.hash() % 1000
		var eng: BattleEngine = BattleEngine.create_battle(gd, enc_id, core_id, seed_val, deck, mods)
		bot.play_battle(eng)
		var st: BattleState = eng.state
		if st.result == "victory":
			wins += 1
			sum_hp_pct += (float(st.player_hp) / float(st.player_max_hp)) * 100.0
			sum_ep += float(st.ep)
			sum_turns += float(st.turn)
		sum_od += float(st.stats_overdrives)
		sum_col += float(st.stats_collisions)
		sum_react += float(st.stats_reactions)
		sum_rh += float(st.stats_red_box_hit)
		sum_rd += float(st.stats_red_box_dodged)

	var win_pct: float = (float(wins) / float(RUNS_PER_BUCKET)) * 100.0
	var avg_hp: float = sum_hp_pct / float(wins) if wins > 0 else 0.0
	var avg_ep: float = sum_ep / float(wins) if wins > 0 else 0.0
	var avg_t: float = sum_turns / float(wins) if wins > 0 else 0.0
	var n: float = float(RUNS_PER_BUCKET)
	print("%-12s | %-19s | %5.1f%% | %5.1f%% | %5.2f | %8.2f | %4.2f | %5.2f | %7.2f | %4.1f / %4.1f" % [
		core_id, enc_id, win_pct, avg_hp, avg_ep, avg_t,
		sum_od / n, sum_col / n, sum_react / n, sum_rh / n, sum_rd / n
	])
