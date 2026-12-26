extends SceneTree
## Drives a kart-height camera round a track and reports how much is drawn per frame:
## godot --path . -s tools/draw_count.gd -- --map=0 [--shots=/tmp/dir]   (writes a PNG at each stop)
func _init() -> void:
	var mi := 0
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="): mi = int(a.substr(6))
		if a.begins_with("--shots="): dir = a.substr(8)
		if a.begins_with("--chunk="): WorldGen.CHUNK = float(a.substr(8))
	var holder := Node3D.new()
	root.add_child(holder)
	Env.setup(holder)
	var w := WorldGen.new()
	holder.add_child(w)
	var t0 := Time.get_ticks_msec()
	w.build(Tracks.THEMES[mi])
	var ms := Time.get_ticks_msec() - t0
	Env.apply_theme(Tracks.THEMES[mi])
	var cam := Camera3D.new()
	cam.fov = 72.0
	cam.far = 600.0
	holder.add_child(cam)
	cam.make_current()
	var tris := PackedInt32Array()
	var draws := PackedInt32Array()
	var stops := 24
	for s in stops:
		var k: int = s * w.N / stops
		var f: Vector2 = w.T[k]
		var p := Vector3(w.P[k].x, w.TH[k] + 2.6, w.P[k].y)
		var k2: int = (k + 24) % w.N
		cam.look_at_from_position(p - Vector3(f.x, 0, f.y) * 5.0, Vector3(w.P[k2].x, w.TH[k2] + 0.8, w.P[k2].y), Vector3.UP)
		for _i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		tris.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		if dir != "":
			root.get_viewport().get_texture().get_image().save_png("%s/m%d_%02d.png" % [dir, mi, s])
	var st := 0
	var sd := 0
	var mt := 0
	var md := 0
	for s in stops:
		st += tris[s]; sd += draws[s]
		mt = maxi(mt, tris[s]); md = maxi(md, draws[s])
	print("DRAW map=%d %s build=%dms size=%.0fx%.0f lap=%.0f nodes=%d | triangles avg=%d max=%d | draws avg=%d max=%d" % [mi, Tracks.THEMES[mi].name, ms, w.ext_x * 2, w.ext_z * 2, w.N * WorldGen.SPACING, w.get_child_count(), st / stops, mt, sd / stops, md])
	quit()
