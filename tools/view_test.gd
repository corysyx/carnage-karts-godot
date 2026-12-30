extends SceneTree
## Pictures of the same frozen moment with each picture setting:
## xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 -s tools/view_test.gd -- --out=/tmp/dir
func _init() -> void:
	var out := "/tmp"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	seed(5)
	var r: Node = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(r)
	for _i in 5: await process_frame
	r.autotest = true
	r.map_idx = 1
	r.load_map(1)
	r.begin_mode("quick")
	while r.state != "race" or r.race_time < 6.0: await process_frame
	r.paused = true
	r.hud.set_crt(false)
	var v: View3D = r.view
	for c in [["high_smooth", 1, false, true, false], ["high_raw", 1, false, false, false], ["medium", 2, false, true, false], ["low", 3, false, true, false], ["pixel_med", 2, true, true, false], ["pixel_med_crt", 2, true, true, true], ["low_crt", 3, false, true, true]]:
		v.mode = c[1]; v.pixel = c[2]; v.smooth = c[3]; v.apply()
		r.hud.crt.visible = c[4]
		for _i in 4: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, c[0]])
		print("VIEW ", c[0], " 3D size ", v.vp.size)
	quit()
