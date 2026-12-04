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
			if w.xw[k] > 0.5:
				wd += 1
			mx = maxf(mx, w.xw[k])
		print("   wide road: %d%% of the lap, up to +%.1f m each side; %d dash panels (%d uphill)" % [100 * wd / w.N, mx, w.pads.size(), w.uphill_pads])
		w.queue_free()
	quit()
