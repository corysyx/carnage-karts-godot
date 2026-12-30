extends SceneTree
## Every item against every other item and defence, in real racing on all four tracks:
## godot --headless --path . --fixed-fps 60 -s tools/item_matrix.gd
var r: Node
var pid := 5000
var bad := 0
func say(n: String, ok: bool, extra := "") -> void:
	if not ok: bad += 1
	print("MX ", "ok   " if ok else "FAIL ", n, "  ", extra)
func fr(n := 1) -> void:
	for _i in n: await process_frame
func clear() -> void:
	for p in r.projectiles: p.node.queue_free()
	r.projectiles.clear()
	for k in r.racers:
		k.items = [null, null]; k.shield = 0.0; k.ko = 0.0 if k.ko <= 0.0 else 0.01; k.stun = 0.0; k.spin = 0.0; k.swarm = 0.0; k.boost = 0.0; k.sugar = 0.0; k.invuln = 0.0; k.finished = false; k.lap = mini(k.lap, 0)
func shoot(by: Kart, it: String, aim: int, tg: Kart = null) -> Dictionary:
	pid += 1
	r._fire(by, it, aim, tg, pid)
	return r.projectiles[-1]
## A rocket after `T`; when it has hovered for `at` seconds, T sends `it` backwards.
func duel(it: String, at: float) -> String:
	clear()
	await fr(3)
	var T: Kart = r.racers[0]
	var S: Kart = r.racers[1]
	while T.ko > 0.0 or S.ko > 0.0 or T.speed < 14.0: await process_frame
	S.pos = Vector2(T.behind(20.0).x, T.behind(20.0).z); S.nr = r.world.nearest_local(S.pos, T.seg, 60); S.seg = int(S.nr.x); S.a = T.a; S.speed = T.speed; S.z = r.world.ground(S.pos, S.nr).x
	T.invuln = 0.0
	var p := shoot(S, "rocket", 1, T)
	var used := it == ""
	var t0: float = r.race_time
	var kos := T.kos
	var others := func() -> int:
		var n := 0
		for k in r.racers:
			if k != T: n += k.kos
		return n
	var ok0: int = others.call()
	while r.race_time - t0 < 9.0:
		await process_frame
		T.items = [null, null] if used else T.items
		if not used and p.get("mode", "chase") != "chase" and (p.hover_t >= at):
			used = true
			T.items = [it, null]; T.sel = 0
			r.fire_back(T)
		if T.kos > kos:
			if used and it in ["mine", "fakebox", "saw", "rocket"] and others.call() > ok0:
				return await duel(it, at)      # another kart took the counter
			return "HIT"
		if not r.projectiles.has(p):
			await fr(2)
			if T.kos == kos and others.call() > ok0:
				return await duel(it, at)      # someone else drove into it: run that one again
			return "HIT" if T.kos > kos else ("blocked" if it == "shield" and T.shield <= 0.0 else ("destroyed" if it in ["mine", "fakebox", "saw", "rocket"] else "gone"))
	return "timeout"
func _init() -> void:
	r = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(r)
	await fr(3)
	r.autotest = true
	r.speed_class = 1
	seed(11)
	for m in 4:
		r.load_map(m)
		r.laps = 99
		r.begin_mode("quick")
		while r.state != "race": await process_frame
		r.mode = "tt"                       # no boxes: only the items this test hands out
		for b in r.boxes: b.active = false
		for k in r.racers: k.lap = 0
		await fr(240)
		var nm: String = Tracks.THEMES[m].name
		for it in ["", "mine", "fakebox", "saw", "rocket", "slime", "beehive", "shield"]:
			var res := {}
			for at in [0.0, 0.5, 1.0, 1.4, 1.6]:
				for _n in 3:
					var o: String = await duel(it, at)
					res[o] = res.get(o, 0) + 1
			var want: String = {"": "HIT", "slime": "HIT", "beehive": "HIT", "shield": "blocked"}.get(it, "destroyed")
			say("%s: rocket vs %s" % [nm, it if it != "" else "nothing"], res.get(want, 0) >= 14, str(res))
		for sc in 3:
			r.speed_class = sc
			await fr(120)
			var esc := {0.0: 0, 0.7: 0, 1.1: 0, 1.4: 0}
			for at in esc:
				for _n in 8:
					if await duel("boost", at) != "HIT": esc[at] += 1
			say("%s %s: Sugar Rush escapes early, not late" % [nm, r.SPEED_NAME[sc]], esc[0.0] + esc[0.7] >= 8 and esc[1.1] + esc[1.4] <= 4, "of 8: " + str(esc))
		r.speed_class = 1
	# ---- items against items, on a quiet bit of road
	r.load_map(0); r.begin_mode("quick")
	while r.state != "race": await process_frame
	r.mode = "tt"
	for b in r.boxes: b.active = false
	var A: Kart = r.racers[0]; var B: Kart = r.racers[1]
	for a in ["rocket", "saw"]:
		for b in ["rocket", "saw", "mine", "fakebox", "slime"]:
			var both := 0; var pb := 0
			for _n in 6:
				clear()
				for i in r.racers.size():
					r.racers[i].place_on_grid((400 + i * 5) % r.world.N, 0.0); r.racers[i].stun = 9.0
				var s := 60
				A.place_on_grid(s, 0.0); B.place_on_grid(s + 24, 0.0); B.stun = 9.0; A.stun = 9.0
				var p := shoot(A, a, 1); p.target = null
				var q := shoot(B, b, -1); q.target = null
				B.place_on_grid(300, 0.0); A.place_on_grid(330, 0.0)
				await fr(75)
				var pl: bool = r.projectiles.has(p); var ql: bool = r.projectiles.has(q)
				if not pl and not ql: both += 1
				elif pl and ql or (not pl and ql): pb += 1
			var passes: bool = a == "rocket" and b == "slime"
			say("%s meets %s" % [a, b], (pb if passes else both) == 6, "both gone %d/6, passes %d/6" % [both, pb])
	# ---- items against karts
	for it in ["rocket", "saw", "mine", "slime", "fakebox"]:
		for st in ["plain", "shield", "invuln"]:
			clear()
			var K: Kart = r.racers[2]
			K.ko = 0.0; K.invuln = 0.0; K.place_on_grid(200, 0.0); K.shield = 5.0 if st == "shield" else 0.0
			if st == "invuln": K.invuln = 5.0
			var kos := K.kos
			r.hit_kart(K, {"type": it, "owner": r.racers[3], "a": 0.0, "pid": 1})
			var got := "ko" if K.kos > kos else ("spin" if K.spin > 0 else ("stun" if K.stun > 0 else ("popped" if st == "shield" and K.shield <= 0 else "nothing")))
			var want: String = {"shield": "popped", "invuln": "nothing"}.get(st, {"slime": "spin", "fakebox": "stun"}.get(it, "ko"))
			say("%s on a %s kart" % [it, st], got == want, got)
	# ---- beehive
	clear()
	r.order = r.racers.duplicate()
	for i in 6: r.racers[i].rank = i; r.racers[i].ko = 0.0; r.racers[i].stun = 0.0
	r.racers[0].shield = 5.0
	r._fire(r.racers[5], "beehive", 0, null, 9999)
	say("beehive: shield keeps bees off", r.racers[0].swarm <= 0.0 and r.racers[0].shield > 0.0)
	say("beehive: swarms an unprotected kart", r.racers[1].swarm > 0.0)
	r._fire(r.racers[1], "boost", 0, null, 9998)
	say("beehive: Sugar Rush shakes bees off", r.racers[1].swarm <= 0.0 and r.racers[2].swarm > 0.0)
	print("MX done, %d failed" % bad)
	quit()
