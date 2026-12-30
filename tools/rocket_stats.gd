extends SceneTree
## Whole races with normal items: how rockets end. godot --headless --path . --fixed-fps 60 -s tools/rocket_stats.gd -- --diff=1
func _init() -> void:
	var d := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--diff="): d = int(a.substr(7))
	var r: Node = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(r)
	for _i in 3: await process_frame
	r.autotest = true
	r.difficulty = d
	var n := {"hovered": 0, "hit": 0, "countered": 0, "bubble": 0, "outran": 0, "other": 0}
	var times := []
	for m in 4:
		r.load_map(m); r.laps = 3; r.begin_mode("quick")
		var live := {}
		while r.state != "finished" and r.race_time < 260.0:
			await process_frame
			for p in r.projectiles:
				if p.type == "rocket" and p.get("mode", "chase") != "chase" and not live.has(p.pid):
					live[p.pid] = [p, p.target, p.target.kos, p.target.shield]
					n.hovered += 1
			for id in live.keys():
				var e: Array = live[id]
				if r.projectiles.has(e[0]):
					e[3] = maxf(e[1].shield, 0.0)
					continue
				var T: Kart = e[1]
				if T.kos > e[2]: n.hit += 1
				elif e[3] > 0.0 and T.shield <= 0.0: n.bubble += 1
				elif e[0].get("strike_t", 0.0) > r.ROCKET_FUEL: n.outran += 1
				elif e[0].hit and e[0].get("mode") == "hover" or e[0].get("strike_t", 9.0) < 0.4: n.countered += 1
				else: n.other += 1
				live.erase(id)
		times.append("%.0f" % r.race_time)
	print("RS difficulty ", r.DIFF_NAME[d], " 4 races ", n, " player finish times ", times)
	quit()
