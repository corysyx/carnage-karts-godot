extends Node
## Debug: godot --path . -- --fxtest=/tmp/dir   (line up every item, then fire the effects)
var dir := ""
var t := 0.0
var step := 0
var spots := []
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fxtest="):
			dir = a.substr(9)
	var r = get_parent()
	r.load_map(0)
	r.begin_mode("tt")
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
func _process(dt: float) -> void:
	var r = get_parent()
	var P = r.player
	t += dt
	match step:
		0:
			if r.state == "race" and r.race_time > 1.2:
				var f: Vector2 = P.forward()
				var side := Vector2(-f.y, f.x)
				var i := 0
				for it in ["rocket", "saw", "mine", "slime", "fakebox"]:
					var q: Vector2 = P.pos + f * 4.6 + side * (float(i) - 2.0) * 1.55
					var a: float = P.a + PI * 0.75
					r._spawn_proj(it, q, P.z + (0.9 if it == "rocket" else (0.55 if it == "saw" else 0.0)), a, 0.0, P, 60.0, {"pid": 900 + i})
					spots.append(Vector3(q.x, P.z + 0.8, q.y))
					i += 1
				step = 1; t = 0
		1:
			if t > 0.5:
				_shot("items"); step = 2; t = 0
				r.gore.explosion(spots[0])
				r.gore.impact(spots[1], Color("ff5a6a"), 4.0); r.gore.ring(spots[1] - Vector3(0, 0.7, 0), Color.WHITE, 4.5)
				r.gore.goo(spots[3])
				r.gore.zap(spots[4], Color("7fd6ff"), 4.5); r.gore.zap(spots[4], Color("fff36e"), 3.0)
				r.gore.pop(spots[2] + Vector3(0, 1.5, 0), Color("ffe36e"))
		2:
			if t > 0.07:
				print("FXTEST particles=", r.gore.count, " sprites=", r.gore.fx.size(), " vis=", r.gore.mm_fx[0].visible_instance_count, " puffs=", r.gore.mm_puff.visible_instance_count)
				_shot("fx_a"); step = 3
		3:
			if t > 0.22:
				_shot("fx_b"); step = 4
		4:
			if t > 0.5:
				_shot("fx_c"); step = 5; t = 0
		5, 6, 7, 8:
			var pairs := [["rocket", "saw"], ["mine", "slime"], ["boost", "shield"], ["fakebox", "beehive"]]
			P.roulette = 0.0
			P.items = pairs[step - 5]
			if t > 0.25:
				_shot("icons%d" % (step - 5)); step += 1; t = 0
		9:
			get_tree().quit()
