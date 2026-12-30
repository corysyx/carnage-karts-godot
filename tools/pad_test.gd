extends SceneTree
## Joypad checks without a joypad: godot --headless --path . --fixed-fps 60 -s tools/pad_test.gd
var r: Node
var bad := 0
func check(n: String, ok: bool) -> void:
	print("PAD ", "ok   " if ok else "FAIL ", n)
	if not ok: bad += 1
func btn(b: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0; e.button_index = b as JoyButton; e.pressed = down; e.pressure = 1.0 if down else 0.0
	Input.parse_input_event(e)
func axis(a: int, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0; e.axis = a as JoyAxis; e.axis_value = v
	Input.parse_input_event(e)
func wait(n: int) -> void:
	for _i in n: await process_frame
func tap(b: int) -> void:
	btn(b, true); await wait(4); btn(b, false); await wait(4)
func _init() -> void:
	r = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(r)
	await wait(5)
	r.hud.touch_mode = true          # pretend to be a phone
	r.begin_mode("quick")
	await wait(10)
	while r.state != "countdown": await process_frame
	check("phone shows the tap meter", r.hud.sm_on)
	check("phone drives itself", r.player_input().thr == 1.0)
	await tap(JOY_BUTTON_DPAD_DOWN)
	check("joypad takes over from touch", Pad.on and not r.hud.touch_mode and not r.hud.sm_on)
	check("no self-driving with a joypad", r.player_input().thr == 0.0)
	while r.cd > 0.35: await process_frame
	btn(JOY_BUTTON_A, true)
	while r.state == "countdown": await process_frame
	await wait(2)
	check("start boost from A just before GO", r.player.boost > 0.5)
	check("A drives", r.player_input().thr == 1.0)
	btn(JOY_BUTTON_A, false); axis(JOY_AXIS_TRIGGER_RIGHT, 0.6); await wait(3)
	check("right trigger drives", r.player_input().thr == 1.0)
	axis(JOY_AXIS_TRIGGER_RIGHT, 0.0); axis(JOY_AXIS_TRIGGER_LEFT, 0.9); await wait(3)
	check("left trigger brakes", r.player_input().thr == -1.0)
	axis(JOY_AXIS_TRIGGER_LEFT, 0.0); axis(JOY_AXIS_LEFT_X, 0.58); await wait(3)
	check("half stick = half steer", absf(r.player_input().steer - 0.5) < 0.02)
	axis(JOY_AXIS_LEFT_X, 0.1); await wait(3)
	check("small stick drift ignored", r.player_input().steer == 0.0)
	btn(JOY_BUTTON_RIGHT_SHOULDER, true); await wait(3)
	check("RB drifts", r.player_input().drift)
	btn(JOY_BUTTON_RIGHT_SHOULDER, false)
	# one press backwards: joypad X, d-pad down, and E on the keyboard
	for b in [JOY_BUTTON_X, JOY_BUTTON_DPAD_DOWN, -1]:
		for p in r.projectiles: p.node.queue_free()
		r.projectiles.clear()
		r.player.ko = 0.0; r.player.stun = 0.0
		r.player.items = ["boost", "saw"]; r.player.sel = 0
		if b >= 0:
			await tap(b)
		else:
			for dn in [true, false]:
				var e := InputEventKey.new()
				e.physical_keycode = KEY_E; e.pressed = dn
				Input.parse_input_event(e)
				await wait(4)
		var sw: Array = r.projectiles.filter(func(p): return p.type == "saw" and p.owner == r.player)
		check("%s sends the saw backwards in one press" % ("E" if b < 0 else "joypad %d" % b), sw.size() == 1 and Vector2(cos(sw[0].a), sin(sw[0].a)).dot(r.player.forward()) < -0.5 and r.player.items[0] == "boost")
	await tap(JOY_BUTTON_DPAD_UP)
	# a rocket behind the player: rumble builds, and the counter wins its own rumble
	for p in r.projectiles: p.node.queue_free()
	r.projectiles.clear()
	r.player.items = ["slime", "mine"]; r.player.sel = 0; r.player.ko = 0.0; r.player.invuln = 0.0; r.player.shield = 0.0
	for k in r.racers:                 # nobody else in the way
		if not k.is_player: k.place_on_grid((r.player.seg + 300 + k.idx * 8) % r.world.N, 0.0)
	var sh: Kart = r.racers[0]
	var bk: Vector3 = r.player.behind(8.0)
	sh.pos = Vector2(bk.x, bk.z); sh.a = r.player.a; sh.speed = r.player.speed; sh.z = bk.y; sh.seg = (r.player.seg - 16 + r.world.N) % r.world.N
	r._fire(sh, "rocket", 1, r.player, 7001)
	var rk: Dictionary = r.projectiles[-1]
	Pad.stop_rumble(); Pad.last_rumble = ""
	while rk.get("hover_t", 0.0) < 0.6 and r.projectiles.has(rk): await process_frame
	check("rocket hovers behind the player", rk.get("mode", "") == "hover")
	Pad.rumble("lock", 0.5)
	check("lock-on rumbles", Pad.last_rumble == "lock")
	btn(JOY_BUTTON_X, true); await wait(4); btn(JOY_BUTTON_X, false)
	var tw: float = r.race_time + 0.3
	while r.race_time < tw: await process_frame
	check("X picks the mine over the slime and blows up the rocket", not r.projectiles.has(rk) and r.player.ko <= 0.0 and r.player.items == ["slime", null])
	check("counter rumbles", Pad.last_rumble == "counter")
	Pad.stop_rumble()
	for b in [JOY_BUTTON_LEFT_SHOULDER]:
		r.player.ko = 0.0
		r.player.items = ["boost", null]; r.player.sel = 0
		await tap(b)
		check("item button %d uses item" % b, r.player.items[0] == null)
	r.player.items = ["slime", "boost"]; r.player.sel = 0
	await tap(JOY_BUTTON_DPAD_UP)
	check("d-pad up swaps", r.player.sel == 1)
	axis(JOY_AXIS_LEFT_Y, 1.0); await wait(3)
	check("stick down aims back", r.aim_dir() == -1)
	axis(JOY_AXIS_LEFT_Y, 0.0)
	var cm: int = r.cam_mode
	await tap(JOY_BUTTON_BACK)
	check("camera button", r.cam_mode != cm)
	r.set_cam_mode(cm)
	await tap(JOY_BUTTON_START)
	check("start pauses", r.paused)
	await tap(JOY_BUTTON_START)
	check("start resumes", not r.paused)
	Pad.stop_rumble(); Pad.last_rumble = ""
	r.fx.event("boost")
	check("boost rumbles", Pad.last_rumble == "boost")
	Pad.rumble("drift", 1.0)
	check("weak buzz does not cut a strong one", Pad.last_rumble == "boost")
	Pad.rumble("ko")
	check("knock-out beats boost", Pad.last_rumble == "ko")
	Pad.stop_rumble(); Pad.last_rumble = ""; Pad.rumble_on = false
	r.fx.event("hit")
	check("rumble off means off", Pad.last_rumble == "")
	Pad.rumble_on = true
	Input.joy_connection_changed.emit(0, false)
	await wait(3)
	check("unplugging pauses the race", r.paused and not Pad.on)
	r.toggle_pause()
	btn(JOY_BUTTON_A, true); await wait(3); btn(JOY_BUTTON_A, false); await wait(3)
	r.hud.show_results()
	r.state = "results"
	await create_timer(1.0).timeout
	var f := root.gui_get_focus_owner()
	check("results highlight a button", f is Button and f.is_visible_in_tree())
	r.hud.to_menu()
	r.hud.show_screen("online")
	await wait(3)
	r.hud.code_edit.grab_focus(); await wait(2)
	await tap(JOY_BUTTON_A)
	await tap(JOY_BUTTON_DPAD_RIGHT)
	await tap(JOY_BUTTON_A)
	check("typing a code with the joypad: '%s'" % r.hud.code_edit.text, r.hud.code_edit.text == "B")
	await tap(JOY_BUTTON_B)
	check("B goes back", r.hud.cur_screen == "title")
	print("PAD done, %d failed" % bad)
	quit()
