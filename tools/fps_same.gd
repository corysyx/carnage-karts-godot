extends SceneTree
## Drives the same scripted lap section at whatever --fixed-fps is given and prints where
## the kart ends up. Every frame rate must print the same line.
func _init() -> void:
	var r: Node = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(r)
	for _i in 3: await process_frame
	r.warmed = true
	r.load_map(2)
	r.begin_mode("tt")
	while r.state != "race": await process_frame
	r.player.boost = 0.0
	# the drive is a function of the race clock only, fed in step by step
	Input.action_press("accelerate")
	var out := []
	var next := 5.0
	while r.race_time < 20.0:
		r.touch_steer = 0.0
		await process_frame
		if r.race_time >= next:
			out.append("%.3f:(%.3f,%.3f,%.3f)v%.3f" % [r.race_time, r.player.pos.x, r.player.pos.y, r.player.z, r.player.speed])
			next += 5.0
	print("SAME real=%.2f " % (Time.get_ticks_msec() / 1000.0), " ".join(out))
	quit()
