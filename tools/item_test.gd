extends Node
## Debug: godot --path . -- --itemtest=/tmp/dir
## Checks item odds for 1st place, the carrot lock-on reticle, a Zap Box stun and the incoming warning.
var dir := ""
var t := 0.0
var step := 0
var stun_seen := 0.0
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--itemtest="):
			dir = a.substr(11)
	var r = get_parent()
	var c := {}
	for i in 3000:
		var it: String = r.roll_item(0)
		c[it] = c.get(it, 0) + 1
	print("ITEMTEST rank0 odds ", c)
	var c5 := {}
	for i in 3000:
		var it: String = r.roll_item(5)
		c5[it] = c5.get(it, 0) + 1
	print("ITEMTEST rank5 odds ", c5)
	var c1 := {}
	for i in 3000:
		var it: String = r.roll_item(1)
		c1[it] = c1.get(it, 0) + 1
	print("ITEMTEST rank1 odds ", c1)
	r.load_map(0)
	r.begin_mode("quick")
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
func _process(dt: float) -> void:
	var r = get_parent()
	var P = r.player
	t += dt
	if P and P.stun > stun_seen:
		stun_seen = P.stun
	match step:
		0:
			if r.state == "race" and r.race_time > 4.0:
				P.items = ["rocket", null]
				step = 1; t = 0
		1:
			if t > 0.6:
				_shot("reticle")
				print("ITEMTEST lock target=", r.hud.lock_target.sp.name if r.hud.lock_target else "none")
				P.items = [null, null]
				# drop a Zap Box (owned by an AI) right in front of the player
				var ai = r.racers.filter(func(o): return not o.is_player)[0]
				var f: Vector2 = P.forward()
				P.shield = 0.0
				P.items = [null, null]
				r._spawn_proj("fakebox", P.pos + f * 2.5, P.z, 0.0, 0.0, ai, 45.0, {"pid": 777})
				step = 2; t = 0
		2:
			if P.stun > 0.0:
				step = 3; t = 0
			elif t > 4.0:
				print("ITEMTEST zap box never hit"); step = 3; t = 0
		3:
			if t > 0.15 and step == 3:
				_shot("zapped"); step = 31
		31:
			if t > 1.2:
				_shot("zapped2"); step = 32
		32:
			if t > 2.4:
				_shot("zapped3"); step = 4
		4:
			if t > 3.3:
				print("ITEMTEST max stun=", snappedf(stun_seen, 0.01), " stun now=", P.stun, " speed=", snappedf(P.speed, 0.1))
				# an AI behind fires a carrot at the player
				var behind = r.order.filter(func(o): return o.rank > P.rank)
				var shooter = behind[0] if behind.size() > 0 else r.racers.filter(func(o): return not o.is_player)[0]
				var N: int = r.world.P.size()
				var bs: int = (P.seg - 40 + N) % N
				var tg: Vector2 = r.world.T[bs]
				r._spawn_proj("rocket", r.world.P[bs], r.world.TH[bs] + 0.75, atan2(tg.y, tg.x), P.speed + 4.0, shooter, 7.0, {"target": P, "dir": 1, "seg": bs, "pid": 778})
				step = 5; t = 0
		5:
			if t > 0.5:
				var inc: int = r.projectiles.filter(func(p): return p.type == "rocket" and p.target == P).size()
				print("ITEMTEST rockets chasing player=", inc)
				_shot("incoming"); step = 6; t = 0
		6:
			if t > 1.0:
				var N: int = r.world.P.size()
				var s2: int = (P.seg + 10) % N
				r._spawn_proj("fakebox", r.world.P[s2], r.world.TH[s2], 0.0, 0.0, P, 45.0, {"pid": 779})
				step = 7; t = 0
		7:
			if t > 0.35:
				for p in r.projectiles:
					if p.type == "fakebox":
						var n: Node3D = p.node
						print("ITEMTEST fb life=", p.life, " pos=", n.global_position, " inside=", n.is_inside_tree(), " vis=", n.is_visible_in_tree(), " player=", Vector3(P.pos.x, P.z, P.pos.y))
				_shot("fakebox_road")
				get_tree().quit()
