extends SceneTree
func _init() -> void:
	var w := WorldGen.new()
	root.add_child(w)
	w.build(Tracks.THEMES[2])
	var worst := 0.0
	var worst_lo := 0.0
	for x: Transform3D in w.ice_cracks:
		for lx: float in [-0.5, 0.0, 0.5]:
			var p := x * Vector3(lx, 0, 0)
			var q := Vector2(p.x, p.z)
			var ng := w.nearest_global(q, 12.0)
			var d: float = p.y - w.ground(q, ng).x
			worst = maxf(worst, d)
			worst_lo = minf(worst_lo, d)
	print("CRACKS n=", w.ice_cracks.size(), " highest above road=", snappedf(worst, 0.001), " lowest=", snappedf(worst_lo, 0.001))
	quit()
