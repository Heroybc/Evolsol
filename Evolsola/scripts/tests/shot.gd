extends Node
## Shot — 真窗口截图（开发验证用，不进发布包）。必须非 headless 运行。
## 环境变量：
##   EVOLSOLA_SHOT_MODE = menu | table | showdown | end | rules | deck
##   EVOLSOLA_SHOT_SIZE = 390x844（先改真实窗口尺寸再实例化，验证响应式）
##   EVOLSOLA_SHOT_INSET = 48（模拟宿主顶部悬浮框占用的 CSS 像素）
##   EVOLSOLA_SHOT_BAND = 1（把安全区画成半透明红带，肉眼核对遮挡）
##   EVOLSOLA_SHOT_PATH = 输出 png（默认 res://build/shots/<mode>_<size>.png）
##   EVOLSOLA_SHOT_SEED = 种子（默认 7）

var app: Control


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _advance_to_human(max_steps: int = 3000) -> void:
	var guard := 0
	while guard < max_steps:
		guard += 1
		if Game.is_over():
			return
		if bool(Game.S.get("awaitingContinue", false)):
			return
		var r: String = Game.step()
		if r == "human":
			return
		elif r == "ai":
			Game.ai_act()
		elif r == "skip":
			continue
		elif r == "showdown":
			continue
		else:
			return


func _play_full(max_steps: int = 6000) -> void:
	var guard := 0
	while guard < max_steps:
		guard += 1
		if Game.is_over():
			return
		if bool(Game.S.get("awaitingContinue", false)):
			Game.continue_round()
			continue
		var r: String = Game.step()
		if r == "human":
			var me: Dictionary = Game.S["players"][0]
			var need := maxi(0, int(Game.S["currentBet"]) - int(me["roundBet"]))
			if need > int(me["chips"]):
				Game.human_allin()
			else:
				Game.human_call()
		elif r == "ai":
			Game.ai_act()
		elif r == "skip":
			continue
		elif r == "showdown":
			continue
		else:
			return


func _setup_rogue(mode: String, seed_val: int) -> void:
	app._screen = "rogue"
	Rogue.start({"seed": seed_val})
	match mode:
		"rogue_select":
			pass
		"rogue_skip":
			Rogue.skip_blind()
		"rogue_shop":
			Rogue.begin_blind()
			Rogue.R["coins"] = 140
			Rogue.open_shop()
		"rogue_relic":
			Rogue.begin_blind()
			Rogue.R["tier"] = 1
			Rogue.relic_choice()
		"rogue_clear":
			Rogue.begin_blind()
			Rogue.B["score"] = int(Rogue.B["target"]) + 600
			Rogue.clear_blind()
		"rogue_cashout":
			Rogue.begin_blind()
			Rogue.R["tier"] = 8
			Rogue.R["blindsCleared"] = 24
			Rogue.R["totalScore"] = 1234567
			Rogue.pending = {"kind": "cashout", "base_cleared": true}
		"rogue_end", "rogue_reports", "rogue_replay":
			Rogue.begin_blind()
			Rogue.toggle_sel(0)
			Rogue.toggle_sel(1)
			Rogue.play_cards()
			Rogue.R["tier"] = 3
			Rogue.R["blind"] = 1
			Rogue.R["totalScore"] = 123456
			Rogue.R["bestPlay"] = 45678
			Rogue.R["blindsCleared"] = 11
			Rogue.R["coins"] = 57
			Rogue.end_run(true, "cashout")
		"rogue_jokers":
			Rogue.R["coins"] = 78
			for jid in ["guyu", "xiazhi", "chonglou", "taiyi"]:
				for j in RogueDefs.JOKERS:
					if str(j["id"]) == jid:
						Rogue.R["jokers"].append({"def": j, "cost": 0})
			for rid in ["tonghu", "yuheng"]:
				for r in RogueDefs.RELICS:
					if str(r["id"]) == rid:
						Rogue.R["relics"].append(r)
			Rogue.begin_blind()
			Rogue.toggle_sel(0)
			Rogue.toggle_sel(2)
			Rogue.toggle_sel(4)
		_:
			Rogue.begin_blind()
			Rogue.toggle_sel(0)
			Rogue.toggle_sel(1)
			Rogue.play_cards()
			Rogue.toggle_sel(0)
			Rogue.toggle_sel(2)
			Rogue.toggle_sel(3)


func _ready() -> void:
	var size_env := OS.get_environment("EVOLSOLA_SHOT_SIZE")
	if size_env != "":
		var ps := size_env.to_lower().split("x")
		if ps.size() == 2:
			get_window().size = Vector2i(int(ps[0]), int(ps[1]))
			await get_tree().process_frame
			await get_tree().process_frame
	var mode := OS.get_environment("EVOLSOLA_SHOT_MODE")
	if mode == "":
		mode = "menu"
	var inset_env := OS.get_environment("EVOLSOLA_SHOT_INSET")
	if inset_env != "":
		OS.set_environment("EVOLSOLA_TOP_INSET", inset_env)
	var seed_val := int(OS.get_environment("EVOLSOLA_SHOT_SEED")) if OS.get_environment("EVOLSOLA_SHOT_SEED") != "" else 7
	Data.load_all()
	Data.CFG["music"] = 0
	Data.CFG["last_mode"] = 2
	Game.S = {}

	app = load("res://scenes/Main.tscn").instantiate()
	add_child(app)
	await _wait(0.4)

	if mode.begins_with("rogue"):
		_setup_rogue(mode, seed_val)
		app._render()
		await get_tree().process_frame
		if mode == "rogue_rules":
			app._show_rogue_rules()
		elif mode == "rogue_ach":
			app._show_achievements()
		elif mode == "rogue_reports":
			app._show_reports()
		elif mode == "rogue_replay":
			app._show_replay_run(Replay.last(), 2)
		elif mode == "rogue_daily":
			app._show_daily_entry()
		elif mode == "rogue_hand":
			app._show_rogue_cards()
	elif mode != "menu" and mode != "rules":
		app._screen = "table"
		var pc_n := int(OS.get_environment("EVOLSOLA_SHOT_PLAYERS")) if OS.get_environment("EVOLSOLA_SHOT_PLAYERS") != "" else 3
		Game.start_game(int(OS.get_environment("EVOLSOLA_SHOT_GAMEMODE")) if OS.get_environment("EVOLSOLA_SHOT_GAMEMODE") != "" else 2, pc_n, seed_val)
		if mode == "table":
			_advance_to_human()
			if OS.get_environment("EVOLSOLA_SHOT_LATE") == "1":
				Game.S["community"]["past"] = [Game.S["players"][1]["open"], Game.S["players"][2]["open"]]
				Game.S["round"] = 4
				app._render()
		elif mode == "showdown":
			_advance_to_human()
			var guard := 0
			while guard < 300 and not bool(Game.S.get("awaitingContinue", false)) and not Game.is_over():
				guard += 1
				if bool(Game.S.get("awaitingContinue", false)):
					break
				var r: String = Game.step()
				if r == "human":
					Game.human_call()
				elif r == "ai":
					Game.ai_act()
				elif r == "showdown":
					continue
				elif r == "skip":
					continue
				else:
					break
		elif mode == "end":
			_play_full()
		app._render()
		await get_tree().process_frame
		if mode == "showdown":
			app._show_showdown()
		elif mode == "end":
			app._show_end()
		elif mode == "deck":
			app._show_deck()
	elif mode == "rules":
		app._render()
		app._show_rules(2)

	await _wait(0.35)
	if OS.get_environment("EVOLSOLA_SHOT_BAND") != "" and app._top_inset > 0.5:
		var band := ColorRect.new()
		band.color = Color(0.85, 0.12, 0.1, 0.28)
		band.position = Vector2.ZERO
		band.size = Vector2(app._logical.x, app._top_inset)
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		app.add_child(band)
		await _wait(0.1)

	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var out := OS.get_environment("EVOLSOLA_SHOT_PATH")
	if out == "":
		out = "res://build/shots/%s_%s.png" % [mode, (size_env if size_env != "" else "1280x800")]
	var abs_path := out
	if out.begins_with("res://"):
		abs_path = ProjectSettings.globalize_path(out)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := img.save_png(abs_path)
	print("SHOT ", mode, " -> ", abs_path, " err=", err, " size=", img.get_width(), "x", img.get_height())
	await _wait(0.1)
	get_tree().quit(0)
