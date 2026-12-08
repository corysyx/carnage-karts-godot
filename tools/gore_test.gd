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
				print("GORETEST particles=", r.gore.count, " decals=", r.gore.dec_n)
				var g = r.gore
				print("GORETEST bone faces=", g.mm_bone.mesh.get_faces().size() / 3, " lump faces=", g.mm_lump.mesh.get_faces().size() / 3, " vis bone=", g.mm_bone.visible_instance_count, " lump=", g.mm_lump.visible_instance_count, " lump aabb=", g.mm_lump.mesh.get_aabb())
				for i in g.count:
					if g.p_type[i] in [1, 9, 10]:
						var pp: Vector3 = g.p_pos[i]
						var nr: Vector3 = r.world.nearest_global(Vector2(pp.x, pp.z), 12.0)
						print("GORETEST  type=", g.p_type[i], " size=", snappedf(g.p_size[i], 0.01), " y-ground=", snappedf(pp.y - r.world.ground(Vector2(pp.x, pp.z), nr).x, 0.01), " life=", snappedf(g.p_life[i], 0.1))
				_shot("g_c"); get_tree().quit()
