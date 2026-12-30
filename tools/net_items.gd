extends SceneTree
## Online items: two copies on one machine. Each kart's own device counters rockets in a way
## picked from the rocket's number, and both copies print what they saw; the lines must match.
##   godot --headless --path . -s tools/net_items.gd -- --as=host &   ... -- --as=join
var r: Node
var seen := {}
func _init() -> void:
	var hosting := "--as=host" in OS.get_cmdline_user_args()
	r = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	r.name = "Main"
	root.add_child(r)
	for _i in 5: await process_frame
	r.autotest = true
	r.net.use_enet = true
	if hosting:
		r.net.host()
		while r.net.players.size() < 2: await process_frame
		await create_timer(0.5).timeout
		r.net.start()
	else:
		await create_timer(1.5).timeout
		r.net.join("127.0.0.1")
	while r.state != "race": await process_frame
	for b in r.boxes: b.active = false
	r.laps = 99
	var next := 6.0
	var turn := 0
	while r.race_time < 95.0:
		await process_frame
		for b in r.boxes: b.active = false
		for k in r.racers:
			if not k.puppet and r.rocket_on(k).is_empty(): k.items = [null, null]
		# each side fires in turn at a kart the other side (or itself) owns
		if r.race_time > next:
			next += 2.0
			turn += 1
			if (turn % 2 == 0) == hosting:
				var S: Kart = r.player
				if S.ko <= 0.0:
					var ts: Array = r.racers.filter(func(k): return k != S and k.ko <= 0.0)
					var T: Kart = ts[(turn / 2) % ts.size()] if turn % 3 else ts.filter(func(k): return k.net_owner != 0)[0] if ts.filter(func(k): return k.net_owner != 0).size() else ts[0]
					var bk: Vector3 = T.behind(14.0)
					S.pos = Vector2(bk.x, bk.z); S.z = bk.y; S.a = T.a; S.seg = (T.seg - 28 + r.world.N) % r.world.N; S.nr = r.world.nearest_local(S.pos, S.seg, 40); S.speed = T.speed
					r.pid_n += 1
					var pid: int = r.net.my_id * 100000 % 90000000 + r.pid_n
					r._fire(S, "rocket", 1, T, pid)
					r.net.send_item([S.idx, "rocket", 1, S.pos.x, S.pos.y, S.z, S.a, S.speed, T.idx, pid])
		for p in r.projectiles:
			if p.type != "rocket" or p.target == null or p.get("mode", "chase") == "chase": continue
			var pid: int = p.pid
			if not seen.has(pid):
				seen[pid] = {"p": p, "T": p.target, "way": pid % 6, "done": false, "end": -1.0, "ko": false, "shield": false, "log": ""}
				if not p.target.puppet: p.ai_at = -1.0
			var e: Dictionary = seen[pid]
			var T: Kart = p.target
			if not T.puppet and not e.done and p.hover_t >= (0.1 if e.way == 5 else 0.5):
				e.done = true
				var it: String = ["", "mine", "saw", "shield", "fakebox", "boost"][e.way]
				if it != "":
					T.items = [it, null]; T.sel = 0
					r.fire_back(T)
		for pid in seen:
			var e: Dictionary = seen[pid]
			if e.log != "": continue
			if e.end < 0.0 and not r.projectiles.has(e.p): e.end = r.race_time
			if e.end >= 0.0:
				if e.T.ko > 0.0: e.ko = true
				if r.race_time > e.end + 0.6:
					e.log = "KO" if e.ko else "safe"
					print("NI %d %s %s %s" % [pid, ["none", "mine", "saw", "shield", "zapbox", "sugar"][e.way], e.T.sp.name, e.log])
	print("NI end")
	quit()
