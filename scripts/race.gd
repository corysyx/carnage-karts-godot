extends Node3D
## Game flow: menu -> countdown -> race -> results. Owns the racers, camera,
## item boxes, projectiles, and wires up HUD, gore and sound.

const ITEMS := ["rocket", "saw", "mine", "slime", "boost", "shield", "fakebox", "beehive"]
const ITEM_NAME := {"rocket": "Carrot Rocket", "saw": "Buzz Saw", "mine": "Spike Mine", "slime": "Slime Puddle", "boost": "Sugar Rush", "shield": "Bubble Shield", "fakebox": "Zap Box", "beehive": "Beehive"}
const KILL_LINES := ["turned you into jam!", "popped you like a juice box!", "made a critter smoothie out of you!", "sent you to the big meadow in the sky!"]
const SPLAT_LINES := ["SPLAT! You turned {n} into jam!", "SQUISH! {n} is now road paint!", "KABLOOEY! Bye bye, {n}!", "{n} went everywhere!"]
const MODES := ["quick", "gp", "tt"]
const MODE_NAME := {"quick": "Quick Race", "gp": "Grand Prix", "tt": "Time Trial"}
const GP_POINTS := [10, 8, 6, 4, 2, 1]
const DIFF_NAME := ["Easy", "Normal", "Hard"]
const DIFF_MUL := [0.9, 1.0, 1.07]

var world: WorldGen
var gore: Gore
var hud: Hud
var cam: Camera3D
var racers: Array[Kart] = []
var order: Array[Kart] = []
var player: Kart
var projectiles: Array[Dictionary] = []
var boxes: Array[Dictionary] = []
var state := "menu"
var paused := false
var t := 0.0
var race_time := 0.0
var cd := 0.0
var go_t := 0.0
var fin_t := 0.0
var finish_count := 0
var last_num := 4
var gas_press_cd := 9.0
var pad: Pad
var shake := 0.0
var hit_flash := 0.0
var zap_flash := 0.0
var buzz_t := 0.0
var cam_a := 0.0
var cam_h := 5.0
var bump_a := 0.0             # bumper cam: smoothed heading
var bump_up := Vector3.UP     # bumper cam: smoothed road tilt
var bump_was := false
var selected := 0
var gore_level := 1
var msgs: Array[Dictionary] = []
var item_pressed := false
var log_slow := false          # ?fps=1 also notes hitches in the browser console
var back_pressed := false     # the one-press "send it backwards" button
var aim := 0
var touch_steer := 0.0
var touch_brake := false
var touch_drift := false
var touch_back := false
## Camera modes: 0 close, 1 normal, 2 far, 3 bumper (first person)
# index 0 was the old Close cam (removed); kept so saved settings and the rest stay in step
const CAM_NAME := ["Normal", "Normal", "Far", "Bumper"]
var cam_mode := 1
var settings := ConfigFile.new()
var autotest := false
var shots: Array = []
var shot_dir := ""
# modes and options
var mode := "quick"
var map_idx := 0
var loaded_map := -1
var laps := 3
var difficulty := 1
## Speed classes (like 50cc / 100cc / 150cc).
const SPEED_NAME := ["Eco", "Normal", "Pro Sport"]
const SPEED_MUL := [1.0, 1.25, 1.5]
var speed_class := 1
var net_speed := 1
var gp_round := 0
var gp_points := [0, 0, 0, 0, 0, 0]      # by species index
var gp_last: Array = []                   # last race: [{sp_idx, place, pts}]
var tt_record := false
var menu_view := "orbit"                  # "orbit" (track) or "garage" (character showcase)
var net: Net
var fx: Fx
var view: View3D               # draws the 3D picture and puts it on screen
var net_roster: Array = []                 # online: [[sp_idx, owner net id], ...] per grid slot
var net_diff := 1
var pid_n := 0

func _ready() -> void:
	randomize()
	settings.load("user://settings.cfg")
	_perf_flags()
	gore_level = settings.get_value("game", "gore", 1)
	selected = settings.get_value("game", "critter", 0)
	laps = settings.get_value("game", "laps", 3)
	difficulty = settings.get_value("game", "difficulty", 1)
	speed_class = clampi(int(settings.get_value("game", "speed_class", 1)), 0, 2)
	cam_mode = clampi(int(settings.get_value("video", "cam_mode", 1)), 1, 3)
	map_idx = settings.get_value("game", "map", 0)
	Env.setup(self)
	Env.set_shadows(settings.get_value("video", "shadows", true))
	add_child(Sfx.new())
	net = Net.new()
	net.race = self
	add_child(net)
	Sfx.volume = settings.get_value("audio", "volume", 1.0)
	gore = Gore.new()
	add_child(gore)
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.far = 600.0
	view = View3D.new()
	add_child(view)
	view.setup(self)
	view.vp.add_child(cam)
	cam.make_current()
	fx = Fx.new()
	add_child(fx)
	fx.setup(self)
	load_map(map_idx)
	hud = Hud.new()
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.setup(self)
	pad = Pad.new()
	add_child(pad)
	pad.setup(self, hud)
	view.apply()
	var web_demo := OS.has_feature("web") and str(JavaScriptBridge.eval("location.hash", true)) == "#demo"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shot_dir = arg.substr(8)
			shots = [2.0, 9.0, 18.0, 30.0, 45.0, 60.0]
		if arg.begins_with("--map="):
			load_map(int(arg.substr(6)))
		if arg.begins_with("--mode="):
			mode = arg.substr(7)
	var uargs := OS.get_cmdline_user_args()
	if not OS.has_feature("web"):
		for a in uargs:
			if a.begins_with("--menushot="):
				add_child(load("res://tools/lobbyshot.gd").new())
			if a.begins_with("--conceptfx="):
				add_child.call_deferred(load("res://tools/concept_fx.gd").new())
			if a.begins_with("--conceptdrive="):
				add_child.call_deferred(load("res://tools/concept_drive.gd").new())
			if a.begins_with("--concept="):
				add_child.call_deferred(load("res://tools/concept_test.gd").new())
			if a.begins_with("--goretest="):
				add_child.call_deferred(load("res://tools/gore_test.gd").new())
			if a.begins_with("--loadtest="):
				add_child.call_deferred(load("res://tools/load_test.gd").new())
			if a.begins_with("--fxtest="):
				add_child.call_deferred(load("res://tools/fx_test.gd").new())
			if a.begins_with("--beetest="):
				add_child.call_deferred(load("res://tools/bee_test.gd").new())
			if a.begins_with("--treetest="):
				add_child.call_deferred(load("res://tools/tree_test.gd").new())
			if a.begins_with("--itemtest="):
				add_child.call_deferred(load("res://tools/item_test.gd").new())
			if a.begins_with("--smtest="):
				add_child.call_deferred(load("res://tools/startmeter_test.gd").new())
	if OS.has_feature("web"):
		# test hooks: ?nettest=host or ?nettest=JOINCODE (runs AI-driven, logs to console)
		var nt := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('nettest') || ''", true))
		if nt != "" and nt != "null":
			uargs = ["--autotest", "--net-host" if nt == "host" else "--net-join=" + nt]
			Env.set_shadows(false)
			hud.set_crt(false)
			view.smooth = false
			view.fixed_scale = 0.4
			view.apply()
			var mp := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('map') || ''", true))
			if mp != "" and mp != "null":
				load_map(int(mp))
	if "--autotest" in uargs:
		autotest = true
	for arg in uargs:
		if arg.begins_with("--speed="):
			speed_class = clampi(int(arg.substr(8)), 0, 2)
		if arg.begins_with("--cam="):
			cam_mode = clampi(int(arg.substr(6)), 1, 3)
	for arg in uargs:
		if arg.begins_with("--name="):
			settings.set_value("online", "name", arg.substr(7))
	for arg in uargs:
		if arg == "--net-host":
			net.host()
			hud.show_screen("lobby")
			return
		if arg.begins_with("--net-join="):
			net.join(arg.substr(11))
			hud.show_screen("lobby")
			return
	if autotest or web_demo:
		autotest = true
		begin_mode(mode)
	elif OS.has_feature("web"):
		# opened from an invite link: ?join=CODE
		var jc := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('join') || ''", true))
		if jc.length() == 4:
			JavaScriptBridge.eval("history.replaceState(null, '', location.pathname)", true)
			net.join(jc)
			hud.show_screen("lobby")

## Speed checks in the web build: ?fps=1 shows the frame rate, ?chunks=off draws
## the whole map every frame like before the map was cut into chunks.
func _perf_flags() -> void:
	var q := ""
	if OS.has_feature("web"):
		q = str(JavaScriptBridge.eval("location.search", true))
	else:
		q = " ".join(OS.get_cmdline_user_args())
	if "chunks=off" in q:
		WorldGen.CHUNK = 100000.0
		WorldGen.INK_FAR = 100000.0
	if "fps=1" in q:
		log_slow = true
		var layer := CanvasLayer.new()
		layer.layer = 50
		add_child(layer)
		var l := Label.new()
		l.position = Vector2(12, 90)
		l.add_theme_font_size_override("font_size", 26)
		l.add_theme_constant_override("outline_size", 8)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		layer.add_child(l)
		var t := Timer.new()
		t.wait_time = 0.5
		t.autostart = true
		t.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(t)
		t.timeout.connect(func() -> void:
			l.text = "%d fps   %dk triangles   %d draws   3D %dx%d" % [Engine.get_frames_per_second(),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)) / 1000,
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), view.vp.size.x, view.vp.size.y])

func save_settings() -> void:
	settings.set_value("game", "critter", selected)
	settings.set_value("game", "gore", gore_level)
	settings.set_value("game", "laps", laps)
	settings.set_value("game", "difficulty", difficulty)
	settings.set_value("game", "speed_class", speed_class)
	settings.set_value("game", "map", map_idx)
	settings.save("user://settings.cfg")

# ------------------------------------------------------------------ maps
func load_map(i: int) -> void:
	map_idx = clampi(i, 0, Tracks.THEMES.size() - 1)
	if loaded_map == map_idx and world != null:
		return
	for p in projectiles:
		p.node.queue_free()
	projectiles.clear()
	boxes.clear()
	for mi in [mm_box, mm_mark]:
		if mi:
			mi.queue_free()
	if world:
		for k in racers:
			k.ghost.queue_free()
			k.queue_free()
		racers.clear()
		world.queue_free()
	var t0 := Time.get_ticks_msec()
	world = WorldGen.new()
	add_child(world)
	world.build(Tracks.THEMES[map_idx])
	if autotest:
		print("map %s built in %d ms (lap %.0f m)" % [Tracks.THEMES[map_idx].name, Time.get_ticks_msec() - t0, world.N * WorldGen.SPACING])
	Env.apply_theme(Tracks.THEMES[map_idx])
	if gore.world == null:
		gore.setup(self, world)
	gore.world = world
	gore.level = gore_level
	gore.reset()
	_build_boxes()
	loaded_map = map_idx
	_spawn_racers(true)

## The speed class in use (the host's, online).
func cur_speed() -> int:
	return net_speed if online() else speed_class

func speed_mul() -> float:
	return SPEED_MUL[cur_speed()]

func online() -> bool:
	return net != null and net.in_race

func kart_by_slot(i: int) -> Kart:
	for k in racers:
		if k.idx == i:
			return k
	return null

func theme() -> Dictionary:
	return Tracks.THEMES[map_idx]

# ------------------------------------------------------------------ setup
func _spawn_racers(menu: bool) -> void:
	for k in racers:
		k.ghost.queue_free()
		k.queue_free()
	racers.clear()
	var others: Array = []
	for i in Critters.SPECIES.size():
		if i != selected:
			others.append(i)
	others.shuffle()
	if not menu and online():
		_spawn_online()
		return
	var solo := mode == "tt" and not menu
	for slot in 6:
		var is_p := slot == 5
		if solo and not is_p:
			continue
		var k := Kart.new()
		add_child(k)
		var sp: Dictionary = Critters.SPECIES[selected if is_p else others[slot]]
		k.setup(self, world, sp, is_p, slot)
		var gs := 0 if solo else slot
		var s := (world.N - 5 - gs * 4 + world.N) % world.N
		k.place_on_grid(s, 0.0 if solo else (1.75 if slot % 2 else -1.75))
		racers.append(k)
		if is_p:
			player = k
	order = racers.duplicate()
	for i in order.size():
		order[i].rank = i
	if not menu:
		cam_a = player.a

func _spawn_online() -> void:
	for slot in 6:
		var sp_i: int = net_roster[slot][0]
		var owner: int = net_roster[slot][1]
		var mine := owner == net.my_id
		var k := Kart.new()
		add_child(k)
		k.setup(self, world, Critters.SPECIES[sp_i], mine, slot)
		k.net_owner = owner
		k.puppet = not (mine or (owner == 0 and net.is_host))
		if owner != 0 and not mine:
			var tag := Label3D.new()
			tag.text = net.tag_of(owner)
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.font = load("res://assets/fonts/Fredoka-SemiBold.ttf")
			tag.font_size = 44
			tag.pixel_size = 0.012
			tag.outline_size = 14
			tag.outline_modulate = Color("2a1830")
			tag.modulate = k.sp.kart.lightened(0.35)
			tag.position = Vector3(0, 2.3, 0)
			tag.fixed_size = false
			tag.no_depth_test = true
			tag.render_priority = 10
			k.add_child(tag)
		k.place_on_grid((world.N - 5 - slot * 4 + world.N) % world.N, 1.75 if slot % 2 else -1.75)
		racers.append(k)
		if mine:
			player = k
	order = racers.duplicate()
	for i in order.size():
		order[i].rank = i
	cam_a = player.a

## Online: the host started a race.
func start_online(map: int, n_laps: int, roster: Array, diff: int, spd := 1) -> void:
	net_speed = clampi(spd, 0, 2)
	paused = false
	hud.show_pause(false)
	mode = "quick"
	laps = n_laps
	net_diff = diff
	net_roster = roster
	load_map(map)
	start_race()

## Online: the host went back to the lobby.
func net_to_lobby() -> void:
	state = "menu"
	paused = false
	hud.results.visible = false
	hud.show_pause(false)
	for p in projectiles:
		p.node.queue_free()
	projectiles.clear()
	gore.reset()
	_spawn_racers(true)
	hud.show_screen("lobby", false)

## Online: a friend dropped out mid-race; the host's AI takes their kart.
func net_player_left(id: int) -> void:
	for k in racers:
		if k.net_owner == id:
			k.net_owner = 0
			k.puppet = false
			k.has_net = false
			k.nr = world.nearest_local(k.pos, k.seg, 10)
			k.half = k.seg > world.N * 0.4
			k.vz = 0.0
			msg(net.name_of(id) + " left. A critter took the wheel.", Color("9fe3ff"))

func on_net_failed(why: String, was_racing: bool) -> void:
	if was_racing or state != "menu":
		hud.to_menu()
		msg(why, Color("ff8a9a"), 4.0)
	hud.on_net_status(why)

func _build_boxes() -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.9, 0.9)
	# one baked blob shadow under each box spot
	var blobs: Array[Transform3D] = []
	var fall := WorldGen.sun_fall() * 0.45
	for spot in world.box_spots:
		blobs.append(Transform3D(Basis.from_scale(Vector3(1.3, 1, 1.3)), spot + Vector3(fall.x, 0.09, fall.y)))
	if not blobs.is_empty():
		var pm := PlaneMesh.new()
		pm.size = Vector2(1, 1)
		world._multimesh(pm, blobs, WorldGen.shadow_mat(true, 0.8), "BoxShadows")
	# every box on the track is drawn in one go: cubes (with their outline) and "?" marks
	mm_box = _box_batch(bm, WorldGen.toon(Color.WHITE, false, 0.04), true)
	mm_mark = _box_batch(ItemModels.box_marks("?"), ItemModels.marks_mat(), false)
	for spot in world.box_spots:
		boxes.append({"pos": spot + Vector3(0, 1.0, 0), "active": true, "t": 0.0, "ph": randf() * 6.0})

var mm_box: MultiMeshInstance3D
var mm_mark: MultiMeshInstance3D
const BOX_FAR := 220.0        # boxes further than this are not drawn (deep in the fog)

func _box_batch(mesh: Mesh, m: Material, cols: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = cols
	mm.mesh = mesh
	mm.instance_count = maxi(1, world.box_spots.size())
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# only boxes near the view are filled in, so never cull the batch itself
	mi.custom_aabb = AABB(Vector3(-2000, -200, -2000), Vector3(4000, 400, 4000))
	add_child(mi)
	return mi

## Begin a mode from the menus. For Grand Prix this starts round 1.
func begin_mode(m: String) -> void:
	mode = m
	if mode == "gp":
		gp_round = 0
		gp_points = [0, 0, 0, 0, 0, 0]
		load_map(0)
	start_race()

func next_gp_race() -> void:
	gp_round += 1
	load_map(gp_round)
	start_race()

func start_race() -> void:
	save_settings()
	gore.level = gore_level
	gore.reset()
	for p in projectiles:
		p.node.queue_free()
	projectiles.clear()
	for b in boxes:
		b.active = mode != "tt"
	msgs.clear()
	finish_count = 0
	tt_record = false
	if online():
		Sfx.play("get")
	_spawn_racers(false)
	state = "countdown"
	if not autotest or (OS.has_feature("web") and not online()):
		# a short loading screen first: everything gets drawn once behind it, so the
		# browser compiles its shaders now instead of stuttering mid-race
		state = "loading"
		load_f = 0
		load_t = 0.0
	view.reset_auto()
	cd = 3.99
	last_num = 4
	item_pressed = false
	back_pressed = false
	step_acc = 0.0
	blend_a = 1.0
	gas_press_cd = 9.0
	race_time = 0.0
	go_t = 0.0
	fin_t = 0.0
	shake = 0.0
	hit_flash = 0.0
	cam_a = player.a
	hud.on_race_start()

var load_f := 0               # frames spent on the loading screen
var load_t := 0.0
var warmed := false           # shaders are compiled once per visit; later loads are short
const LOAD_FRAMES := 14

func load_progress() -> float:
	return clampf(maxf(float(load_f) / LOAD_FRAMES, 0.0) * minf(1.0, load_t / (0.5 if warmed else 1.1)), 0.0, 1.0)

## Runs behind the loading screen. Each frame shows another batch of things the race
## will need (effects, every item, shield, jets, bees), a few metres ahead of the
## camera, so they are all drawn at least once. Then it tidies up and starts the countdown.
func _warm_up(dt: float) -> void:
	load_f += 1
	load_t += dt
	var f := player.forward()
	var here := Vector3(player.pos.x + f.x * 7.0, player.z + 0.8, player.pos.y + f.y * 7.0)
	var side := Vector3(-f.y, 0, f.x)
	match load_f:
		2:
			gore.explosion(here)
			gore.goo(here + side * 2.0)
			gore.pop(here - side * 2.0, Color("ffe36e"))
			gore.zap(here + Vector3(0, 1, 0), Color("7fd6ff"))
		3:
			var lv: int = gore.level
			for l in [1, 0]:
				gore.level = l
				gore.splat(here + side * float(l), player.sp, player.a)
			gore.level = lv
			gore.skid(here - side, here + side)
			gore.halo(here, Color.WHITE, 2.0)
		4:
			var i := 0
			for it in ["rocket", "saw", "mine", "slime", "fakebox"]:
				var q := Vector2(here.x, here.z) + Vector2(side.x, side.z) * (float(i) - 2.0) * 1.5
				_spawn_proj(it, q, player.z + 0.6, player.a, 0.0, player, 5.0, {"pid": -100 - i, "warm": true})
				i += 1
		5:
			for k in racers:
				k.shield = 1.0
				k.boost = 1.0
				k.swarm_vis = 1.0
				k.swarm_t = 0.0
		6:
			gore.explosion(here + Vector3(0, 0.5, 0), 14)
			gore.splash(here)
			_counter_fx(here, true)
			gore.track(Vector2(here.x, here.z), player.z, 0.0, 1.0)
		7:
			# what a knockout shows: wreck, bone and ghost
			for k in racers:
				k._set_wreck(true)
				k.bone.visible = true
				k.ghost.visible = true
				k.ghost.global_position = Vector3(k.pos.x, k.z + 1.5, k.pos.y)
		9:
			for k in racers:
				k._set_wreck(false)
				k.bone.visible = false
				k.ghost.visible = false
			if gore.get("efk_ok"):                    # (only in the Effekseer test build)
				gore.call("efk", "ef_lightning03", here, 0.45, 1.0)
	if load_f >= LOAD_FRAMES and load_t >= (0.5 if warmed else 1.1):
		# tidy up and go
		for i in range(projectiles.size() - 1, -1, -1):
			if projectiles[i].get("warm", false):
				projectiles[i].node.queue_free()
				projectiles.remove_at(i)
		for k in racers:
			k.shield = 0.0
			k.boost = 0.0
			k.swarm = 0.0
			k.swarm_vis = 0.0
			k.smear_len = 0.0
		gore.reset()
		var live = gore.get("efk_live")
		if live != null:
			for e in live:
				e[0].queue_free()
			live.clear()
		msgs.clear()
		shake = 0.0
		hit_flash = 0.0
		zap_flash = 0.0
		warmed = true
		state = "countdown"
		if log_slow:
			print("READY")

## Final finishing order with estimated times for racers still on track.
func final_rows() -> Array:
	var rows: Array = []
	for k in order:
		var tm: float = k.finish_time if k.finished else race_time + float(laps * world.N - k.prog) * 0.5 / 15.5
		rows.append({"k": k, "t": tm, "est": not k.finished})
	rows.sort_custom(func(a, b): return a.t < b.t)
	return rows

func _on_results() -> void:
	if mode == "gp":
		gp_last.clear()
		var rows := final_rows()
		for i in rows.size():
			var k: Kart = rows[i].k
			var pts: int = GP_POINTS[i]
			gp_points[k.sp_idx] += pts
			gp_last.append({"sp_idx": k.sp_idx, "place": i + 1, "pts": pts})
	elif mode == "tt":
		var key := record_key(map_idx)
		var best: float = settings.get_value("records", key, -1.0)
		if best < 0.0 or player.finish_time < best:
			settings.set_value("records", key, player.finish_time)
			settings.set_value("records", key + "_lap", player.best_lap)
			settings.set_value("records", key + "_laps", laps)
			settings.save("user://settings.cfg")
			tt_record = true

## Time trial records are kept per track and per speed class.
func record_key(i: int) -> String:
	return "tt3_%d" % i + ["_eco", "", "_pro"][speed_class]

func record_for(i: int) -> float:
	return settings.get_value("records", record_key(i), -1.0)

func msg(text: String, col := Color.WHITE, dur := 2.6) -> void:
	msgs.append({"text": text, "col": col, "t": dur})
	if msgs.size() > 3:
		msgs.pop_front()

func vol_at(p: Vector2) -> float:
	if player == null:
		return 0.0
	return clampf(1.0 - p.distance_to(player.pos) / 45.0, 0.0, 1.0)

# ------------------------------------------------------------------ input
func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("pause"):
		toggle_pause()
	if e.is_action_pressed("camera") and state in ["race", "finished", "countdown"]:
		cycle_camera()
	if e is InputEventKey and e.pressed and not e.echo:
		if state == "countdown" and (e.physical_keycode == KEY_UP or e.physical_keycode == KEY_W):
			gas_press_cd = cd
		if e.physical_keycode == KEY_M:
			Sfx.muted = not Sfx.muted
	if (state == "race" or state == "finished") and not hud.menu_open():
		if e.is_action_pressed("fire_back"):
			back_pressed = true
		if e.is_action_pressed("use_item"):
			item_pressed = true
		if e.is_action_pressed("swap_item") and player:
			swap_slot(player, -1)
		if e.is_action_pressed("respawn") and player and player.ko <= 0.0:
			player.respawn()

func toggle_pause() -> void:
	if state != "countdown" and state != "race" and state != "finished":
		return
	if online():
		# the race keeps going online; the menu just overlays it
		hud.show_pause(not hud.pause_panel.visible)
		return
	paused = not paused
	hud.show_pause(paused)

func looking_back() -> bool:
	return state in ["race", "finished", "countdown"] and player != null and (Input.is_action_pressed("look_back") or touch_back)

func set_cam_mode(m: int) -> void:
	cam_mode = clampi(m, 1, 3)
	settings.set_value("video", "cam_mode", cam_mode)
	settings.save("user://settings.cfg")
	if player:
		player.body.visible = true

func cycle_camera() -> void:
	set_cam_mode(cam_mode + 1 if cam_mode < 3 else 1)
	Sfx.play("get", 0.4)
	if state in ["race", "finished", "countdown"]:
		msg("Camera: " + CAM_NAME[cam_mode], Color("9fe3ff"), 1.2)

func aim_dir() -> int:
	# looking back throws items backwards, like Mario Kart
	if looking_back():
		return -1
	if Pad.on:
		return Pad.aim()
	if Input.is_action_pressed("brake") or touch_brake or hud.joy_vy < -0.45:
		return -1
	if Input.is_action_pressed("accelerate") or hud.joy_vy > 0.45:
		return 1
	return 0

func player_input() -> Dictionary:
	var thr := 0.0
	if Input.is_action_pressed("accelerate"):
		thr = 1.0
	elif Input.is_action_pressed("brake"):
		thr = -1.0
	if hud.touch_mode and not touch_brake:
		thr = 1.0
	if touch_brake:
		thr = -1.0
	var st := Input.get_axis("steer_left", "steer_right")
	if absf(touch_steer) > absf(st):
		st = touch_steer
	if Pad.on:
		var ps := Pad.steer()
		if absf(ps) > absf(st):
			st = ps
		if online() and hud.pause_panel.visible:
			# the online race runs on behind the menu: the stick is moving the highlight
			return {"thr": 0.0, "steer": 0.0, "drift": false}
	return {"thr": thr, "steer": st, "drift": Input.is_action_pressed("drift") or touch_drift}

# ------------------------------------------------------------------ items
func swap_slot(k: Kart, to: int) -> void:
	if to < 0 or to == k.sel:
		to = 1 - k.sel
	k.sel = to
	if k.is_player:
		Sfx.play("get", 0.4)

func roll_item(rank: int) -> String:
	# leader only gets traps
	if rank == 0:
		return _pick({"slime": 30.0, "mine": 35.0, "fakebox": 35.0})
	var tt := rank / 5.0
	var w := {}
	# Beehive: only for the last two places
	if rank >= racers.size() - 2 and racers.size() >= 3:
		w["beehive"] = 14.0
	w.merge({"fakebox": 16.0 * (1.0 - tt) * (1.0 - tt), "rocket": 35.0 * tt, "boost": 6.0 + 26.0 * tt, "saw": 15.0 + 6.0 * tt, "shield": 20.0 - 10.0 * tt, "mine": 30.0 - 25.0 * tt, "slime": 30.0 - 27.0 * tt})
	return _pick(w)

func _pick(w: Dictionary) -> String:
	var s := 0.0
	for k in w:
		s += w[k]
	var r := randf() * s
	for k in w:
		r -= w[k]
		if r <= 0.0:
			return k
	return w.keys()[0]

## Who a Carrot Rocket fired now would chase (also drives the HUD lock-on reticle).
func rocket_target(k: Kart, back: bool) -> Kart:
	if back:
		var behind := order.filter(func(o): return o.rank > k.rank and o.ko <= 0.0 and not o.finished)
		return behind[0] if behind.size() > 0 else null
	var ahead := order.filter(func(o): return o.rank < k.rank and o.ko <= 0.0 and not o.finished)
	return ahead[ahead.size() - 1] if ahead.size() > 0 else null

func use_item(k: Kart, aim_d: int) -> void:
	var si := k.cur_slot()
	if si < 0 or k.ko > 0.0:
		return
	var it: String = k.items[si]
	k.items[si] = null
	k.item_held = 0.0
	if k.items[1 - si] != null:
		k.sel = 1 - si
	_fire(k, it, aim_d, null, -1)

## Fire an item from a kart. Online, the kart's owner fires it and sends the
## same shot to everyone (net_item), who replay it from the same spot.
func _fire(k: Kart, it: String, aim_d: int, forced_target: Kart, pid: int) -> void:
	var remote := pid >= 0
	if not remote:
		pid_n += 1
		pid = (net.my_id if online() else 0) * 100000 + pid_n
	var target_slot := -1
	var f := k.forward()
	var back := aim_d < 0 or (aim_d == 0 and (it == "mine" or it == "slime" or it == "fakebox"))
	var sg := -1.0 if back else 1.0
	var fa := k.a + PI if back else k.a
	var fwd_v := 0.0 if back else maxf(k.speed, 0.0)
	var loud := k.is_player or vol_at(k.pos) > 0.3
	match it:
		"rocket":
			var target: Kart = forced_target
			if remote:
				pass
			else:
				target = rocket_target(k, back)
			target_slot = target.idx if target else -1
			_spawn_proj("rocket", k.pos + f * 1.5 * sg, k.z + 0.75, fa, fwd_v + 28.75, k, 7.0, {"target": target, "dir": int(sg), "seg": k.seg, "pid": pid})
			gore.impact(Vector3(k.pos.x + f.x * 1.2 * sg, k.z + 0.8, k.pos.y + f.y * 1.2 * sg), Color("ff9a3c"), 2.2)
			if loud: Sfx.play("fire")
		"saw":
			_spawn_proj("saw", k.pos + f * 1.5 * sg, k.z + 0.5, fa, fwd_v + 25.0, k, 4.5, {"pid": pid})
			gore.impact(Vector3(k.pos.x + f.x * 1.2 * sg, k.z + 0.6, k.pos.y + f.y * 1.2 * sg), Color("d8d4ea"), 2.0)
			if loud: Sfx.play("fire")
		"mine", "slime", "fakebox":
			var life := 35.0 if it == "slime" else 45.0
			if back:
				_spawn_proj(it, k.pos - f * 2.0, k.z, 0.0, 0.0, k, life, {"pid": pid})
			else:
				_spawn_proj(it, k.pos + f * 1.5, k.z + 0.5, k.a, maxf(k.speed, 0.0) + 13.75, k, life, {"fly": 0.55, "pid": pid})
			if k.is_player: Sfx.play("bump")
		"boost":
			k.boost = 2.2
			k.sugar = 2.2
			if k.swarm > 0.0 or k.swarm_vis > 0.0:
				# too fast for bees
				k.swarm = 0.0
				k.swarm_vis = 0.0
				gore.pop(Vector3(k.pos.x, k.z + 1.0, k.pos.y), Color("ffd23f"), 2.6)
				if k.is_player:
					msg("Shook off the bees!", Color("ffd23f"))
			k.boost_col = Color("ff9a3c")
			gore.pop(Vector3(k.pos.x - f.x, k.z + 0.6, k.pos.y - f.y), Color("ff6fa8"), 3.4)
			if k.is_player:
				Sfx.play("boost")
				Sfx.play("whoosh", 0.8)
				fx.event("boost")
		"beehive":
			# a swarm flies out to every kart ahead of the user
			var hit := 0
			for o in racers:
				if o == k or o.rank >= k.rank or o.finished or o.ko > 0.0:
					continue
				if o.shield > 0.0:
					if o.is_player:
						msg("Your bubble kept the bees off!", Color("7fd6ff"))
					continue
				o.swarm_from = Vector3(k.pos.x, k.z + 1.2, k.pos.y)
				o.swarm_t = 0.0
				if not o.puppet:
					o.swarm = SWARM_TIME + SWARM_TRAVEL
				else:
					o.swarm_vis = SWARM_TIME + SWARM_TRAVEL
				hit += 1
				if o.is_player:
					msg("BEE SWARM! Buzz off!", Color("ffd23f"), 3.0)
			gore.pop(Vector3(k.pos.x, k.z + 1.0, k.pos.y), Color("ffd23f"), 3.2)
			if k.is_player:
				Sfx.play("buzz")
				msg("Beehive! %d kart%s swarmed" % [hit, "" if hit == 1 else "s"], Color("ffd23f"))
		"shield":
			gore.ring(Vector3(k.pos.x, k.z, k.pos.y), Color("7fd6ff"), 4.5)
			k.shield = 10.0
			if k.is_player: Sfx.play("shield")
	if online() and not remote:
		net.send_item([k.idx, it, aim_d, k.pos.x, k.pos.y, k.z, k.a, k.speed, target_slot, pid])

func net_item(args: Array) -> void:
	var k := kart_by_slot(int(args[0]))
	if k == null:
		return
	k.pos = Vector2(args[3], args[4])
	k.z = args[5]
	k.a = args[6]
	k.speed = args[7]
	_fire(k, args[1], int(args[2]), kart_by_slot(int(args[8])), int(args[9]))

func _proj_by_pid(pid: int) -> Dictionary:
	for p in projectiles:
		if int(p.get("pid", -1)) == pid:
			return p
	return {}

## Online: someone's kart was hit by a projectile.
func net_hit(args: Array) -> void:
	var k := kart_by_slot(int(args[0]))
	if k == null:
		return
	var p := _proj_by_pid(int(args[1]))
	if p.is_empty():
		p = {"type": args[2], "owner": kart_by_slot(int(args[3])), "a": float(args[4])}
	else:
		p.life = 0.0
		p.hit = true
	# the kart's own device says whether a bubble stopped it
	if args.size() > 5:
		k.shield = maxf(k.shield, 0.1) if bool(args[5]) else 0.0
	hit_kart(k, p, true)

func net_box(i: int) -> void:
	if i >= 0 and i < boxes.size() and boxes[i].active:
		var b: Dictionary = boxes[i]
		b.active = false
		b.t = 3.0
		gore.sparkle(b.pos, 16)
		gore.pop(b.pos, Color("ffe36e"))

func net_kill(a: int, b: int) -> void:
	var p := _proj_by_pid(a)
	var q := _proj_by_pid(b)
	if b == -2:
		if not p.is_empty():
			_rocket_fizzle(p, "Outran it!")
	elif not p.is_empty() and not q.is_empty():
		_pair_destroyed(p, q)
	else:
		for d in [p, q]:
			if not d.is_empty():
				gore.explosion(Vector3(d.pos.x, d.y + 0.3, d.pos.y), 14)
				d.life = 0.0
				d.hit = true

func _spawn_proj(type: String, p: Vector2, y: float, ang: float, spd: float, owner: Kart, life: float, extra: Dictionary) -> void:
	var node := ItemModels.build(type)
	add_child(node)
	var d := {"type": type, "pos": p, "prev": p, "y": y, "a": ang, "speed": spd, "owner": owner, "life": life, "t": 0.0, "node": node, "seg": owner.seg, "bounces": 0, "hit": false, "fly": 0.0, "target": null, "dir": 1}
	d.merge(extra, true)
	projectiles.append(d)

func hit_kart(k: Kart, p: Dictionary, forced := false) -> bool:
	if not forced and (k.invuln > 0.0 or k.ko > 0.0):
		return false
	if online() and not forced:
		var by: Kart = p.get("owner")
		net.send_hit([k.idx, int(p.get("pid", -1)), p.type, by.idx if by else -1, float(p.a), k.shield > 0.0])
	if k.shield > 0.0:
		k.shield = 0.0
		gore.sparkle(Vector3(k.pos.x, k.z + 1.0, k.pos.y), 24, [Color("b4ebff"), Color.WHITE])
		gore.pop(Vector3(k.pos.x, k.z + 1.0, k.pos.y), Color("7fd6ff"), 4.0)
		if k.is_player:
			Sfx.play("shield")
			msg("Blocked!", Color("9fe3ff"))
		return true
	if p.type == "fakebox":
		zap_kart(k, p.get("owner"))
		return true
	if p.type == "slime":
		if not k.puppet:
			k.spin = 1.1
		gore.goo(Vector3(k.pos.x, k.z + 0.5, k.pos.y))
		if k.is_player:
			Sfx.play("boing")
			msg("Slimed!", Color("a6ff7a"))
		elif p.owner and p.owner.is_player:
			msg(k.sp.name + " slipped!", Color("a6ff7a"))
		return true
	splat_kart(k, p.owner, p.type, p.a)
	return true

const STUN_TIME := 3.0
const SWARM_TIME := 4.0       # seconds slowed by a bee swarm
const SWARM_TRAVEL := 0.6     # time for the swarm to fly to its target
const SWARM_SLOW := 0.6       # top speed while swarmed

func zap_kart(k: Kart, by: Kart) -> void:
	if not k.puppet:
		k.stun = STUN_TIME
		k.drift_dir = 0
		k.drift_t = 0.0
		k.drift_tier = 0
	var p3 := Vector3(k.pos.x, k.z + 0.8, k.pos.y)
	gore.sparkle(p3, 30, [Color("7fd6ff"), Color("fff6a0"), Color.WHITE])
	gore.zap(p3, Color("7fd6ff"), 4.5)
	gore.zap(p3, Color("fff36e"), 3.0)
	gore.ring(p3 - Vector3(0, 0.7, 0), Color("7fd6ff"), 5.0)
	var v := 1.0 if k.is_player else vol_at(k.pos)
	if v > 0.05:
		Sfx.play("zap", v)
	if k.is_player:
		fx.event("hit")
		shake = 0.5
		zap_flash = 1.0
		Pad.rumble("zap")
		msg("ZAPPED! " + ("That was your own Zap Box!" if by == k else "It was a fake item box!"), Color("7fd6ff"), 3.0)
	elif by and by.is_player:
		msg(k.sp.name + " got zapped!", Color("7fd6ff"))

func splat_kart(k: Kart, by: Kart, type: String, dir_a: float) -> void:
	if not k.puppet or k.ko <= 0.0:
		k.knock_out()
	if by and by != k:
		by.kills += 1
	var p3 := Vector3(k.pos.x, k.z + 0.8, k.pos.y)
	if k.is_player:
		fx.event("hit")
	elif cam and Vector2(cam.global_position.x, cam.global_position.z).distance_to(k.pos) < 14.0:
		fx.event("bump")
	gore.splat(p3, k.sp, dir_a)
	if type == "rocket" or type == "mine":
		gore.explosion(p3)
	else:
		gore.impact(p3, Color("ff5a6a") if gore.level > 0 else Color("ffe36e"), 4.0)
		gore.ring(p3 - Vector3(0, 0.7, 0), Color.WHITE, 4.5)
	var v := 1.0 if k.is_player else vol_at(k.pos)
	if v > 0.05:
		Sfx.play("splat", v)
		if type != "saw":
			Sfx.play("boom", v * 0.6)
	var who: String = (by.sp.name + "'s " if by and by != k else "Your own ") + ITEM_NAME[type]
	if k.is_player:
		shake = 0.7
		hit_flash = 1.0
		Pad.rumble("ko")
		hud.add_screen_blood(14 if gore_level == 2 else 9, true)
		msg(who + " " + (KILL_LINES.pick_random() if gore_level > 0 else "bonked you!"), Color("ff8a9a"), 3.0)
	else:
		if by and by.is_player:
			msg(SPLAT_LINES.pick_random().replace("{n}", k.sp.name) if gore_level > 0 else "BONK! You got " + k.sp.name + "!", Color("ffe36e"))
		var d := Vector2(cam.global_position.x, cam.global_position.z).distance_to(k.pos)
		if d < 11.0 and player.ko <= 0.0:
			hud.add_screen_blood(5 if d < 6.0 else 2, false)
			shake = maxf(shake, 0.3)

func _ai_items(k: Kart, dt: float) -> void:
	var it = k.cur_item()
	if it == null:
		return
	k.item_held += dt
	var f := k.forward()
	var near := func(dir_sign: float, r: float) -> bool:
		for o in racers:
			if o == k or o.ko > 0.0:
				continue
			var dv: Vector2 = o.pos - k.pos
			var dd := dv.length()
			if dd < r and dd > 0.01 and dir_sign * dv.dot(f) / dd > 0.7:
				return true
		return false
	var use := false
	match it:
		"boost", "shield", "beehive":
			use = k.item_held > 0.6
		"rocket":
			use = k.item_held > 1.0 or k.item_held > 10.0
		"saw":
			use = k.item_held > 8.0 or near.call(1.0, 22.0)
		_:
			use = k.item_held > 6.0 or near.call(-1.0, 11.0)
	if use and randf() < dt * 3.0:
		var ad := 0
		if it == "rocket":
			ad = -1 if k.rank == 0 else 1
		elif it == "saw":
			ad = 1 if near.call(1.0, 22.0) else (-1 if near.call(-1.0, 15.0) else 1)
		elif it == "mine" or it == "slime" or it == "fakebox":
			ad = -1 if near.call(-1.0, 11.0) else (1 if near.call(1.0, 10.0) else -1)
		use_item(k, ad)

# ------------------------------------------------------------------ main loop
func _process(dt: float) -> void:
	if log_slow and dt > 0.08 and state != "menu":
		print("SLOW %.0f ms at %.1f s | items %s | parts %d decals %d fx %d halos %d | kos %s | %s" % [dt * 1000.0, race_time, projectiles.map(func(p): return p.type), gore.count, gore.dec_n, gore.fx.size(), gore.halos.size(), racers.map(func(k): return "%s%.1f" % [k.sp.name.left(2), k.ko]), state])
	var raw_dt := minf(dt, 0.25)
	dt = minf(dt, 0.05)
	if paused:
		hud.queue_redraw()
		return
	t += dt
	if state == "menu":
		if autotest and net.active and net.is_host and not net.in_race and net.players.size() >= int(OS.get_environment("NET_PLAYERS") if OS.has_environment("NET_PLAYERS") else "2"):
			net.start()
			return
		_menu_cam()
		for k in racers:
			k.sync_visual(dt)
			if menu_view == "garage" and not k.is_player:
				k.visible = false
		_update_boxes_visual()
		hud.queue_redraw()
		return
	if shot_dir != "" and shots.size() > 0 and race_time >= shots[0]:
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/shot_%02d.png" % [shot_dir, int(shots[0])])
		shots.pop_front()
	if state == "loading":
		_warm_up(dt)
		if state == "loading":
			# nothing moves and nothing can be hit while loading: just draw
			for k in racers:
				k.sync_visual(dt)
			_follow_cam(dt)
			_update_boxes_visual()
			fx.warm(load_f)
			hud.queue_redraw()
			return
	if state == "countdown":
		cd -= dt
		if Pad.on and Input.is_action_just_pressed("accelerate"):
			gas_press_cd = cd
		hud.start_meter_tick(dt)
		var n := ceili(cd)
		if n != last_num and n > 0:
			last_num = n
			Sfx.play("beep")
		if cd <= 0.0:
			state = "race"
			go_t = 1.0
			Sfx.play("beep_hi")
			if Input.is_action_pressed("accelerate") and gas_press_cd < 0.6:
				player.boost = 1.3
				msg("Rocket start!", Color("ffe36e"))
			# phone start meter
			var sb: float = hud.start_meter_boost()
			if sb > 0.0:
				player.boost = maxf(player.boost, sb)
				player.boost_col = hud.SM_COL[hud.sm_tier]
				msg(hud.SM_NAMES[hud.sm_tier], hud.SM_COL[hud.sm_tier])
				fx.event("pad" if hud.sm_tier >= 2 else "mt", 2.0)
				Sfx.play("boost", 0.6 + 0.15 * hud.sm_tier)
			for k in racers:
				if not k.is_player and not k.puppet and randf() < 0.4:
					k.boost = 0.8 + randf() * 0.5
	else:
		if autotest and online() and fmod(race_time, 2.0 if OS.has_feature("web") else 10.0) < dt:
			var ln := "[t=%.0f %s] " % [race_time, state]
			for k in racers:
				ln += "%s%s p=%d (%.0f,%.0f) ko=%.1f | " % [k.sp.name, "*" if k.puppet else "", k.prog, k.pos.x, k.pos.y, k.ko]
			print(ln)
		if go_t > 0.0:
			go_t -= dt
		var n := _steps_for(raw_dt)
		for i in n:
			_remember()
			_race_step(STEP)
			item_pressed = false
			back_pressed = false
			if state != "race" and state != "finished":
				break
	_show_between(blend_a)
	for k in racers:
		k.sync_visual(dt)
	_update_boxes_visual()
	for m in msgs:
		m.t -= dt
	msgs = msgs.filter(func(m): return m.t > 0.0)
	shake = maxf(0.0, shake - dt * 1.4)
	hit_flash = maxf(0.0, hit_flash - dt * 1.8)
	zap_flash = maxf(0.0, zap_flash - dt * 1.5)
	# electric sparks crackle around shocked karts
	for k in racers:
		if k.stun > 0.0 and k.ko <= 0.0 and randf() < dt * 30.0:
			var sp3 := Vector3(k.pos.x, k.z + 0.5, k.pos.y) + Vector3(randf_range(-0.8, 0.8), randf_range(0.0, 1.1), randf_range(-0.8, 0.8))
			gore.spark(sp3, Color("7fd6ff") if randf() < 0.6 else Color("fff6a0"))
			if randf() < 0.12:
				gore.zap(sp3, Color("fff36e") if randf() < 0.5 else Color("7fd6ff"), 1.4)
	if player and player.stun > 0.0 and randf() < dt * 3.0:
		Sfx.play("zap", 0.35)
	# bees buzzing in your ears
	if player and player.swarm > 0.0 and player.swarm < SWARM_TIME:
		buzz_t -= dt
		if buzz_t <= 0.0:
			buzz_t = 0.5
			Sfx.play("buzz", 0.55)
	fx.update(dt)
	_follow_cam(dt)
	_back_to_true()
	Sfx.engine_update((state == "race" or state == "countdown") and player.ko <= 0.0, player.speed, player.boost > 0.0)
	hud.refresh(dt)

# ------------------------------------------------------------------ fixed steps
## The race always runs in steps of 1/60 s, however fast or slow the screen is, so
## karts, items and lap times are the same for everyone. Screens faster than 60 Hz
## show the moment in between two steps.
const STEP := 1.0 / 60.0
const MAX_STEPS := 7          # below about 9 fps the race slows down instead of jumping
var step_acc := 0.0
var step_avg := 1.0 / 60.0
var blend_a := 1.0            # how far between the last two steps to draw (1 = newest)

func _steps_for(dt: float) -> int:
	step_avg = lerpf(step_avg, minf(dt, 0.1), 0.05)
	if absf(step_avg - STEP) < STEP * 0.025 and absf(dt - STEP) < STEP * 0.35:
		# a 60 Hz screen: exactly one step per picture, with no added delay
		step_acc = 0.0
		blend_a = 1.0
		return 1
	step_acc += dt
	var n := int(step_acc / STEP + 0.0001)
	step_acc = maxf(0.0, step_acc - n * STEP)
	if n > MAX_STEPS:
		n = MAX_STEPS
	blend_a = clampf(step_acc / STEP, 0.0, 1.0)
	return n

## Before a step: note where everything is, for drawing in between.
func _remember() -> void:
	for k in racers:
		k.was = [k.pos, k.z, k.a, k.spin_a, k.drift_vis]
	for p in projectiles:
		p.was = Vector3(p.pos.x, p.y, p.pos.y)

var _true_state: Array = []
## Move the karts to the in-between moment just for drawing. _back_to_true undoes it.
func _show_between(f: float) -> void:
	_true_state.clear()
	if f >= 0.999 or not (state == "race" or state == "finished"):
		return
	for k in racers:
		_true_state.append([k, k.pos, k.z, k.a, k.spin_a, k.drift_vis])
		if k.was.is_empty() or k.ko > 0.0 or k.was[0].distance_squared_to(k.pos) > 16.0:
			continue
		k.pos = k.was[0].lerp(k.pos, f)
		k.z = lerpf(k.was[1], k.z, f)
		k.a = k.was[2] + Kart.adiff(k.was[2], k.a) * f
		if absf(k.spin_a - k.was[3]) < 1.0:
			k.spin_a = lerpf(k.was[3], k.spin_a, f)
		k.drift_vis = lerpf(k.was[4], k.drift_vis, f)
	for p in projectiles:
		if p.has("was"):
			p.node.global_position = p.was.lerp(Vector3(p.pos.x, p.y, p.pos.y), f)

func _back_to_true() -> void:
	for e in _true_state:
		var k: Kart = e[0]
		k.pos = e[1]
		k.z = e[2]
		k.a = e[3]
		k.spin_a = e[4]
		k.drift_vis = e[5]
	_true_state.clear()

func _race_step(dt: float) -> void:
	race_time += dt
	var pk := player.prog
	var diff := net_diff if online() else difficulty
	if online():
		# AI rubber-bands against the leading human
		for k in racers:
			if k.net_owner != 0:
				pk = maxi(pk, k.prog)
	for k in racers:
		if k.puppet:
			k.net_tick(dt)
			continue
		if k.is_player or k.net_owner != 0:
			k.skill_mul = 0.9 if k.finished else 1.0
		else:
			k.skill_mul = k.skill * DIFF_MUL[diff] * (1.0 + clampf(float(pk - k.prog) / (world.N * 0.5), -0.1, 0.12 if diff > 0 else 0.04))
		var inp := player_input() if (k.is_player and not k.finished and not autotest) else k.ai_input(dt)
		k.step(dt, inp)
		if not k.is_player or k.finished or autotest:
			_ai_items(k, dt)
	if item_pressed and not player.finished:
		use_item(player, aim_dir())
	if back_pressed and not player.finished:
		fire_back(player)
	_collide_racers()
	for k in racers:
		k.lay_trail()
	_update_projectiles(dt)
	_update_boxes(dt)
	order = racers.duplicate()
	order.sort_custom(func(x, y): return _key(x) > _key(y))
	for i in order.size():
		order[i].rank = i
	if state == "finished":
		fin_t += dt
		if fin_t > 3.6:
			state = "results"
			_on_results()
			hud.show_results()
			if autotest:
				var line := ""
				for k in order:
					line += "%s lap=%d fin=%s t=%.1f kills=%d kos=%d mt=%s air=%d | " % [k.sp.name, k.lap, k.finished, k.finish_time, k.kills, k.kos, k.mt_count, k.air_n]
				print("RESULT [%s %s%s] " % [mode, theme().name, (" online id=%d" % net.my_id) if online() else ""], line, " decals=", gore.dec_n, " gp=", gp_points, " rec=", tt_record)
				if online():
					get_tree().create_timer(12.0).timeout.connect(get_tree().quit)
					return
				if mode == "gp" and gp_round < Tracks.THEMES.size() - 1:
					next_gp_race()
					return
				if not OS.has_feature("web"):
					get_tree().quit()

func _key(k: Kart) -> float:
	return 1e7 - k.finish_time if k.finished else float(k.prog)

func on_lap(k: Kart) -> void:
	if k.lap == 0:
		k.lap_start = race_time
		return
	var lt := race_time - k.lap_start
	k.last_lap = lt
	if k.best_lap < 0.0 or lt < k.best_lap:
		k.best_lap = lt
	k.lap_start = race_time
	if k.lap >= laps and not k.finished:
		k.finished = true
		k.finish_time = race_time
		finish_count += 1
		k.place = racers.filter(func(o): return o.finished).size()
		if k.is_player:
			state = "finished"
			fin_t = 0.0
			Sfx.play("beep_hi")
			msg("YOU WIN!" if k.place == 1 else "You finished " + Hud.ordinal(k.place), Color("ffe36e"), 4.0)
	elif k.is_player:
		msg("FINAL LAP!" if k.lap == laps - 1 else "Lap %d" % (k.lap + 1), Color("ff7a8a") if k.lap == laps - 1 else Color.WHITE)
		Sfx.play("get")

func _collide_racers() -> void:
	for i in racers.size():
		var a := racers[i]
		if a.ko > 0.0:
			continue
		for j in range(i + 1, racers.size()):
			var b := racers[j]
			if b.ko > 0.0:
				continue
			var d := b.pos - a.pos
			var l2 := d.length_squared()
			if l2 < 4.0 * Kart.RADIUS * Kart.RADIUS and l2 > 0.0001 and absf(a.z - b.z) < 1.5:
				var l := sqrt(l2)
				var push := (2.0 * Kart.RADIUS - l) * 0.5
				var n := d / l
				# no slowdown: each kart gets a quick sideways shove away from the
				# other, harder the faster they came together
				var va := a.forward() * a.speed
				var vb := b.forward() * b.speed
				var closing := maxf(0.0, -(vb - va).dot(n))
				var imp := clampf(2.5 + closing * 0.4, 2.5, 6.5)
				var fresh := false
				if not a.puppet:
					a.pos -= n * push * (2.0 if b.puppet else 1.0)
					var cur: float = a.nudge.dot(-n)
					if cur < imp:
						a.nudge += -n * (imp - cur)
						fresh = fresh or imp - cur > 1.5
				if not b.puppet:
					b.pos += n * push * (2.0 if a.puppet else 1.0)
					var cur2: float = b.nudge.dot(n)
					if cur2 < imp:
						b.nudge += n * (imp - cur2)
						fresh = fresh or imp - cur2 > 1.5
				if fresh and (a.is_player or b.is_player):
					Sfx.play("bump", 0.6)
					shake = maxf(shake, 0.12)

# ------------------------------------------------------------------ Carrot Rocket
## A rocket chases, then hovers behind its target for a moment (the time to counter
## it), then strikes. Change ROCKET_HOVER to give players more or less time.
const ROCKET_HOVER := 1.5          # seconds it hangs behind you before it strikes
const ROCKET_GAP := 5.0            # metres behind while hovering
const ROCKET_CATCH := 10.0         # this close counts as having caught up
const ROCKET_ESCAPE := 0.9         # use a Sugar Rush within this long of it arriving to get away
const ROCKET_HOVER_MAX := 1.05      # fastest hover against a Sugar Rush (x top speed)
const ROCKET_STRIKE := 1.45         # strike speed against a Sugar Rush (x top speed)
const ROCKET_FUEL := 1.4           # seconds of strike before it runs out of fuel
## Chance that a computer racer reacts to a rocket, by difficulty, and how long it takes.
const AI_COUNTER := [0.25, 0.45, 0.65]
const AI_REACT := Vector2(0.5, 1.1)
## Items that destroy a rocket when sent backwards, best first.
const COUNTERS := ["mine", "fakebox", "saw", "rocket"]

## True on the one device that decides what happens to this rocket: the target's own
## (the host for computer racers). Everyone else just draws it and waits to be told.
func _rocket_mine(p: Dictionary) -> bool:
	var tg: Kart = p.target
	if tg == null:
		return not online() or net.is_host
	return not tg.puppet

func _rocket_can_catch(p: Dictionary) -> bool:
	var tg: Kart = p.target
	if tg == null or tg.ko > 0.0 or tg.finished or p.t < 0.12:
		return false
	return tg.pos.distance_to(p.pos) < ROCKET_CATCH

func _rocket_start_hover(p: Dictionary) -> void:
	var tg: Kart = p.target
	p.mode = "hover"
	p.hover_t = 0.0
	p.life = 60.0
	p.gap = maxf(ROCKET_GAP, tg.pos.distance_to(p.pos)) if (p.pos - tg.pos).dot(tg.forward()) < 0.0 else ROCKET_GAP
	p.outrun = false
	# more than one can hover behind the same kart: they spread out side by side
	var others := projectiles.filter(func(o): return o != p and o.type == "rocket" and o.target == tg and o.get("mode", "chase") != "chase").size()
	p.side = [0.0, 1.1, -1.1, 2.0, -2.0, 0.6][mini(others, 5)]
	var at := tg.behind(p.gap)
	p.off = Vector3(p.pos.x, p.y, p.pos.y) - at      # fades out, so it swings in smoothly
	p.ai_at = -1.0
	if not tg.puppet and (not tg.is_player or autotest) and randf() < AI_COUNTER[net_diff if online() else difficulty]:
		p.ai_at = randf_range(AI_REACT.x, AI_REACT.y)
	if tg.is_player:
		Sfx.play("lock")

func _rocket_guided(p: Dictionary, dt: float) -> void:
	var tg: Kart = p.target
	if tg == null or tg.ko > 0.0 or tg.finished:
		_rocket_fizzle(p, "")
		return
	var top: float = Kart.SPD * speed_mul()
	p.hover_t += dt
	if tg.sugar > 0.0 and p.mode == "hover" and p.hover_t <= ROCKET_ESCAPE:
		p.outrun = true                 # a Sugar Rush can leave it behind
	var v := absf(tg.speed)
	var rv: float
	if p.mode == "hover":
		rv = clampf(v + (p.gap - ROCKET_GAP) * 5.0, 0.0, 200.0)
		if p.outrun:
			rv = minf(rv, top * ROCKET_HOVER_MAX)
		if p.ai_at >= 0.0 and p.hover_t >= p.ai_at:
			p.ai_at = -1.0
			_ai_counter(tg)
		if p.hover_t >= ROCKET_HOVER:
			p.mode = "strike"
			p.strike_t = 0.0
			if tg.is_player or vol_at(tg.pos) > 0.3:
				Sfx.play("whoosh")
	else:
		p.strike_t += dt
		rv = top * ROCKET_STRIKE if p.outrun else maxf(top * ROCKET_STRIKE, v + 16.0)
		if p.strike_t > ROCKET_FUEL and _rocket_mine(p):
			_rocket_fizzle(p, "Outran it!")
			if online():
				net.send_kill(int(p.get("pid", -1)), -2)
			return
		if p.strike_t > ROCKET_FUEL + 2.5:       # no word from the target's device
			_rocket_fizzle(p, "")
			return
	p.gap = maxf(p.gap + (v - rv) * dt, 0.6 if p.mode == "strike" else 2.5)
	p.off *= exp(-7.0 * dt)
	var at := tg.behind(p.gap)
	var nx := tg.behind(maxf(0.0, p.gap - 1.5))
	var hd := Vector2(nx.x - at.x, nx.z - at.z)
	if hd.length() > 0.05:
		p.a = atan2(hd.y, hd.x)
	var wob := 1.0 if p.mode == "hover" else maxf(0.0, 1.0 - p.strike_t * 5.0)
	var side: float = (p.side + sin(p.hover_t * 7.0) * 0.35) * wob
	p.pos = Vector2(at.x - sin(p.a) * side, at.z + cos(p.a) * side) + Vector2(p.off.x, p.off.z)
	p.y = at.y + 0.9 + (0.8 + sin(p.hover_t * 9.0) * 0.12) * wob + p.off.y + minf(1.2, Vector2(p.off.x, p.off.z).length() * 0.12)
	if p.mode == "strike" and p.gap < 1.7 and not tg.puppet:
		if not hit_kart(tg, p):
			_rocket_fizzle(p, "")            # just respawned: it passes harmlessly
			return
		p.life = 0.0
		p.hit = true

## Out of fuel, or nobody left to hit: a puff of smoke and it is gone.
func _rocket_fizzle(p: Dictionary, why: String) -> void:
	p.life = 0.0
	p.hit = true
	var at := Vector3(p.pos.x, p.y, p.pos.y)
	for i in 7:
		gore.puff(at, Vector3(randf_range(-2, 2), randf_range(0.5, 2.5), randf_range(-2, 2)), Color("f4f0fa"), randf_range(0.4, 0.7), 0.6, 0.5, true)
	var tg: Kart = p.target
	if why != "" and tg:
		if tg.is_player:
			Sfx.play("get")
			msg(why, Color("ffb060"))
		elif p.owner and p.owner.is_player:
			msg(tg.sp.name + " outran your rocket!", Color("ffb060"))

## Something was destroyed by something else in mid race.
func _counter_fx(at: Vector3, big: bool) -> void:
	gore.explosion(at, 20 if big else 14)
	if not big:
		return
	gore.impact(at, Color("7fe8ff"), 5.0)
	gore.impact(at, Color.WHITE, 3.0)
	gore.ring(at - Vector3(0, 0.6, 0), Color("7fe8ff"), 7.0)
	gore.sparkle(at, 22, [Color("7fe8ff"), Color("ffe36e"), Color.WHITE])
	var vol := maxf(vol_at(Vector2(at.x, at.z)), 0.0)
	if vol > 0.05:
		Sfx.play("counter", vol)
		Sfx.play("boom", vol * 0.6)

## p and q destroyed each other (either way round). Same on every device.
func _pair_destroyed(p: Dictionary, q: Dictionary) -> void:
	var rk := p if p.type == "rocket" else (q if q.type == "rocket" else {})
	var other := q if rk == p else p
	var at := Vector3((p.pos.x + q.pos.x) * 0.5, maxf(p.y, q.y) + 0.3, (p.pos.y + q.pos.y) * 0.5)
	var tg: Kart = rk.get("target") if not rk.is_empty() else null
	var countered: bool = tg != null and other.owner == tg
	_counter_fx(at, countered or p.speed > 0.0 and q.speed > 0.0)
	for d in [p, q]:
		d.life = 0.0
		d.hit = true
	if countered:
		if tg.is_player:
			fx.event("bump")
			Pad.rumble("counter")
			msg("COUNTERED!", Color("7fe8ff"), 2.0)
		elif rk.owner and rk.owner.is_player:
			msg(tg.sp.name + " countered your rocket!", Color("7fe8ff"))

## Closest the two came to each other during the last step (they can be very fast).
static func _swept(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> float:
	var r0 := b0 - a0
	var rv := (b1 - b0) - (a1 - a0)
	var l := rv.length_squared()
	var f := clampf(-r0.dot(rv) / l, 0.0, 1.0) if l > 0.000001 else 0.0
	return (r0 + rv * f).length_squared()

## Items hitting items. Rockets, saws and traps destroy each other; the one
## exception is Slime, which a rocket flies straight over.
func _item_clashes() -> void:
	for i in projectiles.size():
		var p := projectiles[i]
		if p.life <= 0.0 or p.speed <= 0.0 or p.fly > 0.0 or p.get("warm", false):
			continue
		for j in projectiles.size():
			var q := projectiles[j]
			if q == p or q.life <= 0.0 or (q.speed > 0.0 and q.fly <= 0.0 and j < i):
				continue
			var both: bool = q.speed > 0.0 and q.fly <= 0.0
			if p.type == "rocket" and q.type == "slime":
				continue
			var guided: bool = p.get("mode", "chase") != "chase" or q.get("mode", "chase") != "chase"
			if both and (p.owner == q.owner or (p.type == "rocket" and q.type == "rocket" and p.target == q.target and p.target != null)):
				continue               # your own shots, or two rockets after the same kart
			if absf(p.y - q.y) > 2.6:
				continue
			# who decides: the kart being chased, otherwise the host
			var rk := p if p.type == "rocket" and p.target != null else (q if q.type == "rocket" and q.target != null else {})
			if not (_rocket_mine(rk) if not rk.is_empty() else (not online() or net.is_host)):
				continue
			var reach := 1.9 if guided else (1.4 if both else 1.12)
			if _swept(p.prev, p.pos, q.prev, q.pos) < reach * reach:
				if online():
					net.send_kill(int(p.get("pid", -1)), int(q.get("pid", -1)))
				_pair_destroyed(p, q)
				break

## Which slot to send backwards: with a rocket behind you, one that stops it.
func _back_slot(k: Kart) -> int:
	var cur := k.cur_slot()
	if cur < 0:
		return -1
	var o := 1 - cur
	if rocket_on(k):
		for s in [cur, o]:
			if k.items[s] in COUNTERS:
				return s
		for s in [cur, o]:
			if k.items[s] == "shield":
				return s
	for s in [cur, o]:
		if k.items[s] in ["mine", "fakebox", "slime", "saw", "rocket"]:
			return s
	return cur

## One press: send something backwards.
func fire_back(k: Kart) -> void:
	var s := _back_slot(k)
	if s < 0:
		return
	k.sel = s
	use_item(k, -1)

## The most urgent rocket after this kart ({} if none).
func rocket_on(k: Kart) -> Dictionary:
	var best := {}
	for p in projectiles:
		if p.type == "rocket" and p.target == k and p.life > 0.0 and not p.get("warm", false):
			if best.is_empty() or p.get("hover_t", -1.0) > best.get("hover_t", -1.0):
				best = p
	return best

## A computer racer reacts to a rocket behind it, with whatever it is really holding.
func _ai_counter(k: Kart) -> void:
	if k.ko > 0.0 or k.stun > 0.0 or k.spin > 0.0 or k.shield > 0.0:
		return
	for want in COUNTERS + ["shield", "boost"]:
		for s in 2:
			if k.items[s] == want:
				k.sel = s
				use_item(k, -1)
				return

func _update_projectiles(dt: float) -> void:
	var N := world.N
	for p in projectiles:
		p.prev = p.pos
	var i := projectiles.size() - 1
	while i >= 0:
		var p: Dictionary = projectiles[i]
		p.t += dt
		p.life -= dt
		# track progress along the road
		var best: int = p.seg
		var bd := INF
		for o in range(-15, 16):
			var q := (int(p.seg) + o + N) % N
			var dd := world.P[q].distance_squared_to(p.pos)
			if dd < bd:
				bd = dd
				best = q
		p.seg = best
		if not p.has("prev"):
			p.prev = p.pos
		if p.get("mode", "chase") == "chase" and p.type == "rocket" and _rocket_can_catch(p):
			_rocket_start_hover(p)
		var guided: bool = p.get("mode", "chase") != "chase"
		if guided:
			_rocket_guided(p, dt)
		if p.type == "rocket":
			var tg: Kart = p.target
			var aim_pt: Vector2
			if tg and tg.ko <= 0.0 and tg.pos.distance_to(p.pos) < 9.0:
				aim_pt = tg.pos
			else:
				aim_pt = world.P[(best + 10 * int(p.dir) + N) % N]
			if not guided:
				p.a += clampf(Kart.adiff(p.a, atan2(aim_pt.y - p.pos.y, aim_pt.x - p.pos.x)), -4.0 * dt, 4.0 * dt)
			p["trail"] = p.get("trail", 0.0) + dt
			var tail := Vector3(p.pos.x, p.y, p.pos.y) - Vector3(cos(p.a), 0, sin(p.a)) * 0.9
			while p.trail > 0.035:
				p.trail -= 0.035
				var jit := Vector3(randf_range(-0.12, 0.12), randf_range(-0.1, 0.12), randf_range(-0.12, 0.12))
				if randi() % 3 == 0:
					gore.puff(tail + jit, Vector3(0, 0.8, 0), Color("ffb347") if randf() < 0.5 else Color("ffe65a"), 0.42, 0.2)
				else:
					gore.puff(tail + jit, Vector3(0, 1.2, 0), Color("f4f0fa"), randf_range(0.4, 0.62), 0.55, 0.5, true)
		if guided:
			pass
		elif p.speed > 0.0:
			p.pos += Vector2(cos(p.a), sin(p.a)) * p.speed * dt
			var nn := world.nearest_local(p.pos, best, 6)
			var pfw: float = world.fence_at(int(nn.x), nn.y)
			if absf(nn.y) > pfw - 0.5 and not world.is_open(int(nn.x), nn.y):
				var ii := int(nn.x)
				var foot := world.P[ii].lerp(world.P[(ii + 1) % N], nn.z)
				var w: Vector2 = (p.pos - foot).normalized()
				if p.type == "saw":
					var dv := Vector2(cos(p.a), sin(p.a))
					var vn := dv.dot(w)
					if vn > 0.0:
						dv -= 2.0 * vn * w
						p.a = atan2(dv.y, dv.x)
						p.bounces += 1
						gore.sparkle(Vector3(p.pos.x, p.y, p.pos.y), 8, [Color("ffe680"), Color.WHITE])
						if p.bounces > 4:
							p.life = 0.0
						elif vol_at(p.pos) > 0.2:
							Sfx.play("bump", vol_at(p.pos))
					p.pos = foot + w * (pfw - 0.55)
				elif p.fly > 0.0:
					p.pos = foot + w * (pfw - 0.65)
					p.speed = 0.0
				elif p.type == "rocket" and p.target != null:
					p.pos = foot + w * (pfw - 0.6)      # still chasing: slide along the fence
				else:
					p.life = 0.0
			var g := world.ground(p.pos, world.nearest_local(p.pos, best, 4)).x
			if p.fly > 0.0:
				p.y = g + sin(PI * minf(1.0, p.t / p.fly)) * 2.25
				p.speed *= 1.0 - 1.5 * dt
				if p.t >= p.fly:
					p.speed = 0.0
					p.y = g
					p.fly = 0.0
			elif g - p.y > (2.25 if p.type == "rocket" else 1.0):
				p.life = 0.0
			else:
				p.y = g + (0.9 if p.type == "rocket" else 0.55)
		else:
			p.y = world.ground(p.pos, world.nearest_local(p.pos, best, 4)).x
		if p.life > 0.0 and not guided:
			for k in racers:
				if k.puppet or k.ko > 0.0 or (k == p.owner and p.t < 1.2):
					continue
				var from: Vector2 = k.was[0] if not k.was.is_empty() and k.was[0].distance_squared_to(k.pos) < 16.0 else k.pos
				if _swept(from, k.pos, p.prev, p.pos) < (2.25 if p.type == "slime" else 1.9) and absf(k.z - p.y) < 2.25:
					if hit_kart(k, p):
						p.life = 0.0
						p.hit = true
						break
		var node: Node3D = p.node
		node.global_position = Vector3(p.pos.x, p.y, p.pos.y)
		node.rotation.y = atan2(-cos(p.a), -sin(p.a))
		if p.type == "saw":
			node.get_child(0).rotation.y += dt * 25.0
			# grinding sparks thrown backwards off the ground
			if p.speed > 0.0 and randf() < dt * 45.0:
				var bk := -Vector2(cos(p.a), sin(p.a))
				gore._add(Vector3(p.pos.x, p.y - 0.4, p.pos.y), Vector3(bk.x * randf_range(4, 9) + randf_range(-3, 3), randf_range(2, 6), bk.y * randf_range(4, 9) + randf_range(-3, 3)), 3, Color("ffe680") if randf() < 0.6 else Color.WHITE, 0.09, 0.3)
		elif p.type == "rocket":
			var fl: Node3D = node.get_child(0).get_node("Flame")
			fl.scale = Vector3(1.0 + sin(t * 47.0) * 0.18, 1.0 + cos(t * 39.0) * 0.18, 1.0 + sin(t * 61.0) * 0.3)
			node.get_child(0).rotation.z = sin(t * 9.0) * 0.12
		elif p.type == "mine":
			# the light blinks faster the longer it has been armed; a red warning ring pulses out
			var lt: MeshInstance3D = node.get_child(0).get_node("Light")
			var on := fmod(p.t * 2.5, 1.0) < 0.5
			lt.material_override.set_shader_parameter("albedo", Color("ff3355") if on else Color("6a1024"))
			lt.scale = Vector3.ONE * (1.25 if on else 0.9)
			if p.speed <= 0.0:
				var ph := fmod(p.t, 1.6)
				if ph < dt:
					gore.ring(Vector3(p.pos.x, p.y, p.pos.y), Color("ff3355"), 3.4, 0.5)
		elif p.type == "slime":
			# wobbles like jelly, with the odd bubble popping
			var wob := sin(p.t * 5.0) * 0.07
			node.get_child(0).scale = Vector3(1.0 + wob, 1.0 - wob * 1.6, 1.0 + wob)
			node.get_child(0).get_node("Head").position.y = sin(p.t * 3.1) * 0.03
			if p.speed <= 0.0 and randf() < dt * 1.2:
				gore.puff(Vector3(p.pos.x + randf_range(-0.6, 0.6), p.y + 0.15, p.pos.y + randf_range(-0.6, 0.6)), Vector3(0, 1.6, 0), Color("c4f89a"), randf_range(0.14, 0.24), 0.45, 0.4)
		elif p.type == "fakebox":
			# spins the opposite way to real boxes, same colour cycling
			var bx: MeshInstance3D = node.get_child(0).get_node("Box")
			node.get_child(0).rotation.y = -node.rotation.y
			bx.rotation = Vector3(-(t * 0.9 + 1.7), -t * 1.3, 0)
			bx.position.y = 1.0 + sin(t * 3.0) * 0.15
			bx.material_override.set_shader_parameter("albedo", Color.from_hsv(fmod(t * 0.25 + 0.3, 1.0), 0.55, 1.0))
		i -= 1
	_item_clashes()
	for j in range(projectiles.size() - 1, -1, -1):
		var p := projectiles[j]
		if p.life <= 0.0:
			if not p.hit and (p.type == "rocket" or p.type == "saw"):
				gore.explosion(Vector3(p.pos.x, p.y, p.pos.y), 20 if p.type == "rocket" else 8)
			p.node.queue_free()
			projectiles.remove_at(j)

func _update_boxes(dt: float) -> void:
	if mode == "tt":
		return
	for bi in boxes.size():
		var b: Dictionary = boxes[bi]
		if not b.active:
			b.t -= dt
			if b.t <= 0.0:
				b.active = true
			continue
		for k in racers:
			if k.ko > 0.0 or k.puppet:
				continue
			var bp: Vector3 = b.pos
			if k.pos.distance_squared_to(Vector2(bp.x, bp.z)) < 2.25 and absf(k.z - bp.y + 1.0) < 2.0:
				b.active = false
				b.t = 3.0
				gore.sparkle(bp, 16)
				gore.pop(bp, Color("ffe36e"))
				if online():
					net.send_box(bi)
				if k.free_slot() >= 0 and k.roulette <= 0.0:
					k.roulette = 1.1 if k.is_player else 0.6
					k.pending = roll_item(k.rank)
					if k.is_player:
						Sfx.play("pick")
				break

func _update_boxes_visual() -> void:
	if mm_box == null:
		return
	var n := 0
	var c := cam.global_position
	var fw := -cam.global_basis.z
	var a := mm_box.multimesh
	var q := mm_mark.multimesh
	if state == "loading" and load_f >= 4 and player:
		# show one right in front of the camera behind the loading screen
		var f := player.forward()
		var w := Transform3D(Basis(), Vector3(player.pos.x + f.x * 6.0, player.z + 1.5, player.pos.y + f.y * 6.0))
		a.set_instance_transform(0, w)
		a.set_instance_color(0, Color.WHITE)
		q.set_instance_transform(0, w)
		a.visible_instance_count = 1
		q.visible_instance_count = 1
		return
	for b in boxes:
		if not b.active:
			continue
		var p: Vector3 = b.pos
		var to := p - c
		var along := to.dot(fw)
		if along < -2.0 or along > BOX_FAR or to.length_squared() > along * along * 6.0 + 60.0:
			continue
		p.y += sin(t * 3.0 + b.ph) * 0.15
		var xf := Transform3D(Basis.from_euler(Vector3(t * 0.9 + b.ph, t * 1.3, 0)), p)
		a.set_instance_transform(n, xf)
		a.set_instance_color(n, Color.from_hsv(fmod(t * 0.25 + b.ph, 1.0), 0.55, 1.0).srgb_to_linear())
		q.set_instance_transform(n, xf)
		n += 1
	a.visible_instance_count = n
	q.visible_instance_count = n

# ------------------------------------------------------------------ camera
func _menu_cam() -> void:
	if menu_view == "garage" and player:
		var kp := Vector3(player.pos.x, player.z, player.pos.y)
		var aa := t * 0.5
		var off := Vector3(cos(aa), 0, sin(aa)) * 4.2
		cam.global_position = kp + off + Vector3(0, 1.7, 0)
		# aim a little to the kart's left so it sits right of the menu panel
		var side := cam.global_transform.basis.x
		cam.look_at(kp + Vector3(0, 0.75, 0) - side * 1.3)
		return
	var aa2 := t * 0.12
	var c := Vector2(world.P[0].x, world.P[0].y)
	var p := c + Vector2(cos(aa2), sin(aa2)) * 13.0
	cam.global_position = Vector3(p.x, maxf(world.TH[0] + 4.5, world.terrain_h(p.x, p.y) + 2.0), p.y)
	cam.look_at(Vector3(c.x, world.TH[0] + 0.8, c.y))

func _follow_cam(dt: float) -> void:
	var P := player
	var tp := P.ko_pos if P.ko > 0.0 else Vector3(P.pos.x, P.z, P.pos.y)
	var back := looking_back() and P.ko <= 0.0
	if P.ko <= 0.0:
		cam_a += Kart.adiff(cam_a, P.a + fx.yaw_off) * minf(1.0, 5.0 * dt)
	var f := Vector2(cos(cam_a), sin(cam_a))
	var bumper := cam_mode == 3 and P.ko <= 0.0
	P.body.visible = not bumper
	if not bumper:
		bump_was = false
	# own smoke/flames would fill a bumper-cam rear view
	for e in [P.smoke_l, P.smoke_r, P.flames]:
		e.visible = not (bumper and back)
	if bumper:
		# First person from the kart's nose. Not bolted to the kart: the heading is
		# smoothed (about a tenth of a second), a drift only swings it partway, and
		# body lean, hops and spins are ignored, so steering flicks become smooth sweeps.
		var want_a: float = P.a + P.drift_vis * 0.35
		if not bump_was:
			bump_a = want_a
			bump_up = P.tilt_n
		bump_a += Kart.adiff(bump_a, want_a) * minf(1.0, 9.0 * dt)
		bump_up = bump_up.lerp(P.tilt_n, minf(1.0, 5.0 * dt)).normalized()
		var f3 := Vector3(cos(bump_a), 0, sin(bump_a))
		var fwd := (f3 - bump_up * f3.dot(bump_up)).normalized()
		if back:
			fwd = -fwd
		var base := Vector3(P.pos.x, P.z, P.pos.y)
		cam.global_position = base + bump_up * 1.4 + fwd * (1.15 if back else 0.9)
		# aim well down the road: a far target keeps the horizon steady
		cam.look_at(base + bump_up * 0.8 + fwd * 24.0, bump_up)
	else:
		# chase cameras: distance, height, look-ahead, look height
		# Close has a slightly tighter lens than Normal and sits in close and low, so the
		# kart is big on screen but the road still rushes past
		var prm: Array = [[3.3, 2.5, 1.9, 1.05], [3.3, 2.4, 2.0, 0.8], [4.4, 3.0, 2.5, 0.9]][mini(cam_mode, 2)]
		var dist: float = 9.0 if P.ko > 0.0 else float(prm[0]) + fx.dist_extra * [0.75, 0.55, 0.7][mini(cam_mode, 2)]
		var hgt: float = 5.0 if P.ko > 0.0 else float(prm[1]) + fx.height_off
		var fd := -f if back else f
		var cp := Vector2(tp.x, tp.z) - fd * dist
		var nr := world.nearest_global(cp, 12.0)
		var gh := world.terrain_h(cp.x, cp.y)
		if nr.x >= 0:
			gh = maxf(gh, world.ground(cp, nr).x)
		var target_h := maxf(tp.y + hgt, gh + 1.2)
		cam_h += (target_h - cam_h) * minf(1.0, 6.0 * dt)
		cam_h = maxf(cam_h, gh + 1.0)
		var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.25 if fx.level == 0 else Vector3.ZERO
		cam.global_position = Vector3(cp.x, cam_h, cp.y) + jitter
		cam.look_at(Vector3(tp.x + fd.x * float(prm[2]), tp.y + float(prm[3]), tp.z + fd.y * float(prm[2])))
	# speed effects: drift roll and shake, applied in the camera's own frame
	if bumper:
		bump_was = true
	var sk := 0.3 if bumper else 1.0
	var cb := cam.global_basis.orthonormalized()
	cam.global_position += cb * fx.shake_pos * sk
	var roll: float = fx.roll * (0.5 if bumper else 1.0) * (-1.0 if back else 1.0)
	cam.global_basis = (cb * Basis.from_euler(Vector3(fx.shake_rot.x * sk, fx.shake_rot.y * sk, roll + fx.shake_rot.z * sk))).orthonormalized()
