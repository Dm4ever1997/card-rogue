extends SceneTree

const TEST_SAVE_PATH: String = "user://test_prologue_vfx_bgm_brand_save.json"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await _run_all()
	_cleanup_save()
	ArtRegistry.clear_cache()
	PrologueTheme.clear_cache()
	UnitToken.clear_shared_mesh()
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func assert_eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])


func assert_true(cond: bool, label: String) -> void:
	assert_eq(cond, true, label)


func _cleanup_save() -> void:
	for p: String in [TEST_SAVE_PATH, TEST_SAVE_PATH + ".bak", TEST_SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _run_all() -> void:
	await process_frame
	var tests: Array[String] = [
		"test_original_three_bgm_tracks_and_modes",
		"test_brand_assets_icns_and_project_config",
		"test_all_27_commercial_icons_load",
		"test_k7_liftoff_tactical_drill_and_ui_polish",
		"test_battle_hud_no_english_keys_and_vfx_lifecycle",
		"test_battle_vfx_showcase_preset",
		"test_handoff_readme_and_spec_images_no_broken_links",
	]
	for t: String in tests:
		var ok_res: Variant = await call(t)
		if ok_res != true:
			failed += 1
			push_error("FAIL %s: did not finish (runtime error?)" % t)


func test_original_three_bgm_tracks_and_modes() -> bool:
	var aud: PrologueAudio = PrologueAudio.new()
	root.add_child(aud)
	await process_frame

	var info: Dictionary = aud.get_bgm_track_info()
	var buses: Dictionary = info.get("buses", {}) as Dictionary
	assert_true(bool(buses.get("bgm", false)), "PrologueBgm bus registered")
	assert_true(bool(buses.get("ambient", false)), "PrologueAmb bus registered")
	assert_true(bool(buses.get("sfx", false)), "PrologueSfx bus registered")

	var tracks: Dictionary = info.get("tracks", {}) as Dictionary
	var expected_len: Dictionary = {
		"main_bgm": Vector2(235.0, 245.0),
		"planet_ambient": Vector2(18.0, 22.0),
		"intro_bgm": Vector2(30.0, 34.0),
	}
	for k_var: Variant in expected_len.keys():
		var k: String = str(k_var)
		var td: Dictionary = tracks.get(k, {}) as Dictionary
		assert_true(bool(td.get("loaded", false)), "BGM track loaded: %s" % k)
		assert_true(bool(td.get("loop", false)), "BGM track loop enabled: %s" % k)
		var lsec: float = float(td.get("length_sec", 0.0))
		var rng_v: Vector2 = expected_len[k_var] as Vector2
		assert_true(lsec >= rng_v.x and lsec <= rng_v.y, "BGM track %s length %.2fs in [%.0f, %.0f]" % [k, lsec, rng_v.x, rng_v.y])

	aud.set_area_ambience("title")
	assert_eq(aud.active_bgm_mode, "title", "title mode active")
	assert_eq(aud.current_bgm_track, "intro_bgm", "title plays intro_bgm")

	aud.set_area_ambience("p1_pipe")
	assert_eq(aud.active_bgm_mode, "explore", "explore mode active on P1")
	assert_eq(aud.current_bgm_track, "main_bgm", "explore plays main_bgm")

	aud.set_battle_ducked(true)
	assert_eq(aud.active_bgm_mode, "battle", "battle mode active when ducked")
	assert_eq(aud.current_bgm_track, "main_bgm", "combat keeps main_bgm continuous")

	aud.set_battle_ducked(false)
	assert_eq(aud.active_bgm_mode, "explore", "returns to explore mode after battle")

	aud.set_ending_music()
	assert_eq(aud.active_bgm_mode, "ending", "ending mode active")
	assert_eq(aud.current_bgm_track, "intro_bgm", "ending switches gently to intro_bgm")

	aud.queue_free()
	await process_frame
	return true


func test_brand_assets_icns_and_project_config() -> bool:
	var emblem: Texture2D = PrologueTheme.load_branding("logo_emblem.png")
	assert_true(emblem != null, "logo_emblem.png loads")
	if emblem != null:
		assert_eq(emblem.get_size(), Vector2(512.0, 512.0), "logo_emblem.png is 512x512")

	var icon: Texture2D = PrologueTheme.load_branding("app_icon.png")
	assert_true(icon != null, "app_icon.png loads")
	if icon != null:
		assert_eq(icon.get_size(), Vector2(1024.0, 1024.0), "app_icon.png is 1024x1024")

	var ornament: Texture2D = PrologueTheme.load_branding("title_banner_ornament.png")
	assert_true(ornament != null, "title_banner_ornament.png loads")
	if ornament != null:
		assert_eq(ornament.get_size(), Vector2(768.0, 96.0), "title_banner_ornament.png is 768x96")

	var icns_path: String = "res://assets/branding/app_icon.icns"
	assert_true(FileAccess.file_exists(icns_path), "app_icon.icns exists")
	var f_icns: FileAccess = FileAccess.open(icns_path, FileAccess.READ)
	if f_icns != null:
		assert_true(f_icns.get_length() > 100000, "app_icon.icns non-trivial multi-res size")
		f_icns.close()

	assert_eq(str(ProjectSettings.get_setting("application/config/name", "")), "逆熵-候鸟", "project.godot config/name is 逆熵-候鸟")
	assert_eq(str(ProjectSettings.get_setting("application/config/icon", "")), "res://assets/branding/app_icon.png", "project.godot config/icon points to app_icon.png")

	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(1280, 720)
	root.add_child(vp)
	var title_ui: PrologueTitleOverlay = PrologueTitleOverlay.new()
	vp.add_child(title_ui)
	await process_frame
	assert_true(title_ui.get_emblem_texture() != null, "TitleOverlay mounts logo_emblem")
	assert_true(title_ui.get_ornament_texture() != null, "TitleOverlay mounts title_banner_ornament")
	var leaked_card_rogue: bool = false
	for node: Node in title_ui.find_children("*", "Label", true, false):
		var lbl: Label = node as Label
		if lbl.text.to_lower().contains("card rogue"):
			leaked_card_rogue = true
	assert_eq(leaked_card_rogue, false, "TitleOverlay contains zero Card Rogue text")
	vp.queue_free()
	await process_frame
	return true


func test_all_27_commercial_icons_load() -> bool:
	var icon_ids: Array[String] = [
		"elem_kinetic", "elem_thermal", "elem_gravity",
		"intent_attack", "intent_defend", "intent_pursuit", "intent_hazard", "intent_special",
		"stat_hp", "stat_shield", "stat_ep", "stat_overload", "stat_burn", "stat_emp",
		"stat_dodge", "stat_weak", "stat_resist", "tile_gravity_well", "tile_oxygen",
		"map_player", "map_quest", "map_clue", "map_battle", "map_shop",
		"map_door", "map_elevator", "map_k7",
	]
	assert_eq(icon_ids.size(), 27, "expected 27 commercial icons")
	for iid: String in icon_ids:
		var tex: Texture2D = ArtRegistry.get_icon_texture(iid)
		assert_true(tex != null, "icon loads: %s" % iid)
		if tex != null:
			assert_eq(tex.get_size(), Vector2(128.0, 128.0), "icon %s is 128x128" % iid)
	return true


func test_k7_liftoff_tactical_drill_and_ui_polish() -> bool:
	# 1. Bespoke K-7 liftoff artwork: 512x384 RGBA transparent corners
	var k7_tex: Texture2D = PrologueTheme.load_prop("k7_liftoff.png")
	assert_true(k7_tex != null, "k7_liftoff.png loads")
	if k7_tex != null:
		assert_eq(k7_tex.get_size(), Vector2(512.0, 384.0), "k7_liftoff.png is 512x384")
		var img: Image = k7_tex.get_image()
		if img != null:
			var w: int = img.get_width()
			var h: int = img.get_height()
			assert_true(img.get_pixel(0, 0).a == 0.0, "k7_liftoff top-left corner transparent")
			assert_true(img.get_pixel(w - 1, 0).a == 0.0, "k7_liftoff top-right corner transparent")
			assert_true(img.get_pixel(0, h - 1).a == 0.0, "k7_liftoff bottom-left corner transparent")
			assert_true(img.get_pixel(w - 1, h - 1).a == 0.0, "k7_liftoff bottom-right corner transparent")

	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(1280, 720)
	root.add_child(vp)

	# 2. Title & Ending use "战术演练" (zero demo wording) & Ending mounts k7_liftoff.png
	var title_ui: PrologueTitleOverlay = PrologueTitleOverlay.new()
	vp.add_child(title_ui)
	var end_ui: PrologueEndingOverlay = PrologueEndingOverlay.new()
	vp.add_child(end_ui)
	await process_frame

	var title_has_drill: bool = false
	var title_has_demo: bool = false
	for b_node: Node in title_ui.find_children("*", "Button", true, false):
		var bt: String = (b_node as Button).text
		if bt == "战术演练":
			title_has_drill = true
		if bt.contains("演示") or bt.contains("实验室"):
			title_has_demo = true
	assert_true(title_has_drill, "TitleOverlay has 战术演练 button")
	assert_eq(title_has_demo, false, "TitleOverlay has 0 demo wording")
	var sub_pill: PanelContainer = title_ui.find_child("PrologueSubPill", true, false) as PanelContainer
	assert_true(sub_pill != null, "P2-A: TitleOverlay mounts PrologueSubPill")
	if sub_pill != null:
		var pill_sb: StyleBoxFlat = sub_pill.get_theme_stylebox("panel") as StyleBoxFlat
		assert_true(pill_sb != null and pill_sb.content_margin_left >= 34.0 and pill_sb.content_margin_right >= 34.0, "P2-A: 序章 · 断光 pill has >=34px left/right padding")
		assert_eq(sub_pill.find_child("BrassIndustrialFrame", true, false), null, "P2-A: brass corners drawn directly on outer PanelContainer (not inner child)")
		var sub_lbl: Label = sub_pill.find_child("PrologueSubLabel", true, false) as Label
		assert_true(sub_lbl != null, "P2-A: PrologueSubLabel present inside PrologueSubPill")
		if sub_lbl != null:
			var inset_v: float = float(sub_pill.get_meta("brass_frame_inset", 4.0))
			var arm_v: float = float(sub_pill.get_meta("brass_frame_arm", 10.0))
			var left_clear: float = sub_lbl.position.x - (inset_v + arm_v)
			var right_clear: float = (sub_pill.size.x - inset_v - arm_v) - (sub_lbl.position.x + sub_lbl.size.x)
			assert_true(left_clear >= 16.0 and right_clear >= 16.0, "P2-A: >=16px clearance between brass L-corners and text (L=%.1f R=%.1f)" % [left_clear, right_clear])

	var end_has_drill: bool = false
	var end_has_demo: bool = false
	for eb_node: Node in end_ui.find_children("*", "Button", true, false):
		var ebt: String = (eb_node as Button).text
		if ebt == "战术演练":
			end_has_drill = true
		if ebt.contains("演示") or ebt.contains("实验室"):
			end_has_demo = true
	assert_true(end_has_drill, "EndingOverlay has 战术演练 button")
	assert_eq(end_has_demo, false, "EndingOverlay has 0 demo wording")
	assert_true(end_ui.get_k7_texture() != null and end_ui.get_k7_texture().resource_path.ends_with("k7_liftoff.png"), "EndingOverlay mounts k7_liftoff.png")

	# 3. Settings modal: live % labels and dynamic 返回/继续 [Esc]
	var ps_modal: ProloguePauseSettingsModal = ProloguePauseSettingsModal.new()
	vp.add_child(ps_modal)
	await process_frame
	ps_modal.open_menu(null, null, false)
	assert_eq(ps_modal._close_btn.text, "返回 [Esc]", "Settings opened from title shows 返回 [Esc]")
	assert_true(ps_modal._master_pct_lbl.text.ends_with("%"), "Settings slider shows live % readout")
	ps_modal.open_menu(null, null, true)
	assert_eq(ps_modal._close_btn.text, "继续 [Esc]", "Settings opened in-game shows 继续 [Esc]")

	# 4. Dialogue focus hides duplicate avatar when half-body portrait exists
	var dlg_ui: PrologueDialogueBox = PrologueDialogueBox.new()
	vp.add_child(dlg_ui)
	await process_frame
	dlg_ui.start_dialogue("test_focus", [{ "speaker": "418", "portrait_id": "418", "text": "测试对话聚焦。" }], [])
	assert_eq(dlg_ui._avatar_frame.visible, false, "DialogueBox hides duplicate square avatar when large portrait is shown")
	assert_eq(dlg_ui._right_portrait.visible, true, "DialogueBox shows large 418 half-body portrait")

	vp.queue_free()
	await process_frame
	return true


func test_battle_hud_no_english_keys_and_vfx_lifecycle() -> bool:
	var packed: PackedScene = load("res://src/ui/battle_screen.tscn") as PackedScene
	assert_true(packed != null, "battle_screen.tscn loads")
	if packed == null:
		return true

	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(1280, 720)
	root.add_child(vp)
	var bs: BattleScreen = packed.instantiate() as BattleScreen
	vp.add_child(bs)
	await process_frame
	await process_frame

	bs.start_new_battle("furnace", "z1_riot_pair", 2026, false)
	await process_frame

	var st: BattleState = bs.engine.state
	st.player_statuses["burn_mult_turn"] = { "value": 50, "turns": 1 }
	st.player_statuses["next_thermal_extra_turn"] = { "value": 1, "turns": 1 }
	st.player_statuses["emp_vuln"] = { "value": 20, "turns": 1 }
	st.player_statuses["anchor_self"] = { "value": 1, "turns": 2 }
	st.player_shield = 600
	st.player_dodge = 1
	bs.refresh_all(false)
	await process_frame

	var snake_re: RegEx = RegEx.new()
	snake_re.compile("[a-z]+_[a-z]+")
	var status_txt: String = bs._ui_player_status_lbl.text
	assert_true(snake_re.search(status_txt) == null, "player status bar has zero English snake_case keys (got: %s)" % status_txt)
	assert_true(status_txt.contains("灼烧增幅"), "status bar translates burn_mult_turn to Chinese")
	assert_true(status_txt.contains("热能延燃"), "status bar translates next_thermal_extra_turn to Chinese")
	assert_true(status_txt.contains("干扰易伤"), "status bar translates emp_vuln to Chinese")
	assert_true(status_txt.contains("稳态锚定"), "status bar translates anchor_self to Chinese")

	var p_tip: Dictionary = bs._stage.get_tooltip_at_tile(st.player_tile)
	var p_body: String = str(p_tip.get("body", ""))
	assert_true(snake_re.search(p_body) == null, "player tooltip has zero English snake_case keys (got: %s)" % p_body)

	# Exercise all Wave 2 upgraded VFX methods & verify clean teardown
	var p_center: Vector2 = bs._stage.get_tile_center_global(st.player_tile)
	var e_center: Vector2 = bs._stage.get_tile_center_global(9)
	bs.vfx.spawn_kinetic_pierce(p_center, e_center, true)
	bs.vfx.spawn_thermal_blast(p_center, e_center, true)
	bs.vfx.spawn_gravity_implosion(e_center, 112.0, true)
	bs.vfx.spawn_shield_ripple(p_center, false)
	bs.vfx.spawn_shield_ripple(e_center, true)
	bs.vfx.spawn_cross_slash(e_center, 118.0, UiTheme.COL_GOLD)
	assert_true(bs.vfx.get_active_vfx_count() >= 10, "VfxLayer spawns rich multi-element & shield VFX")
	bs.vfx.clear_transient()
	assert_eq(bs.vfx.get_active_vfx_count(), 0, "VfxLayer clear_transient leaves 0 active particles")

	vp.queue_free()
	await process_frame
	return true


func test_battle_vfx_showcase_preset() -> bool:
	_cleanup_save()
	var autoload_ps: PrologueStateManager = root.get_node_or_null("PrologueState") as PrologueStateManager
	if autoload_ps != null:
		autoload_ps.set_save_path_for_test(TEST_SAVE_PATH)
	var packed: PackedScene = load("res://src/prologue/scenes/prologue_main.tscn") as PackedScene
	if packed == null:
		return false
	var main_node: PrologueMain = packed.instantiate() as PrologueMain
	root.add_child(main_node)
	await process_frame
	main_node.p_state.set_save_path_for_test(TEST_SAVE_PATH)
	main_node.apply_stage_preset("battle_vfx_showcase")
	await process_frame
	await process_frame
	await process_frame

	var scr: BattleScreen = main_node.battle_bridge.get_active_screen()
	assert_true(scr != null and scr.engine != null, "battle_vfx_showcase launches live BattleScreen")
	if scr != null and scr.engine != null:
		var st: BattleState = scr.engine.state
		assert_eq(str(st.tile_effects[8].get("kind", "")), "fire", "showcase places fire tile")
		assert_eq(str(st.tile_effects[9].get("kind", "")), "emp_field", "showcase places emp_field tile")
		assert_eq(str(st.tile_effects[10].get("kind", "")), "gravity_well", "showcase places gravity_well tile")
		assert_eq(str(st.tile_effects[14].get("kind", "")), "oxygen", "showcase places oxygen tile")
		assert_true(st.hand.size() >= 3, "showcase has playable cards in hand")
		var snake_re: RegEx = RegEx.new()
		snake_re.compile("[a-z]+_[a-z]+")
		assert_true(snake_re.search(scr._ui_player_status_lbl.text) == null, "showcase HUD has 0 English status key leaks")
		main_node.battle_bridge.close_battle()
		main_node._in_battle = false

	main_node.queue_free()
	await process_frame
	await process_frame
	return true


func test_handoff_readme_and_spec_images_no_broken_links() -> bool:
	assert_true(FileAccess.file_exists("res://HANDOFF.md"), "HANDOFF.md exists at repo root")
	assert_true(FileAccess.file_exists("res://README.md"), "README.md exists at repo root")
	var f_ho: FileAccess = FileAccess.open("res://HANDOFF.md", FileAccess.READ)
	if f_ho != null:
		var ho_txt: String = f_ho.get_as_text()
		f_ho.close()
		assert_true(ho_txt.contains("逆熵-候鸟"), "HANDOFF.md references official brand 逆熵-候鸟")
		assert_true(ho_txt.contains("battle_vfx_showcase"), "HANDOFF.md documents battle_vfx_showcase preset")
		assert_true(ho_txt.contains("17 岁"), "HANDOFF.md locks 418=17 age rule")

	var expected_imgs: Array[String] = [
		"00-overview.png", "01-p1-pipe.png", "02-p2-homes.png", "03-p3-bridge.png",
		"04-p4-market.png", "05-p5-dock.png", "06-p6-launch.png", "07-clue-board.png",
	]
	for fn: String in expected_imgs:
		assert_true(FileAccess.file_exists("res://docs/prologue-spec-images/" + fn), "spec image archived: %s" % fn)

	var spec_path: String = "res://docs/PROLOGUE_SPEC_V1_1.md"
	assert_true(FileAccess.file_exists(spec_path), "PROLOGUE_SPEC_V1_1.md exists")
	var f_sp: FileAccess = FileAccess.open(spec_path, FileAccess.READ)
	if f_sp != null:
		var sp_txt: String = f_sp.get_as_text()
		f_sp.close()
		var img_re: RegEx = RegEx.new()
		img_re.compile("!\\[[^\\]]*\\]\\(([^)]+)\\)")
		var matches: Array[RegExMatch] = img_re.search_all(sp_txt)
		assert_true(matches.size() >= 8, "PROLOGUE_SPEC_V1_1.md contains all 8 diagram image links")
		var broken: int = 0
		for m: RegExMatch in matches:
			var rel: String = m.get_string(1).strip_edges()
			var full: String = "res://docs/" + rel
			if not FileAccess.file_exists(full):
				broken += 1
				push_error("Broken image link in PROLOGUE_SPEC_V1_1.md: %s" % rel)
		assert_eq(broken, 0, "PROLOGUE_SPEC_V1_1.md has 0 broken image links")
	return true
