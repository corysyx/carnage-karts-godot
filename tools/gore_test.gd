extends Node
## Debug: godot --path . -- --goretest=/tmp/dir [--gorelevel=1|2]
var dir := ""
var lvl := 1
var t := 0.0
var step := 0
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--goretest="):
			dir = a.substr(11)
		if a.begins_with("--gorelevel="):
			lvl = int(a.substr(12))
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
			if r.state == "race" and r.race_time > 1.0:
				r.gore.level = lvl
				var f: Vector2 = P.forward()
				var q: Vector2 = P.pos + f * 7.0
				r.gore.splat(Vector3(q.x, P.z + 0.8, q.y), P.sp, P.a + 0.6)
				step = 1; t = 0
		1:
			if t > 0.2:
				_shot("g_a"); step = 2
		2:
			if t > 0.6:
				_shot("g_b"); step = 3
		3:
			if t > 3.2:
				var g = r.gore
				var rest := 0
				var low := 0
				for b in g.bodies:
					var bp: Vector3 = b[0].global_position
					var nr: Vector3 = r.world.nearest_global(Vector2(bp.x, bp.z), 30.0)
					var gy: float = r.world.ground(Vector2(bp.x, bp.z), nr).x if nr.x >= 0 else r.world.terrain_h(bp.x, bp.z)
					if absf(bp.y - gy) < 0.9:
						rest += 1
					if bp.y < gy - 1.0:
						low += 1
				print("GORETEST jolt=", g.phys_on, " bodies=", g.bodies.size(), " resting on the ground=", rest, " fallen through=", low, " engine=", ProjectSettings.get_setting("physics/3d/physics_engine"))
				_shot("g_c"); step = 4
		4:
			# drive the kart through the pile
			P.pos += P.forward() * 9.0 * dt
			if t > 4.2:
				_shot("g_d"); get_tree().quit()
