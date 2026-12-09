extends SceneTree
func _init() -> void:
	for i in Tracks.THEMES.size():
		var t0 := Time.get_ticks_msec()
		var w := WorldGen.new()
		root.add_child(w)
		w.build(Tracks.THEMES[i])
		var mn := INF
		var mxr := 0.0
		print("%s: %d ms, lap %.0f m, ext %.0fx%.0f, road h %.1f..%.1f" % [Tracks.THEMES[i].name, Time.get_ticks_msec() - t0, w.N * 0.5, w.ext_x, w.ext_z, Array(w.TH).min(), Array(w.TH).max()])
		var wide := 0
		var any_side := 0
		for k in w.N:
			var a2: bool = w.fence_w[k * 2] > WorldGen.FENCE + 0.5
			var b2: bool = w.fence_w[k * 2 + 1] > WorldGen.FENCE + 0.5
			wide += int(a2) + int(b2)
			any_side += int(a2 or b2)
		var obs := 0
		for key in w.obstacles:
			obs += w.obstacles[key].size()
		print("   run-off: %d%% of fence length, %d%% of the lap has one side open; %d rocks, %d solid obstacles" % [100 * wide / (2 * w.N), 100 * any_side / w.N, w.runoff_rocks.size(), obs])
		var wd := 0
		var mx := 0.0
		for k in w.N:
			if w.xw[k] > WorldGen.BASE_XW + 0.5:
				wd += 1
			mx = maxf(mx, w.xw[k])
		# roads overlapping: a point on this road edge that is on another stretch's asphalt
		var overlap := 0
		for k in range(0, w.N, 4):
			var nrm := Vector2(-w.T[k].y, w.T[k].x)
			for sd: float in [-1.0, 1.0]:
				var q: Vector2 = w.P[k] + nrm * sd * (WorldGen.HALF + w.xw[k])
				var ng: Vector3 = w.nearest_global(q, 20.0)
				if ng.x >= 0:
					var gap := absi(int(ng.x) - k)
					if mini(gap, w.N - gap) > 30 and w.lat_n(int(ng.x), ng.y) < WorldGen.HALF:
						overlap += 1
		var mb := 0.0
		for k in w.N:
			mb = maxf(mb, absf(w.bank[k]))
		print("   banked corners: %d (max %.0f deg); road edges overlapping another stretch: %d" % [w.banked_corners, rad_to_deg(atan(mb)), overlap])
		# closest approach between two different stretches of track, measured edge to edge
		var edge_gap := INF
		var at := -1
		for k in range(0, w.N, 3):
			var ng2: Vector3 = w.nearest_other(w.P[k], k, 60.0)
			if ng2.x >= 0:
				var g: float = w.P[k].distance_to(w.P[int(ng2.x)]) - (WorldGen.HALF + w.xw[k]) - (WorldGen.HALF + w.xw[int(ng2.x)])
				if g < edge_gap:
					edge_gap = g
					at = k
		print("   tightest corner radius %.1f m; closest two stretches of road come edge to edge: %.1f m (sample %d)" % [w._min_radius(w.P), edge_gap, at])
		print("   wide road: %d%% of the lap, up to +%.1f m each side; %d dash panels (%d uphill)" % [100 * wd / w.N, mx, w.pads.size(), w.uphill_pads])
		w.queue_free()
	quit()
