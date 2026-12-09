extends SceneTree
## How far the terrain mesh rises above the road surface anywhere on the asphalt.
func _init() -> void:
	for th in Tracks.THEMES:
		var w := WorldGen.new()
		root.add_child(w)
		w.build(th)
		var worst := 0.0
		var count := 0
		var total := 0
		for k in range(0, w.N, 2):
			var nrm := Vector2(-w.T[k].y, w.T[k].x)
			var half: float = WorldGen.HALF + w.xw[k] - 0.2
			var lat := -half
			while lat <= half:
				var q: Vector2 = w.P[k] + nrm * lat
				var fx: float = (q.x + w.ext_x) / w.grid
				var fz: float = (q.y + w.ext_z) / w.grid
				var ix := int(fx)
				var iz := int(fz)
				if ix >= 0 and iz >= 0 and ix < w.gnx - 1 and iz < w.gn - 1:
					var tx := fx - ix
					var tz := fz - iz
					var h00: float = w.hgrid[iz * w.gnx + ix]
					var h10: float = w.hgrid[iz * w.gnx + ix + 1]
					var h01: float = w.hgrid[(iz + 1) * w.gnx + ix]
					var h11: float = w.hgrid[(iz + 1) * w.gnx + ix + 1]
					var h: float = lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)
					var d: float = h - w.road_y(k, lat)
					total += 1
					if d > 0.0:
						count += 1
						worst = maxf(worst, d)
				lat += 0.6
		print("POKE %s: %d of %d road points have ground above them, worst %.2f m" % [th.name, count, total, worst])
		w.queue_free()
	quit()
