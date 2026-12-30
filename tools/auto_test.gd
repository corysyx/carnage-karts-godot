extends SceneTree
## Checks the Auto resolution against pretend devices: godot --headless --path . -s tools/auto_test.gd
func _init() -> void:
	var r: Node = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(r)
	for _i in 3: await process_frame
	var v: View3D = r.view
	v.set_process(false)
	v.mode = View3D.Mode.AUTO
	# [name, frame cost that never changes (ms), cost of the full-size picture (ms), screen ms]
	for d in [["fast pc", 4.0, 2.0, 6.06], ["steady 60", 6.0, 5.0, 16.67], ["phone, too many pixels", 7.0, 18.0, 16.67], ["phone, just over", 9.0, 9.0, 16.67], ["slow processor", 24.0, 2.0, 16.67], ["borderline, noisy", 8.0, 9.4, 16.67]]:
		v.step = 0; v.changes = 0; v.gave_up = false; v.avg = 1.0 / 60; v.reset_auto()
		seed(3)
		var log := ""
		var t := 0.0
		var good := 0; var all := 0
		while t < 180.0:
			var was := v.step
			var s: float = View3D.AUTO_STEPS[v.step]
			var cost: float = d[1] + d[2] * s * s + (randf_range(-1.5, 1.5) if "noisy" in d[0] else 0.0)
			var ms: float = ceilf(cost / d[3]) * d[3]
			t += ms / 1000.0
			v.auto_tick(ms / 1000.0)
			if t > 20.0:
				all += 1
				if ms < 17.0: good += 1
			if v.step != was: log += " %.0fs->%.2f" % [t, View3D.AUTO_STEPS[v.step]]
		print("AUTO %-24s changes=%d end=%.2f 60fps after 20s: %d%% |%s" % [d[0], v.changes, View3D.AUTO_STEPS[v.step], 100 * good / all, log])
	quit()
