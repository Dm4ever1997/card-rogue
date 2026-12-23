class_name PrologueMain
extends Node

const Z_HUD: int = 10
const Z_TITLE: int = 20
const Z_DIALOGUE: int = 30
const Z_NAME_INPUT: int = 40
const Z_WORLD_MAP: int = 42
const Z_CLUE_BOARD: int = 45
const Z_PUZZLE: int = 50
const Z_SHOP: int = 55
const Z_RETRY: int = 60
const Z_CONFIRM: int = 62
const Z_PAUSE: int = 70
const Z_ENDING: int = 80
const Z_FADE: int = 95

const AREA_SCENES: Dictionary = {
	"p1_pipe": "res://src/prologue/scenes/areas/p1_pipe.tscn",
	"p2_homes": "res://src/prologue/scenes/areas/p2_homes.tscn",
	"p3_bridge": "res://src/prologue/scenes/areas/p3_bridge.tscn",
	"p4_market": "res://src/prologue/scenes/areas/p4_market.tscn",
	"p5_dock": "res://src/prologue/scenes/areas/p5_dock.tscn",
	"p6_launch": "res://src/prologue/scenes/areas/p6_launch.tscn",
}

var gd: GameData = null
var p_data: PrologueData = null
var p_state: PrologueStateManager = null

var world_root: Node2D = null
var current_area: PrologueAreaBase = null
var player: ProloguePlayerController = null
var camera: Camera2D = null
var audio: PrologueAudio = null
var battle_bridge: PrologueBattleBridge = null

var ui_layer: CanvasLayer = null
var hud: PrologueHud = null
var title_overlay: PrologueTitleOverlay = null
var dialogue_box: PrologueDialogueBox = null
var name_modal: PrologueNameInputModal = null
var world_map: PrologueWorldMapOverlay = null
var clue_board: PrologueClueBoard = null
var wiring_puzzle: PrologueWiringPuzzle = null
var terminal_puzzle: PrologueTerminalPuzzle = null
var shop_recovery: PrologueShopRecoveryModal = null
var retry_modal: PrologueBattleRetryModal = null
var confirm_modal: PrologueConfirmModal = null
var pause_settings: ProloguePauseSettingsModal = null
var ending_overlay: PrologueEndingOverlay = null
var _fade_curtain: ColorRect = null

var _battle_hint_layer: CanvasLayer = null
var _battle_hint_panel: PanelContainer = null
var _battle_hint_lbl: Label = null
var _battle_hint_timer: float = 0.0
var _free_battle_layer: CanvasLayer = null
var _free_battle_screen: BattleScreen = null

var _in_gameplay: bool = false
var _in_battle: bool = false
var _pending_battle_to_start: String = ""
var _pending_puzzle_to_open: String = ""
var _pending_clue_tutorial: bool = false
var _pending_event_anchor_id: String = ""
var _pending_post_dialogue_action: String = ""
var _pending_transition: Dictionary = {}
var _active_battle_id: String = ""
var _portal_cooldown: float = 0.0
var _locked_portal_toast_cd: float = 0.0
var _is_transitioning: bool = false


func _ready() -> void:
	# 1. Load Core GameData & PrologueData
	var core_res: Dictionary = DataLoader.load_all("res://data")
	if not bool(core_res.get("ok", false)):
		push_error("PrologueMain: Core DataLoader failed: %s" % str(core_res.get("errors", [])))
		return
	gd = core_res.get("data") as GameData

	p_state = get_node_or_null("/root/PrologueState") as PrologueStateManager
	if p_state == null:
		p_state = PrologueStateManager.new()
		p_state.name = "PrologueStateLocal"
		add_child(p_state)
	if not p_state.ensure_data_loaded(gd):
		push_error("PrologueMain: PrologueData failed to load")
		return
	p_data = p_state.data

	# Fit main window neatly on real macOS Retina displays (skipped in headless)
	if DisplayServer.get_name() != "headless":
		(func() -> void:
			if is_inside_tree() and get_tree().current_scene == self:
				WindowFit.fit_main_window(get_window())
		).call_deferred()

	# 2. Build Core Nodes
	world_root = Node2D.new()
	world_root.name = "WorldRoot"
	add_child(world_root)

	audio = PrologueAudio.new()
	audio.name = "PrologueAudio"
	add_child(audio)

	battle_bridge = PrologueBattleBridge.new()
	battle_bridge.name = "PrologueBattleBridge"
	battle_bridge.layer = 20
	battle_bridge.battle_finished.connect(_on_battle_finished)
	battle_bridge.return_to_menu_requested.connect(_on_battle_return_requested)
	add_child(battle_bridge)

	_build_ui_layers()
	_connect_state_signals()

	# 3. Check optional zero-footprint stage jump env var (empty during normal play!)
	var env_stage: String = OS.get_environment("CARD_ROGUE_PROLOGUE_STAGE").strip_edges().to_lower()
	if env_stage != "":
		apply_stage_preset(env_stage)
	else:
		show_title()


func _build_ui_layers() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.name = "UiLayer"
	ui_layer.layer = 10
	add_child(ui_layer)

	hud = PrologueHud.new()
	hud.name = "PrologueHud"
	hud.z_index = Z_HUD
	hud.visible = false
	hud.clue_board_requested.connect(_on_hud_clue_board_requested)
	hud.pause_menu_requested.connect(_on_hud_pause_requested)
	hud.world_map_requested.connect(_on_hud_world_map_requested)
	ui_layer.add_child(hud)

	title_overlay = PrologueTitleOverlay.new()
	title_overlay.name = "TitleOverlay"
	title_overlay.z_index = Z_TITLE
	title_overlay.new_game_pressed.connect(_on_title_new_game)
	title_overlay.continue_pressed.connect(_on_title_continue)
	title_overlay.free_battle_pressed.connect(open_free_battle_demo)
	title_overlay.settings_pressed.connect(func() -> void: _open_pause_settings(false))
	title_overlay.quit_pressed.connect(func() -> void: get_tree().quit())
	ui_layer.add_child(title_overlay)

	dialogue_box = PrologueDialogueBox.new()
	dialogue_box.name = "DialogueBox"
	dialogue_box.z_index = Z_DIALOGUE
	dialogue_box.node_event_triggered.connect(_on_dialogue_node_event)
	dialogue_box.dialogue_finished.connect(_on_dialogue_finished)
	dialogue_box.blip_requested.connect(func() -> void: audio.play_sfx("dialogue_blip", -18.0))
	ui_layer.add_child(dialogue_box)

	name_modal = PrologueNameInputModal.new()
	name_modal.name = "NameInputModal"
	name_modal.z_index = Z_NAME_INPUT
	name_modal.name_confirmed.connect(_on_name_confirmed)
	ui_layer.add_child(name_modal)

	world_map = PrologueWorldMapOverlay.new()
	world_map.name = "WorldMapOverlay"
	world_map.z_index = Z_WORLD_MAP
	world_map.closed.connect(_on_modal_closed)
	world_map.fast_travel_requested.connect(_on_world_map_fast_travel)
	ui_layer.add_child(world_map)

	clue_board = PrologueClueBoard.new()
	clue_board.name = "ClueBoard"
	clue_board.z_index = Z_CLUE_BOARD
	clue_board.closed.connect(_on_modal_closed)
	clue_board.synth_succeeded.connect(_on_clue_synth_succeeded)
	clue_board.synth_failed.connect(func() -> void: audio.play_sfx("synth_fail", -8.0))
	ui_layer.add_child(clue_board)

	wiring_puzzle = PrologueWiringPuzzle.new()
	wiring_puzzle.name = "WiringPuzzle"
	wiring_puzzle.z_index = Z_PUZZLE
	wiring_puzzle.wire_snapped.connect(func() -> void: audio.play_sfx("wire_snap", -8.0))
	wiring_puzzle.puzzle_solved.connect(_on_wiring_solved)
	wiring_puzzle.closed.connect(_on_modal_closed)
	ui_layer.add_child(wiring_puzzle)

	terminal_puzzle = PrologueTerminalPuzzle.new()
	terminal_puzzle.name = "TerminalPuzzle"
	terminal_puzzle.z_index = Z_PUZZLE
	terminal_puzzle.key_pressed_sfx.connect(func() -> void: audio.play_sfx("term_key", -10.0))
	terminal_puzzle.error_sfx.connect(func() -> void: audio.play_sfx("term_err", -8.0))
	terminal_puzzle.puzzle_solved.connect(_on_terminal_solved)
	terminal_puzzle.closed.connect(_on_modal_closed)
	ui_layer.add_child(terminal_puzzle)

	shop_recovery = PrologueShopRecoveryModal.new()
	shop_recovery.name = "ShopRecoveryModal"
	shop_recovery.z_index = Z_SHOP
	shop_recovery.item_purchased.connect(_on_shop_item_purchased)
	shop_recovery.clues_recovered.connect(_on_clues_recovered)
	shop_recovery.closed.connect(_on_modal_closed)
	ui_layer.add_child(shop_recovery)

	retry_modal = PrologueBattleRetryModal.new()
	retry_modal.name = "BattleRetryModal"
	retry_modal.z_index = Z_RETRY
	retry_modal.retry_requested.connect(_on_retry_battle_requested)
	retry_modal.return_to_title_requested.connect(show_title)
	ui_layer.add_child(retry_modal)

	confirm_modal = PrologueConfirmModal.new()
	confirm_modal.name = "ConfirmModal"
	confirm_modal.z_index = Z_CONFIRM
	confirm_modal.confirmed.connect(_on_confirm_accepted)
	confirm_modal.cancelled.connect(func(_aid: String) -> void: _on_modal_closed())
	ui_layer.add_child(confirm_modal)

	pause_settings = ProloguePauseSettingsModal.new()
	pause_settings.name = "PauseSettingsModal"
	pause_settings.z_index = Z_PAUSE
	pause_settings.bind_audio(audio)
	pause_settings.text_speed_changed.connect(func(rate: float) -> void: dialogue_box.chars_per_sec = rate)
	pause_settings.arrow_toggled.connect(func(en: bool) -> void: hud.arrow_enabled = en)
	pause_settings.return_to_title_requested.connect(_on_pause_return_to_title)
	pause_settings.closed.connect(_on_modal_closed)
	ui_layer.add_child(pause_settings)

	ending_overlay = PrologueEndingOverlay.new()
	ending_overlay.name = "EndingOverlay"
	ending_overlay.z_index = Z_ENDING
	ending_overlay.open_clue_board_pressed.connect(func() -> void: clue_board.open_board(p_state, p_data, false))
	ending_overlay.free_battle_pressed.connect(open_free_battle_demo)
	ending_overlay.return_to_title_pressed.connect(show_title)
	ui_layer.add_child(ending_overlay)

	_fade_curtain = ColorRect.new()
	_fade_curtain.name = "PortalFadeCurtain"
	_fade_curtain.z_index = Z_FADE
	_fade_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_curtain.color = Color(0.02, 0.035, 0.07, 0.0)
	_fade_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_curtain.visible = false
	ui_layer.add_child(_fade_curtain)

	# Non-blocking Battle Teaching Hint Ribbon (layer 25, above BattleBridge layer 20)
	_battle_hint_layer = CanvasLayer.new()
	_battle_hint_layer.name = "BattleHintLayer"
	_battle_hint_layer.layer = 25
	add_child(_battle_hint_layer)

	_battle_hint_panel = PanelContainer.new()
	_battle_hint_panel.anchor_left = 0.25
	_battle_hint_panel.anchor_right = 0.75
	_battle_hint_panel.offset_top = 172.0
	_battle_hint_panel.offset_bottom = 208.0
	_battle_hint_panel.visible = false
	_battle_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battle_hint_panel.add_theme_stylebox_override("panel", PrologueTheme.make_pill(Color(0.05, 0.085, 0.15, 0.92), PrologueTheme.COL_GOLD, 16, 6))
	_battle_hint_layer.add_child(_battle_hint_panel)

	_battle_hint_lbl = Label.new()
	_battle_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_battle_hint_lbl.add_theme_font_size_override("font_size", 14)
	_battle_hint_lbl.add_theme_color_override("font_color", PrologueTheme.COL_GOLD_BRIGHT)
	_battle_hint_panel.add_child(_battle_hint_lbl)

	# Standalone Free Battle Demo Layer
	_free_battle_layer = CanvasLayer.new()
	_free_battle_layer.name = "FreeBattleLayer"
	_free_battle_layer.layer = 30
	add_child(_free_battle_layer)


func _connect_state_signals() -> void:
	if p_state == null:
		return
	if not p_state.clue_added.is_connected(_on_state_clue_added):
		p_state.clue_added.connect(_on_state_clue_added)
	if not p_state.save_completed.is_connected(_on_state_save_completed):
		p_state.save_completed.connect(_on_state_save_completed)


func _on_state_clue_added(clue_id: String, recovered: bool) -> void:
	if p_data == null or hud == null:
		return
	var cdef: Dictionary = p_data.get_clue(clue_id)
	var title: String = str(cdef.get("title", clue_id))
	var tag: String = "回收线索" if recovered else ("补充记录" if not bool(cdef.get("required", true)) else "获得线索")
	hud.show_toast("%s：%s · %s（Tab 查看）" % [tag, clue_id, title], 3.8)
	audio.play_sfx("clue_get", -7.0)
	_refresh_hud()


func _on_state_save_completed(ok: bool, _path: String) -> void:
	if ok and hud != null and _in_gameplay:
		hud.show_autosave_badge()


# ---------------------------------------------------------------------------
# Title / New Game / Continue / Free Battle Demo
# ---------------------------------------------------------------------------

func show_title() -> void:
	close_free_battle_demo()
	if _in_battle:
		battle_bridge.close_battle()
		_in_battle = false
		audio.set_battle_ducked(false)
	_hide_all_modals()
	_clear_world()
	_in_gameplay = false
	hud.visible = false
	ending_overlay.visible = false
	title_overlay.visible = true
	title_overlay.set_has_save(p_state.has_save())
	title_overlay.grab_default_focus()
	audio.set_area_ambience("title")


func _on_title_new_game() -> void:
	audio.play_sfx("ui_click", -8.0)
	if p_state.has_save():
		confirm_modal.open_confirm(
			"overwrite_new_game",
			"覆盖当前进度？",
			"当前已有序章存档，开始新游戏将覆盖原有记录。",
			"开始新游戏",
			"取消"
		)
	else:
		start_new_game()


func start_new_game(seed_override: int = 0) -> void:
	p_state.new_game(seed_override)
	p_state.save_game()
	_enter_gameplay_area(p_state.current_area, p_state.spawn_id)


func _on_title_continue() -> void:
	audio.play_sfx("ui_click", -8.0)
	if p_state.load_game():
		if p_state.prologue_complete:
			_open_ending_screen()
		else:
			_enter_gameplay_area(p_state.current_area, p_state.spawn_id, p_state.player_pos)
	else:
		start_new_game()


func open_free_battle_demo() -> void:
	close_free_battle_demo()
	audio.set_battle_ducked(true)
	var packed: PackedScene = load("res://src/ui/battle_screen.tscn") as PackedScene
	if packed == null:
		return
	_free_battle_screen = packed.instantiate() as BattleScreen
	_free_battle_screen.configure_shared(gd, null)
	_free_battle_screen.return_to_menu_requested.connect(close_free_battle_demo)
	_free_battle_layer.add_child(_free_battle_screen)
	title_overlay.visible = false
	ending_overlay.visible = false
	hud.visible = false


func close_free_battle_demo() -> void:
	if _free_battle_screen != null and is_instance_valid(_free_battle_screen):
		_free_battle_screen.queue_free()
	_free_battle_screen = null
	audio.set_battle_ducked(false)
	if not _in_gameplay:
		title_overlay.visible = true
		title_overlay.set_has_save(p_state.has_save())


# ---------------------------------------------------------------------------
# Area Loading & World Management
# ---------------------------------------------------------------------------

func _clear_world() -> void:
	if current_area != null and is_instance_valid(current_area):
		current_area.queue_free()
	current_area = null
	player = null
	camera = null


func _enter_gameplay_area(area_id: String, sp_id: String = "", pos_override: Vector2 = Vector2(-1.0, -1.0)) -> bool:
	if not AREA_SCENES.has(area_id):
		push_error("PrologueMain: unknown area '%s'" % area_id)
		return false
	_hide_all_modals()
	title_overlay.visible = false
	ending_overlay.visible = false
	_clear_world()

	var scene_path: String = str(AREA_SCENES[area_id])
	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		push_error("PrologueMain: failed to load area scene %s" % scene_path)
		return false
	var area_inst: PrologueAreaBase = packed.instantiate() as PrologueAreaBase
	if area_inst == null:
		return false
	world_root.add_child(area_inst)
	area_inst.build_area()
	area_inst.interact_requested.connect(_on_area_interact)
	area_inst.proximity_triggered.connect(_on_area_proximity)
	area_inst.portal_walked_in.connect(_on_portal_walked_in)
	area_inst.portal_locked_bumped.connect(_on_portal_locked_bumped)
	current_area = area_inst

	var chosen_spawn: String = sp_id if sp_id != "" else str(p_data.get_area(area_id).get("default_spawn", "start"))
	var spawn_pos: Vector2 = pos_override if (pos_override.x > 0.0 and pos_override.y > 0.0) else area_inst.get_spawn_position(chosen_spawn)
	p_state.enter_area(area_id, chosen_spawn, spawn_pos)

	# Spawn Hero 417 inside Area's YSortLayer + strictly clamped Camera2D
	player = ProloguePlayerController.new()
	player.name = "Hero417"
	player.step_tick.connect(func() -> void: audio.play_sfx("footstep", -15.0))
	area_inst.y_sort_layer.add_child(player)
	player.teleport_to(spawn_pos, "right")

	camera = Camera2D.new()
	camera.name = "PlayerCamera"
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(PrologueAreaBase.MAP_WIDTH)
	camera.limit_bottom = int(PrologueAreaBase.MAP_HEIGHT)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	player.add_child(camera)
	camera.make_current()

	_in_gameplay = true
	_portal_cooldown = 0.65
	hud.visible = true
	p_state.set_busy(false)
	area_inst.refresh_visual_state(p_state)
	audio.set_area_ambience(area_id)
	_refresh_hud()
	p_state.save_game()

	# First entry auto dialogue for P1
	if area_id == "p1_pipe" and not p_state.is_flag_true("p1_intro_shown"):
		p_state.set_flag("p1_intro_shown", true)
		_play_dialogue_id("d_p1_start")
	return true


func _process(delta: float) -> void:
	if _battle_hint_timer > 0.0:
		_battle_hint_timer -= delta
		if _battle_hint_timer <= 0.0 and _battle_hint_panel != null:
			_battle_hint_panel.visible = false

	if not _in_gameplay or _in_battle:
		return
	if p_state != null:
		p_state.playtime_seconds += delta
	if _portal_cooldown > 0.0:
		_portal_cooldown = maxf(0.0, _portal_cooldown - delta)
	if _locked_portal_toast_cd > 0.0:
		_locked_portal_toast_cd = maxf(0.0, _locked_portal_toast_cd - delta)

	var modal_open: bool = _is_any_modal_open() or _is_transitioning
	if hud != null:
		hud.set_explore_controls_visible(not modal_open)
		hud.set_dialogue_focus(dialogue_box != null and dialogue_box.visible)
	if player != null:
		player.input_locked = modal_open
		p_state.player_pos = player.position
		if hud != null:
			hud.update_minimap_player(player.position, player.facing)

	if current_area != null and player != null:
		var allow_auto: bool = (not modal_open and not p_state.busy)
		var allow_walkin: bool = (allow_auto and _portal_cooldown <= 0.0)
		var nearest: Dictionary = current_area.update_player_proximity(player.position, allow_auto, allow_walkin)
		hud.set_interact_prompt("" if modal_open else str(nearest.get("prompt", "")))

		# Update HUD edge objective arrow
		var obj_pos: Vector2 = current_area.get_active_objective_target(p_state)
		if obj_pos.x >= 0.0 and not modal_open:
			var diff: Vector2 = obj_pos - player.position
			hud.set_objective_direction(diff, diff.length() > 140.0)
		else:
			hud.set_objective_direction(Vector2.ZERO, false)


func _unhandled_input(ev: InputEvent) -> void:
	if not _in_gameplay or _in_battle or _is_transitioning or _is_any_modal_open():
		return
	if ev is InputEventKey:
		var ke: InputEventKey = ev as InputEventKey
		if not ke.pressed or ke.echo:
			return
		if ke.keycode == KEY_E or ke.keycode == KEY_SPACE:
			if current_area != null and player != null:
				if current_area.trigger_nearest_interact(player.position):
					get_viewport().set_input_as_handled()
		elif ke.keycode == KEY_M:
			get_viewport().set_input_as_handled()
			_on_hud_world_map_requested()
		elif ke.keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			_on_hud_clue_board_requested()
		elif ke.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_on_hud_pause_requested()


func _on_portal_walked_in(_portal_id: String, meta: Dictionary) -> void:
	if p_state.busy or _is_any_modal_open() or _is_transitioning or _portal_cooldown > 0.0:
		return
	_handle_area_exit(meta)


func _on_portal_locked_bumped(_portal_id: String, lock_hint: String) -> void:
	if _locked_portal_toast_cd > 0.0 or hud == null:
		return
	_locked_portal_toast_cd = 2.4
	hud.show_toast("通道锁定：%s" % lock_hint, 2.8)


# ---------------------------------------------------------------------------
# Hotspot Interaction & Story Trigger Chain (§6.1 - §6.6 & §7.2)
# ---------------------------------------------------------------------------

func _on_area_interact(hotspot_id: String, meta: Dictionary) -> void:
	if p_state.busy or _is_any_modal_open():
		return
	audio.play_sfx("ui_click", -10.0)
	_handle_hotspot(hotspot_id, meta)


func _on_area_proximity(hotspot_id: String, meta: Dictionary) -> void:
	if p_state.busy or _is_any_modal_open():
		return
	_handle_hotspot(hotspot_id, meta)


func _handle_hotspot(hotspot_id: String, meta: Dictionary) -> void:
	var htype: String = str(meta.get("type", ""))
	match htype:
		"leak":
			_handle_p1_leak(int(meta.get("leak_index", 1)))
		"optional_cache":
			if p_state.claim_reward_once("P1_TOOL_CACHE", { "shards": 10 }).get("claimed", false):
				hud.show_toast("获得光铸点 +10（遗落工具柜）")
				_play_dialogue_id("d_p1_tool_cache")
				p_state.save_game()
		"story_box":
			var lcnt: int = int(p_state.get_flag("p1_leaks", 0))
			if lcnt < 3:
				hud.show_toast("先修好管廊全部 3 处漏点（当前 %d/3）。" % lcnt)
				return
			_play_dialogue_id("d_p1_box_312")
		"exit":
			_handle_area_exit(meta)
		"npc":
			_handle_npc_dialogue(hotspot_id)
		"clue_object":
			_handle_clue_object(hotspot_id, str(meta.get("clue_id", "")))
		"event_anchor":
			_handle_event_anchor(str(meta.get("anchor_id", "")))
		"story_battle":
			_handle_story_battle(hotspot_id, str(meta.get("battle_id", "")))
		"optional_battle":
			var obid: String = str(meta.get("battle_id", ""))
			if not p_state.is_battle_won(obid):
				_start_prologue_battle(obid)
		"bridge_cross":
			_pending_post_dialogue_action = "p3_after_bridge_meet"
			_play_dialogue_id("d_p3_bridge_meet")
		"bridge_hop":
			if player != null and meta.has("dest_pos"):
				var dp: Vector2 = meta["dest_pos"] as Vector2
				var fd: String = str(meta.get("facing", "right"))
				audio.play_sfx("door_slide", -10.0)
				player.teleport_to(dp, fd)
				p_state.player_pos = dp
				p_state.save_game()
		"npc_418_clue":
			if not p_state.is_flag_true("clue_tutorial_done"):
				_play_dialogue_id("d_p3_clue_tutorial")
			else:
				_open_clue_board(false)
		"supply_shelf":
			var r: Dictionary = p_state.claim_reward_once("P4_SUPPLIES", {
				"supplies": { "oxygen": 2, "fuel": 4, "biomaterial": 1 },
			})
			if bool(r.get("claimed", false)):
				hud.show_toast("补给清点完成：氧气罐×2、燃料棒×4、生物材料×1")
				_play_dialogue_id("d_p4_supplies")
				p_state.save_game()
		"npc_seven":
			_handle_p4_seven()
		"shop":
			_open_shop_modal()
		"puzzle_wiring":
			if not p_state.is_flag_true("p4_c07") and not p_state.is_flag_true("p4_puzzle_available"):
				hud.show_toast("配电箱锁着。先去正门处理补给，再找 7 号拿回路图。")
				return
			if not p_state.is_flag_true("p4_lift_powered"):
				_play_dialogue_id("d_p4_wiring_intro")
			else:
				_open_wiring_puzzle()
		"puzzle_terminal":
			if not p_state.is_flag_true("p5_terminal_unlocked"):
				_play_dialogue_id("d_p5_terminal_intro")
			else:
				_open_terminal_puzzle()
		"upgrade_bench":
			var up: Dictionary = p_state.claim_p5_upgrade()
			if bool(up.get("claimed", false)):
				hud.show_toast("已安装模块：余熵扩容（每回合 EP 上限 +1）")
				_play_dialogue_id("d_p5_upgrade")
				p_state.save_game()
		"pre_supply":
			var pre: Dictionary = p_state.claim_b04_pre_supply()
			if bool(pre.get("claimed", false)):
				hud.show_toast("获得 418 战前补给：压缩氧气×2、过载线圈、坍缩协议")
				_play_dialogue_id("d_p6_pre_supply")
				p_state.save_game()
		"ending_board":
			if p_state.is_battle_won("B04"):
				_pending_post_dialogue_action = "p6_ending_credits"
				_play_dialogue_id("d_p6_takeoff")
	_refresh_area_and_hud()


func _handle_p1_leak(idx: int) -> void:
	var l1: bool = p_state.is_flag_true("p1_leak_1")
	var l2: bool = p_state.is_flag_true("p1_leak_2")
	if idx == 3 and (not l1 or not l2):
		hud.show_toast("下层两处漏点还没封紧，先修补下层漏点 1 和 2。")
		return
	p_state.set_flag("p1_leak_%d" % idx, true)
	var total: int = int(p_state.is_flag_true("p1_leak_1")) + int(p_state.is_flag_true("p1_leak_2")) + int(p_state.is_flag_true("p1_leak_3"))
	p_state.set_flag("p1_leaks", total)
	audio.play_sfx("leak_fix", -7.0)
	_play_dialogue_id("d_p1_leak_%d" % idx)
	p_state.save_game()


func _handle_npc_dialogue(hotspot_id: String) -> void:
	var area_def: Dictionary = p_data.get_area(p_state.current_area)
	for hs_raw: Variant in (area_def.get("hotspots", []) as Array):
		if typeof(hs_raw) == TYPE_DICTIONARY and str((hs_raw as Dictionary).get("id", "")) == hotspot_id:
			var hs: Dictionary = hs_raw as Dictionary
			var sf: String = str(hs.get("sets_flag", ""))
			if sf != "":
				p_state.set_flag(sf, true)
			_play_dialogue_id(str(hs.get("dialogue_id", "")))
			return


func _handle_clue_object(hotspot_id: String, clue_id: String) -> void:
	var area_def: Dictionary = p_data.get_area(p_state.current_area)
	var dlg_id: String = ""
	for hs_raw: Variant in (area_def.get("hotspots", []) as Array):
		if typeof(hs_raw) == TYPE_DICTIONARY and str((hs_raw as Dictionary).get("id", "")) == hotspot_id:
			dlg_id = str((hs_raw as Dictionary).get("dialogue_id", ""))
			break
	if dlg_id != "":
		_play_dialogue_id(dlg_id)
	elif clue_id != "":
		p_state.add_clue(clue_id, false)
	p_state.save_game()


func _handle_event_anchor(anchor_id: String) -> void:
	if p_state.is_event_resolved(anchor_id):
		return
	var vid: String = p_state.get_or_roll_event_variant(anchor_id)
	var vdef: Dictionary = p_data.get_event_variant(anchor_id, vid)
	if vdef.is_empty():
		return
	_pending_event_anchor_id = anchor_id
	var dlg_id: String = str(vdef.get("dialog_id", ""))
	var dlg: Dictionary = p_data.get_dialogue(dlg_id)
	var choices: Array = vdef.get("choices", []) as Array
	p_state.set_busy(true)
	if hud != null:
		hud.set_explore_controls_visible(false)
		hud.set_dialogue_focus(true)
	dialogue_box.start_dialogue(dlg_id, dlg.get("nodes", []) as Array, choices)


func _handle_story_battle(hotspot_id: String, battle_id: String) -> void:
	if p_state.is_battle_won(battle_id):
		return
	if battle_id == "B02" and not p_state.has_required_supplies():
		hud.show_toast("先到市场中段货架清点齐补给（氧2/燃4/生1）再前往正门。")
		return
	var area_def: Dictionary = p_data.get_area(p_state.current_area)
	var dlg_id: String = ""
	for hs_raw: Variant in (area_def.get("hotspots", []) as Array):
		if typeof(hs_raw) == TYPE_DICTIONARY and str((hs_raw as Dictionary).get("id", "")) == hotspot_id:
			dlg_id = str((hs_raw as Dictionary).get("dialogue_id", ""))
			break
	if dlg_id != "":
		_play_dialogue_id(dlg_id)
	else:
		_start_prologue_battle(battle_id)


func _handle_p4_seven() -> void:
	if not p_state.is_battle_won("B02"):
		hud.show_toast("7 号正盯着正门动静，先去清点补给并突破正门。")
		return
	if not p_state.is_flag_true("p4_c07"):
		_play_dialogue_id("d_p4_seven_main")
		return
	if not p_state.has_clue("C09") and not p_state.is_flag_true("p4_seven_listen_done"):
		p_state.set_flag("p4_seven_listen_done", true)
		_pending_post_dialogue_action = "open_seven_recovery"
		_play_dialogue_id("d_p4_seven_listen")
		return
	_open_recovery_modal()


func _handle_area_exit(meta: Dictionary) -> void:
	var target_area: String = str(meta.get("target_area", ""))
	var target_spawn: String = str(meta.get("target_spawn", "start"))
	if not p_state.can_transition(p_state.current_area, target_area):
		var reason: String = p_state.get_transition_lock_reason(p_state.current_area, target_area)
		hud.show_toast("通道锁定：%s" % reason, 3.0)
		return
	if bool(meta.get("confirm_no_return", false)):
		_pending_transition = { "area": target_area, "spawn": target_spawn }
		p_state.set_busy(true)
		confirm_modal.open_confirm(
			"enter_p6_no_return",
			"前往第五层 · 发射台？",
			"进入发射台后将无法返回黑市仓与旧船坞。\n如需兑换卡牌或找 7 号回收遗漏线索，请先返回准备。",
			"前往发射台",
			"回去准备"
		)
		return
	_transition_to_area_smooth(target_area, target_spawn)


func _transition_to_area_smooth(target_area: String, target_spawn: String) -> void:
	if _is_transitioning:
		return
	audio.play_sfx("door_slide", -8.0)
	if DisplayServer.get_name() == "headless" or _fade_curtain == null:
		_enter_gameplay_area(target_area, target_spawn)
		return
	_is_transitioning = true
	p_state.set_busy(true)
	_fade_curtain.visible = true
	_fade_curtain.color = Color(0.02, 0.035, 0.07, 0.0)
	var tw_out: Tween = create_tween()
	tw_out.tween_property(_fade_curtain, "color:a", 1.0, 0.125)
	await tw_out.finished
	if not is_inside_tree():
		_is_transitioning = false
		return
	_enter_gameplay_area(target_area, target_spawn)
	_is_transitioning = true
	p_state.set_busy(true)
	var tw_in: Tween = create_tween()
	tw_in.tween_property(_fade_curtain, "color:a", 0.0, 0.125)
	await tw_in.finished
	if is_inside_tree():
		_fade_curtain.visible = false
	_is_transitioning = false
	if not _is_any_modal_open() and not _in_battle:
		p_state.set_busy(false)


# ---------------------------------------------------------------------------
# Dialogue & Modal Callbacks
# ---------------------------------------------------------------------------

func _play_dialogue_id(dialogue_id: String) -> void:
	if dialogue_id == "" or p_data == null:
		return
	var dlg: Dictionary = p_data.get_dialogue(dialogue_id)
	if dlg.is_empty():
		return
	p_state.set_busy(true)
	if hud != null:
		hud.set_explore_controls_visible(false)
		hud.set_dialogue_focus(true)
	dialogue_box.start_dialogue(dialogue_id, dlg.get("nodes", []) as Array, [])


func _on_dialogue_node_event(node_data: Dictionary) -> void:
	for cid_var: Variant in (node_data.get("give_clues", []) as Array):
		p_state.add_clue(str(cid_var), false)
	var fset: Variant = node_data.get("flags_set", null)
	if typeof(fset) == TYPE_DICTIONARY:
		var fd: Dictionary = fset as Dictionary
		for k_var: Variant in fd.keys():
			p_state.set_flag(str(k_var), fd[k_var])
	var name_role: String = str(node_data.get("trigger_name_input", ""))
	if name_role != "":
		dialogue_box.set_paused_for_modal(true)
		var def_name: String = str(p_data.config.get("default_hero_name", "江渡")) if name_role == "hero" else str(p_data.config.get("default_guide_name", "苏未晞"))
		name_modal.open_for_role(name_role, def_name)
	var tb: String = str(node_data.get("trigger_battle", ""))
	if tb != "":
		_pending_battle_to_start = tb
	var tp: String = str(node_data.get("trigger_puzzle", ""))
	if tp != "":
		_pending_puzzle_to_open = tp
	if bool(node_data.get("trigger_clue_tutorial", false)) and not p_state.is_flag_true("clue_tutorial_done"):
		_pending_clue_tutorial = true
	_refresh_area_and_hud()


func _on_name_confirmed(role: String, final_name: String) -> void:
	audio.play_sfx("ui_click", -8.0)
	if role == "hero":
		p_state.set_hero_name(final_name)
	else:
		p_state.set_guide_name(final_name)
	p_state.save_game()
	dialogue_box.set_paused_for_modal(false)
	dialogue_box.advance_or_skip()


func _on_dialogue_finished(dialogue_id: String, choice_id: String) -> void:
	# 1. Resolve pending random event anchor
	if _pending_event_anchor_id != "":
		var aid: String = _pending_event_anchor_id
		_pending_event_anchor_id = ""
		var ev_res: Dictionary = p_state.trigger_event_anchor(aid, choice_id)
		if bool(ev_res.get("ok", false)):
			for eff: Dictionary in (ev_res.get("applied_effects", []) as Array):
				if str(eff.get("type", "")) == "shards":
					hud.show_toast("偶遇收获：光铸点 +%d" % int(eff.get("value", 0)))
				elif str(eff.get("type", "")) == "supply":
					hud.show_toast("偶遇收获：补给 +1")
			p_state.save_game()

	# 2. Special post-dialogue chains
	var post_act: String = _pending_post_dialogue_action
	_pending_post_dialogue_action = ""

	if dialogue_id == "d_p1_box_312":
		hud.show_toast("管廊熄灯！右侧检修门应急灯亮起。")
		p_state.save_game()
	elif dialogue_id == "d_p2_after_b01":
		hud.show_comm_bubble("418", "别停。往东跑。", "418", 4.5)
	elif post_act == "p3_after_bridge_meet":
		if player != null and current_area != null:
			player.teleport_to(current_area.get_spawn_position("after_bridge"), "right")
		p_state.save_game()
		_play_dialogue_id("d_p3_sky_observation")
		return
	elif post_act == "open_seven_recovery":
		_open_recovery_modal()
		return
	elif post_act == "p6_ending_credits":
		audio.play_sfx("takeoff", -4.0)
		_pending_post_dialogue_action = "show_ending_overlay"
		_play_dialogue_id("d_p6_ending_credits")
		return
	elif post_act == "show_ending_overlay":
		p_state.set_flag("prologue_complete", true)
		p_state.save_game()
		_open_ending_screen()
		return

	# 3. Pending triggered battle / puzzle / tutorial
	if _pending_battle_to_start != "":
		var bid: String = _pending_battle_to_start
		_pending_battle_to_start = ""
		_start_prologue_battle(bid)
		return
	if _pending_puzzle_to_open != "":
		var pid: String = _pending_puzzle_to_open
		_pending_puzzle_to_open = ""
		if pid == "p4_wiring":
			_open_wiring_puzzle()
			return
		elif pid == "p5_terminal":
			_open_terminal_puzzle()
			return
	if _pending_clue_tutorial:
		_pending_clue_tutorial = false
		_open_clue_board(true)
		return

	p_state.set_busy(false)
	if hud != null:
		hud.set_dialogue_focus(false)
	_refresh_area_and_hud()


func _open_clue_board(tutorial_mode: bool) -> void:
	p_state.set_busy(true)
	clue_board.open_board(p_state, p_data, tutorial_mode)


func _on_clue_synth_succeeded(synth_id: String, _result_text: String, question: String) -> void:
	audio.play_sfx("synth_ok", -6.0)
	hud.show_toast("得出结论 %s！解锁未解问题：「%s」" % [synth_id, question], 4.2)
	p_state.save_game()
	_refresh_area_and_hud()


func _open_wiring_puzzle() -> void:
	p_state.set_busy(true)
	wiring_puzzle.open_puzzle(p_state)


func _on_wiring_solved(_res: Dictionary) -> void:
	audio.play_sfx("term_unlock", -6.0)
	hud.show_toast("服务电梯恢复供电！获得 20 光铸点。")
	p_state.set_busy(false)
	p_state.save_game()
	_refresh_area_and_hud()


func _open_terminal_puzzle() -> void:
	p_state.set_busy(true)
	terminal_puzzle.open_terminal(p_state)


func _on_terminal_solved(_res: Dictionary) -> void:
	audio.play_sfx("term_unlock", -6.0)
	hud.show_toast("旧终端解锁！K-7 泊位闸锁已解除。")
	p_state.save_game()
	_refresh_area_and_hud()
	_play_dialogue_id("d_p5_k7_inspect")


func _open_shop_modal() -> void:
	p_state.set_busy(true)
	shop_recovery.open_shop(p_state, p_data, gd)


func _open_recovery_modal() -> void:
	p_state.set_busy(true)
	shop_recovery.open_recovery(p_state, p_data)


func _on_shop_item_purchased(card_id: String, _price: int) -> void:
	audio.play_sfx("clue_get", -8.0)
	var cdef: Dictionary = gd.get_card(card_id) if gd != null else {}
	hud.show_toast("已兑换卡牌：%s（加入持久牌组）" % str(cdef.get("name", card_id)))
	p_state.save_game()
	_refresh_hud()


func _on_clues_recovered(clue_ids: Array[String]) -> void:
	audio.play_sfx("synth_ok", -7.0)
	hud.show_toast("7 号已回收 %d 条遗漏线索：%s" % [clue_ids.size(), ", ".join(clue_ids)])
	p_state.save_game()
	_refresh_hud()


func _on_confirm_accepted(action_id: String) -> void:
	audio.play_sfx("door_slide", -8.0)
	if action_id == "overwrite_new_game":
		start_new_game()
	elif action_id == "enter_p6_no_return":
		var ta: String = str(_pending_transition.get("area", "p6_launch"))
		var ts: String = str(_pending_transition.get("spawn", "start"))
		_pending_transition = {}
		_enter_gameplay_area(ta, ts)


func _open_pause_settings(in_game: bool) -> void:
	if in_game:
		p_state.set_busy(true)
	pause_settings.bind_audio(audio)
	pause_settings.open_menu(p_state, gd, in_game)


func _on_hud_world_map_requested() -> void:
	if _in_battle or _is_transitioning:
		return
	if world_map.visible:
		world_map.close_map()
		return
	if _is_any_modal_open():
		return
	audio.play_sfx("ui_click", -10.0)
	p_state.set_busy(true)
	var obj_pos: Vector2 = current_area.get_active_objective_target(p_state) if current_area != null else Vector2(-1.0, -1.0)
	world_map.open_map(p_state, p_data, _compute_objective_text(), obj_pos, false)
	if hud != null:
		hud.set_explore_controls_visible(false)


func _get_fast_travel_spawn(area_id: String) -> String:
	if area_id == "p3_bridge" and p_state != null and p_state.is_flag_true("p3_bridge_crossed"):
		return "after_bridge"
	if area_id == "p5_dock":
		return "from_p4"
	if p_data != null:
		return str(p_data.get_area(area_id).get("default_spawn", "start"))
	return "start"


func _on_world_map_fast_travel(target_area: String) -> void:
	if _in_battle or _is_transitioning or p_state == null or world_map == null:
		return
	if not world_map.can_fast_travel_to(target_area):
		return
	world_map.close_map()
	var sp_id: String = _get_fast_travel_spawn(target_area)
	await _transition_to_area_smooth(target_area, sp_id)
	if is_inside_tree() and hud != null and p_data != null:
		var adef: Dictionary = p_data.get_area(target_area)
		hud.show_toast("已快速传送至 %s · %s" % [str(adef.get("floor", "")), str(adef.get("name", target_area))], 2.6)


func _on_hud_clue_board_requested() -> void:
	if _is_any_modal_open() or _in_battle:
		return
	var use_tut: bool = (p_state.is_flag_true("p3_sky_seen") and not p_state.is_flag_true("clue_tutorial_done") and p_state.has_clue("C01") and p_state.has_clue("C03") and p_state.has_clue("C04"))
	_open_clue_board(use_tut)


func _on_hud_pause_requested() -> void:
	if _is_any_modal_open() or _in_battle:
		return
	_open_pause_settings(true)


func _on_pause_return_to_title() -> void:
	if p_state != null:
		p_state.save_game()
	show_title()


func _on_modal_closed() -> void:
	if not _is_any_modal_open() and not _in_battle:
		p_state.set_busy(false)
	if hud != null:
		hud.set_dialogue_focus(false)
	_refresh_area_and_hud()


func _open_ending_screen() -> void:
	_hide_all_modals()
	hud.visible = false
	_in_gameplay = false
	if audio != null:
		audio.set_ending_music()
	ending_overlay.open_ending(p_state)


# ---------------------------------------------------------------------------
# Battle Bridge Integration (B01-B04 & O01-O02)
# ---------------------------------------------------------------------------

func _start_prologue_battle(battle_id: String) -> void:
	_active_battle_id = battle_id
	_in_battle = true
	p_state.save_game()
	hud.visible = false
	if player != null:
		player.input_locked = true
	audio.set_battle_ducked(true)

	var req: Dictionary = await battle_bridge.start_battle(battle_id, p_state, p_data, gd, null)
	if req.is_empty():
		_in_battle = false
		hud.visible = true
		audio.set_battle_ducked(false)
		p_state.set_busy(false)
		return

	# Show first-time non-blocking teaching hint if unseen
	var hints: Array = req.get("teaching_hints", []) as Array
	for h_raw: Variant in hints:
		if typeof(h_raw) == TYPE_DICTIONARY:
			var h: Dictionary = h_raw as Dictionary
			var hid: String = str(h.get("id", ""))
			if not p_state.has_seen_hint(hid):
				p_state.mark_hint_seen(hid)
				_battle_hint_lbl.text = "提示：%s" % str(h.get("text", ""))
				_battle_hint_panel.visible = true
				_battle_hint_timer = 4.2
				break


func _on_battle_finished(battle_id: String, outcome: String, _final_state: BattleState) -> void:
	battle_bridge.close_battle()
	_in_battle = false
	_battle_hint_panel.visible = false
	audio.set_battle_ducked(false)
	hud.visible = true

	if outcome != "victory":
		var bdef: Dictionary = p_data.get_battle(battle_id)
		p_state.set_busy(true)
		retry_modal.open_for_battle(battle_id, str(bdef.get("name", battle_id)))
		return

	p_state.save_game()
	_refresh_area_and_hud()

	# Post-victory dialogues for mandatory battles
	var post_dlg: String = ""
	if battle_id == "B01":
		post_dlg = "d_p2_after_b01"
	elif battle_id == "B02":
		post_dlg = "d_p4_after_b02"
	elif battle_id == "B03":
		post_dlg = "d_p5_after_b03"
	elif battle_id == "B04":
		post_dlg = "d_p6_after_b04"
	elif battle_id == "O01":
		hud.show_toast("击败失控搬运机！获得 60 光铸点 + 氧气罐×1。")
	elif battle_id == "O02":
		hud.show_toast("击败废弃巡逻机！获得 80 光铸点 + 燃料棒×1。")

	if post_dlg != "":
		_play_dialogue_id(post_dlg)
	else:
		p_state.set_busy(false)


func _start_battle_vfx_showcase() -> void:
	await _start_prologue_battle("B04")
	var scr: BattleScreen = battle_bridge.get_active_screen()
	if scr == null or scr.engine == null:
		return
	var eng: BattleEngine = scr.engine
	var st: BattleState = eng.state
	# Place rich ground effects across visible 6x3 tiles: fire, emp_field, gravity_well, oxygen
	GridSystem.place_tile(st, 8, "fire", 3, eng, false)
	GridSystem.place_tile(st, 9, "emp_field", 3, eng, false)
	GridSystem.place_tile(st, 10, "gravity_well", 3, eng, false)
	GridSystem.place_tile(st, 14, "oxygen", 3, eng, false)
	# Seed player statuses (verifies Chinese status dictionary + stat_* icons, 0 snake_case leaks!)
	st.player_statuses["burn_mult_turn"] = { "value": 50, "turns": 2 }
	st.player_statuses["next_thermal_extra_turn"] = { "value": 1, "turns": 2 }
	st.player_statuses["emp_vuln"] = { "value": 20, "turns": 1 }
	st.player_statuses["anchor_self"] = { "value": 1, "turns": 2 }
	st.player_shield = 800
	st.player_dodge = 1
	st.overload = 6500
	st.ep = maxi(4, st.ep_max)
	# Ensure playable cards are in hand
	if st.hand.is_empty():
		eng._create_card_instance("pulse", [], st.hand)
		eng._create_card_instance("ember_spark", [], st.hand)
		eng._create_card_instance("micro_well", [], st.hand)
	eng.drain_visual_events()
	scr.refresh_all(false)
	# On GPU runs, trigger a clean showcase burst after a short beat so screenshots capture new VFX
	if DisplayServer.get_name() != "headless" and is_inside_tree():
		var tmr: SceneTreeTimer = get_tree().create_timer(0.95, true, false, true)
		tmr.timeout.connect(func() -> void:
			if is_instance_valid(scr) and scr.vfx != null and scr._stage != null and scr.engine != null:
				var p_pos: Vector2 = scr._stage.get_tile_center_global(scr.engine.state.player_tile)
				var alive_e: Array[Dictionary] = scr.engine.state.get_alive_enemies()
				var e_tile: int = int(alive_e[0].get("tile", 10)) if not alive_e.is_empty() else 10
				var e_pos: Vector2 = scr._stage.get_tile_center_global(e_tile)
				scr.vfx.spawn_thermal_blast(p_pos, e_pos, true)
				scr.vfx.spawn_shield_ripple(p_pos, false)
				scr.vfx.spawn_gravity_implosion(scr._stage.get_tile_center_global(10), 96.0, false)
				scr.vfx.spawn_cross_slash(e_pos, 112.0, Color(1.98, 1.44, 0.36))
		)


func _on_retry_battle_requested(battle_id: String) -> void:
	audio.play_sfx("ui_click", -8.0)
	_start_prologue_battle(battle_id)


func _on_battle_return_requested(battle_id: String) -> void:
	battle_bridge.close_battle()
	_in_battle = false
	_battle_hint_panel.visible = false
	audio.set_battle_ducked(false)
	hud.visible = true
	var bdef: Dictionary = p_data.get_battle(battle_id)
	p_state.set_busy(true)
	retry_modal.open_for_battle(battle_id, str(bdef.get("name", battle_id)))


# ---------------------------------------------------------------------------
# HUD & Helpers
# ---------------------------------------------------------------------------

func _refresh_area_and_hud() -> void:
	if current_area != null:
		current_area.refresh_visual_state(p_state)
	_refresh_hud()


func _refresh_hud() -> void:
	if hud == null or p_state == null or p_data == null:
		return
	var area_def: Dictionary = p_data.get_area(p_state.current_area)
	var area_title: String = str(area_def.get("name", p_state.current_area))
	var obj_txt: String = _compute_objective_text()
	hud.sync_state(p_state, area_title, obj_txt)
	if current_area != null:
		var floor_tag: String = str(area_def.get("floor", ""))
		var short_nm: String = str(area_def.get("short_name", area_title))
		var mini_title: String = ("%s · %s" % [floor_tag, short_nm]) if floor_tag != "" else area_title
		hud.sync_minimap_snapshot(current_area.get_minimap_snapshot(p_state), mini_title)
		if player != null:
			hud.update_minimap_player(player.position, player.facing)


func _compute_objective_text() -> String:
	match p_state.current_area:
		"p1_pipe":
			var lc: int = int(p_state.get_flag("p1_leaks", 0))
			if lc < 3:
				return "目标：沿走道修补管廊漏点（%d/3）" % lc
			if not p_state.is_flag_true("p1_box_opened"):
				return "目标：前往上层平台撬开 312 号分线箱"
			return "目标：从右侧检修门离开管廊"
		"p2_homes":
			if not p_state.is_battle_won("B01"):
				return "目标：穿过聚居区主巷前往东口封锁点"
			return "目标：沿东口通道撤往第九层断桥"
		"p3_bridge":
			if not p_state.is_flag_true("p3_bridge_crossed"):
				return "目标：前往断桥西侧桥头与 418 会合"
			if not p_state.is_flag_true("clue_tutorial_done"):
				return "目标：按 Tab 打开线索板拼合 S01"
			return "目标：乘右上货梯下行前往第八层黑市仓"
		"p4_market":
			if not p_state.is_reward_claimed("P4_SUPPLIES"):
				return "目标：前往黑市货架清点补给（氧2/燃4/生1）"
			if not p_state.is_battle_won("B02"):
				return "目标：突破黑市东侧正门堵截"
			if not p_state.is_flag_true("p4_c07"):
				return "目标：找 7 号了解 312 号工程与后仓电梯"
			if not p_state.is_flag_true("p4_lift_powered"):
				return "目标：前往后仓配电箱完成接线通电"
			return "目标：乘后仓服务电梯前往第七层旧船坞"
		"p5_dock":
			if not p_state.is_flag_true("p5_terminal_unlocked"):
				return "目标：在旧船坞终端输入密码解锁 K-7"
			if not p_state.is_battle_won("B03"):
				return "目标：前往 K-7 泊位清除船坞守卫机"
			return "目标：乘右上发射台升降机前往第五层发射台"
		"p6_launch":
			if not p_state.is_flag_true("p6_pre_supply_claimed"):
				return "目标：沿栈桥与 418 汇合领取战前补给"
			if not p_state.is_battle_won("B04"):
				return "目标：迎战凡恩清道机群（撑过 8 回合）"
			return "目标：登上 K-7 维护艇起飞离开夜城"
	return "目标：探索夜城"


func _is_any_modal_open() -> bool:
	return (
		dialogue_box.visible
		or name_modal.visible
		or world_map.visible
		or clue_board.visible
		or wiring_puzzle.visible
		or terminal_puzzle.visible
		or shop_recovery.visible
		or retry_modal.visible
		or confirm_modal.visible
		or pause_settings.visible
		or ending_overlay.visible
		or title_overlay.visible
	)


func _hide_all_modals() -> void:
	dialogue_box.visible = false
	name_modal.visible = false
	world_map.visible = false
	clue_board.visible = false
	wiring_puzzle.visible = false
	terminal_puzzle.visible = false
	shop_recovery.visible = false
	retry_modal.visible = false
	confirm_modal.visible = false
	pause_settings.visible = false


# ---------------------------------------------------------------------------
# Zero-Footprint Deterministic Stage Preset Hook (CARD_ROGUE_PROLOGUE_STAGE)
# ---------------------------------------------------------------------------

func apply_stage_preset(stage_key: String) -> void:
	match stage_key:
		"title":
			show_title()
		"p1":
			p_state.new_game(398001)
			p_state.set_flag("p1_intro_shown", true)
			_enter_gameplay_area("p1_pipe", "start")
		"p1_minimap":
			p_state.new_game(398001)
			p_state.set_flag("p1_intro_shown", true)
			p_state.set_flag("p1_leak_1", true)
			p_state.set_flag("p1_leaks", 1)
			_enter_gameplay_area("p1_pipe", "start", Vector2(560.0, 855.0))
		"world_map":
			p_state.new_game(398001)
			p_state.set_flag("p1_intro_shown", true)
			p_state.set_flag("p1_box_opened", true)
			p_state.record_battle_result("B01", "victory")
			p_state.set_flag("p3_bridge_crossed", true)
			p_state.set_flag("p3_sky_seen", true)
			p_state.set_flag("clue_tutorial_done", true)
			for cid: String in ["C01", "C02", "C03", "C04", "C06", "C07"]:
				p_state.add_clue(cid, false)
			p_state.attempt_synth(["C01", "C03", "C04"])
			p_state.claim_reward_once("P4_SUPPLIES", { "supplies": { "oxygen": 2, "fuel": 4, "biomaterial": 1 } })
			p_state.record_battle_result("B02", "victory")
			p_state.set_flag("p4_c07", true)
			p_state.set_flag("p4_puzzle_available", true)
			p_state.solve_p4_wiring({ "lighting": "red", "power": "yellow", "access": "blue" })
			p_state.add_shards(60)
			_enter_gameplay_area("p4_market", "start", Vector2(820.0, 780.0))
			_on_hud_world_map_requested()
		"p2":
			p_state.new_game(398001)
			p_state.set_flag("p1_box_opened", true)
			_enter_gameplay_area("p2_homes", "start")
		"p3":
			p_state.new_game(398001)
			p_state.set_flag("p3_bridge_crossed", true)
			_enter_gameplay_area("p3_bridge", "after_bridge")
		"p3_clue_board":
			p_state.new_game(398001)
			for cid: String in ["C01", "C02", "C03", "C04", "C06"]:
				p_state.add_clue(cid, false)
			p_state.set_flag("p3_bridge_crossed", true)
			p_state.set_flag("p3_sky_seen", true)
			_enter_gameplay_area("p3_bridge", "after_bridge")
			_open_clue_board(true)
		"p4_market":
			p_state.new_game(398001)
			p_state.add_shards(80)
			_enter_gameplay_area("p4_market", "start")
		"p4_wiring":
			p_state.new_game(398001)
			p_state.set_flag("p4_battle2_won", true)
			p_state.set_flag("p4_c07", true)
			p_state.set_flag("p4_puzzle_available", true)
			_enter_gameplay_area("p4_market", "from_p5")
			_open_wiring_puzzle()
		"p4_shop":
			p_state.new_game(398001)
			p_state.add_shards(100)
			_enter_gameplay_area("p4_market", "start")
			_open_shop_modal()
		"p5_dock":
			p_state.new_game(398001)
			p_state.set_flag("p4_lift_powered", true)
			_enter_gameplay_area("p5_dock", "from_p4")
			if player != null:
				player.teleport_to(Vector2(1020.0, 845.0), "up")
		"p5_terminal":
			p_state.new_game(398001)
			p_state.set_flag("p4_lift_powered", true)
			_enter_gameplay_area("p5_dock", "from_p4")
			_open_terminal_puzzle()
		"p6":
			p_state.new_game(398001)
			p_state.set_flag("p5_battle3_won", true)
			_enter_gameplay_area("p6_launch", "start")
		"p6_boss":
			p_state.new_game(398001)
			p_state.set_flag("p5_battle3_won", true)
			p_state.claim_p5_upgrade()
			p_state.claim_b04_pre_supply()
			_enter_gameplay_area("p6_launch", "retry_b04")
			_start_prologue_battle("B04")
		"battle_vfx_showcase":
			p_state.new_game(398001)
			p_state.set_flag("p5_battle3_won", true)
			p_state.claim_p5_upgrade()
			p_state.claim_b04_pre_supply()
			_enter_gameplay_area("p6_launch", "retry_b04")
			_start_battle_vfx_showcase()
		"ending":
			p_state.new_game(398001)
			for cid: String in p_data.clue_order:
				p_state.add_clue(cid, false)
			p_state.attempt_synth(["C01", "C03", "C04"])
			p_state.attempt_synth(["C06", "C11", "C12"])
			p_state.attempt_synth(["C07", "C08", "C10"])
			p_state.add_shards(40)
			p_state.playtime_seconds = 1842.0
			p_state.record_battle_result("B01", "victory")
			p_state.record_battle_result("B02", "victory")
			p_state.record_battle_result("B03", "victory")
			p_state.record_battle_result("B04", "victory")
			p_state.record_battle_result("O01", "victory")
			p_state.claim_b04_pre_supply()
			p_state.set_flag("prologue_complete", true)
			_open_ending_screen()
		_:
			show_title()
