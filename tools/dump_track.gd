extends SceneTree
## Debug: godot --headless -s tools/dump_track.gd -- <map index> <out.json>
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var w := WorldGen.new()
	root.add_child(w)
	var th: Dictionary = Tracks.THEMES[int(a[0])]
	w.theme = th
	w.lay = th.get("layout", {})
	w._setup_noise(th)
	w._gen_track()
	var pts := []
	for k in w.N:
		pts.append([w.P[k].x, w.P[k].y])
	var f := FileAccess.open(a[1], FileAccess.WRITE)
	f.store_string(JSON.stringify({"pts": pts, "scale": w.lay_s, "cx": w.lay_c.x, "cy": w.lay_c.y}))
	f.close()
	quit()
