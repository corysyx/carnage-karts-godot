extends Node
## Debug: godot --path . -- --conceptfx=/tmp/dir --autotest   (kart effects, one shot each)
var dir := ""
var t := 0.0
var step := 0
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--conceptfx="):
			dir = a.substr(12)
	var r = get_parent()
	r.load_map(0)
	r.begin_mode("tt")
	process_priority = 100
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
	print("CONCEPT shot ", n)
func _next() -> void:
	step += 1; t = 0
func _process(dt: float) -> void:
	var r = get_parent()
	var P = r.player
	var w = r.world
	if r.state != "race":
		return
	t += dt
	r.hud.visible = false
	match step:
		0:
			if r.race_time > 3.0:
				_next()
		1:
			P.boost = 1.6
			P.boost_col = Color("ff9a3c")
			if t > 1.0:
				_shot("fx_boost"); _next()
		2:
			# wait for a real drift that has charged to the first spark colour
			if t > 0.5:
				burst = 0; _next()
		3:
			if true:
				_next()
		4:
			for k in range(P.seg + 20, P.seg + w.N):
				var kk: int = k % w.N
				for side in 2:
					if w.fence_w[kk * 2 + side] > WorldGen.FENCE + 4.0 and w.open_side[kk * 2 + side] == 0:
						var sd := 1.0 if side == 1 else -1.0
						var nrm: Vector2 = Vector2(-w.T[kk].y, w.T[kk].x) * sd
						P.pos = w.P[kk] + nrm * (WorldGen.HALF + w.xw[kk] + 2.2)
						P.a = atan2(w.T[kk].y, w.T[kk].x)
						P.seg = kk
						P.nr = w.nearest_local(P.pos, kk, 30)
						P.z = w.ground(P.pos, P.nr).x
						P.speed = 15.0
						r.cam_a = P.a
						burst = 0; _next()
						return
			_next()
		5:
			P.speed = maxf(P.speed, 13.0)
			P.boost = 0.0
			if _burst("dust", 0.15, 4):
				_next()
		6:
			for k in range(P.seg + 30, P.seg + w.N):
				var kk: int = k % w.N
				if w.fence_w[kk * 2] <= WorldGen.FENCE + 0.5 and w.fence_w[kk * 2 + 1] <= WorldGen.FENCE + 0.5 and w.open_side[kk * 2 + 1] == 0:
					P.pos = w.P[kk]
					P.a = atan2(w.T[kk].y, w.T[kk].x) + 1.4
					P.seg = kk
					P.nr = w.nearest_local(P.pos, kk, 30)
					P.z = w.ground(P.pos, P.nr).x
					P.speed = 20.0
					r.cam_a = atan2(w.T[kk].y, w.T[kk].x)
					break
			burst = 0; _next()
		7:
			P.boost = 0.0
			if true:
				_next()
		8:
			if t > 2.5:
				P.swarm = r.SWARM_TIME + r.SWARM_TRAVEL
				P.swarm_t = 0.0
				var f: Vector2 = P.forward()
				P.swarm_from = Vector3(P.pos.x - f.x * 3.0 - f.y * 6.0, P.z + 2.0, P.pos.y - f.y * 3.0 + f.x * 6.0)
				print("CONCEPT bees start")
				burst = 0; _next()
		9:
			if _burst("bees", 0.1, 8):
				print("CONCEPT swarm_t=", P.swarm_t, " swarm=", P.swarm)
				_next()
		10:
			if t > 0.8:
				_shot("fx_bees"); get_tree().quit()

var burst := 0
func _burst(name: String, gap: float, n: int) -> bool:
	if t >= burst * gap:
		_shot("b_%s_%d" % [name, burst])
		burst += 1
	return burst >= n
