extends SceneTree
## Renders a top-down view of a track: godot --path . -s tools/aerial.gd -- --map=3 --out=/tmp/a.png
func _init() -> void:
	var mi := 3
	var out := "/tmp/aerial.png"
	var low := -1.0
	var at := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="): mi = int(a.substr(6))
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--low="): low = float(a.substr(6))
		if a.begins_with("--at="): at = int(a.substr(5))
	var holder := Node3D.new()
	root.add_child(holder)
	Env.setup(holder)
	var w := WorldGen.new()
	holder.add_child(w)
	w.build(Tracks.THEMES[mi])
	Env.apply_theme(Tracks.THEMES[mi])
	Env.env.fog_enabled = false
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = w.map_half * 2.0 + 20.0
	cam.far = 1000.0
	holder.add_child(cam)
	await process_frame
	if low > 0.0:
		# low camera just behind the start line, a little to one side
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 60.0
		var base := at if at >= 0 else 0
		if at == -2:
			# the widest run-off on the track
			var best := 0.0
			for k in w.N:
				for sd in 2:
					if w.fence_w[k * 2 + sd] > best:
						best = w.fence_w[k * 2 + sd]
						base = k
		var side_off := 3.0
		var look_side := 5.0
		var back := 16
		if at == -3:
			# the middle of the widest stretch of road
			var bx := 0.0
			for k in w.N:
				if w.xw[k] > bx:
					bx = w.xw[k]
					base = k
			side_off = 0.0; look_side = 0.0; back = 30
		if at == -4 and w.pads.size() > 0:
			# the last uphill dash panel, seen from down the hill
			base = int(w.pads[w.pads.size() - 1].x)
			side_off = 0.0; look_side = 0.0; back = 22
		if at == -5:
			# the most steeply banked corner, seen on the way in
			var bb := 0.0
			for k in w.N:
				if absf(w.bank[k]) > bb:
					bb = absf(w.bank[k])
					base = k
			side_off = 0.0; look_side = 0.0; back = 34
		if at == -6:
			# a corner sign standing on a wide run-off verge
			for k in range(0, w.N, 12):
				var tk: float = w.T[(k - 10 + w.N) % w.N].angle_to(w.T[(k + 10) % w.N])
				if absf(tk) > 0.3:
					var sd := -signf(tk)
					if w.fence_w[k * 2 + (1 if sd > 0.0 else 0)] > WorldGen.FENCE + 0.5:
						base = k
						break
			side_off = 0.0; look_side = 0.0; back = 22
		var k0 := (base - back + w.N) % w.N
		var n0 := Vector2(-w.T[k0].y, w.T[k0].x)
		var p0 := w.P[k0] + n0 * side_off
		var k1 := (base + 10) % w.N
		cam.look_at_from_position(Vector3(p0.x, w.TH[k0] + low, p0.y), Vector3(w.P[k1].x, w.TH[k1], w.P[k1].y) + Vector3(n0.x, 0, n0.y) * look_side, Vector3.UP)
	else:
		cam.look_at_from_position(Vector3(0, 300, 0), Vector3.ZERO, Vector3(0, 0, -1))
	cam.make_current()
	for _i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	quit()
