extends Node
## Debug: godot --path . -- --treetest=<map>
## Drives the player head-on into trees/rocks on the run-off (preferring tight pairs)
## with the gas held, and reports whether it ever gets stuck.
var trials := []
var cur := -1
var t := 0.0
var start := Vector2.ZERO
var hist := []
var stuck := 0
var results := []
func _ready() -> void:
	var r = get_parent()
	var mi := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--treetest="):
			mi = int(a.substr(11))
	r.load_map(mi)
	r.begin_mode("quick")
func _pick() -> void:
	var w = get_parent().world
	var obs := []
	for key in w.obstacles:
		for o in w.obstacles[key]:
			obs.append(o)
	# score: close neighbours first (gaps a kart could wedge into)
	var scored := []
	for o in obs:
		var c := Vector2(o.x, o.y)
		var nr: Vector3 = w.nearest_global(c, 40.0)
		if nr.x < 0:
			continue
		var ln: float = w.lat_n(int(nr.x), nr.y)
		if ln < WorldGen.WALL_IN + 1.0 or absf(nr.y) > w.fence_at(int(nr.x), nr.y) - 1.0:
			continue
		var best := 99.0
		for o2 in obs:
			if o2 != o:
				best = minf(best, Vector2(o2.x, o2.y).distance_to(c) - o.z - o2.z)
		scored.append([best, o, int(nr.x), signf(nr.y)])
	scored.sort_custom(func(x, y): return x[0] < y[0])
	for s in scored.slice(0, 10):
		trials.append(s)
	for s in scored.slice(scored.size() / 2, scored.size() / 2 + 4):
		trials.append(s)
	print("TREETEST obstacles=", obs.size(), " trials=", trials.size(), " tightest gaps=", scored.slice(0, 5).map(func(x): return snappedf(x[0], 0.01)))
func _setup(i: int) -> void:
	var r = get_parent()
	var P = r.player
	var tr = trials[i]
	var o: Vector3 = tr[1]
	var c := Vector2(o.x, o.y)
	var w = r.world
	var k: int = tr[2]
	# come at it from the road side, angled a little along the track
	var nrm: Vector2 = Vector2(-w.T[k].y, w.T[k].x) * tr[3]
	var dir: Vector2 = (-nrm + w.T[k] * (0.6 if i % 2 == 0 else -0.6)).normalized()
	var p0: Vector2 = c - dir * (o.z + 3.0)
	P.pos = p0
	P.a = atan2(dir.y, dir.x)
	P.speed = 6.0 if i % 3 != 0 else 14.0
	P.seg = k
	P.nr = w.nearest_local(p0, k, 30)
	P.z = w.ground(p0, P.nr).x
	P.ko = 0.0
	P.spin = 0.0
	P.stun = 0.0
	start = p0
	hist = []
	t = 0.0
func _process(dt: float) -> void:
	var r = get_parent()
	if r.state != "race":
		return
	if trials.is_empty():
		_pick()
		cur = 0
		_setup(0)
		Input.action_press("accelerate")
		return
	var P = r.player
	t += dt
	hist.append(P.pos)
	if t > 4.0:
		# stuck = barely moved over the last 2 s
		var n: int = hist.size()
		var moved: float = (hist[n - 1] - hist[int(n / 2)]).length()
		var ok := moved > 2.0
		results.append(ok)
		if not ok:
			stuck += 1
			var w2 = r.world
			var nn: Vector3 = w2.nearest_global(P.pos, 40.0)
			var near := []
			for o in w2.obstacles_near(P.pos):
				var dd: float = Vector2(o.x, o.y).distance_to(P.pos) - o.z
				if dd < 2.5:
					near.append([snappedf(dd, 0.01), snappedf(o.z, 0.01)])
			print("TREETEST   lat=", snappedf(nn.y, 0.01), " klim=", snappedf(w2.klim_at(int(nn.x), nn.y), 0.01), " open=", w2.is_open(int(nn.x), nn.y), " near(dist,r)=", near, " a=", snappedf(P.a, 0.01), " ground=", snappedf(P.z, 0.01))
			print("TREETEST   ob_stuck=", P.ob_stuck, " thr=", P.last_thr, " on_ground=", P.on_ground, " p_start=", P.p_start, " pos=", P.pos, " nudge=", P.nudge, " z=", P.z, " gnd_here=", w2.ground(P.pos, P.nr).x, " toward_road_gnd=", w2.ground(P.pos + (w2.P[int(P.nr.x)] - P.pos).normalized() * 0.6, P.nr).x, " nr=", P.nr)
			print("TREETEST stuck at trial ", cur, " gap=", snappedf(trials[cur][0], 0.01), " pos=", P.pos, " speed=", P.speed)
		cur += 1
		if cur >= trials.size():
			print("TREETEST done: ", results.size() - stuck, "/", results.size(), " escaped")
			get_tree().quit()
			return
		_setup(cur)
