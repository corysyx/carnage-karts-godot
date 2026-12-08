extends Node
## Debug: godot --path . -- --conceptdrive=/tmp/dir   (presses the keys itself: drift, then into the wall)
var dir := ""
var t := 0.0
var step := 0
var n := 0
var bee := 0
var bt := 0.0
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--conceptdrive="):
			dir = a.substr(15)
	var r = get_parent()
	r.load_map(0)
	r.begin_mode("tt")
	process_priority = 100
func _shot(name: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])
func _process(dt: float) -> void:
	var r = get_parent()
	var P = r.player
	if r.state != "race":
		return
	t += dt
	r.hud.visible = false
	Input.action_press("accelerate")
	match step:
		0:
			if r.race_time > 1.6 and bee == 0:
				P.swarm = r.SWARM_TIME + r.SWARM_TRAVEL
				P.swarm_t = 0.0
				var f: Vector2 = P.forward()
				P.swarm_from = Vector3(P.pos.x - f.x * 5.0 - f.y * 5.0, P.z + 2.5, P.pos.y - f.y * 5.0 + f.x * 5.0)
				bee = 1; bt = 0.0
			# (the game clock runs slower than real time on this machine, so go by the swarm's own timer)
			var gone: float = r.SWARM_TIME + r.SWARM_TRAVEL - P.swarm
			if bee >= 1 and bee <= 4 and gone >= [0.0, 0.25, 0.4, 0.52, 2.0][bee]:
				_shot("d_bee_%d" % bee); bee += 1
			if r.race_time > 6.5 and bee >= 5:
				Input.action_press("steer_left"); Input.action_press("drift"); step = 1; t = 0; n = 0
		1:
			if t >= n * 0.3:
				_shot("d_drift_%d" % n); n += 1
				print("DRIVE drift dir=", P.drift_dir, " tier=", P.drift_tier)
			if n >= 8:
				Input.action_release("drift"); step = 2; t = 0
		2:
			if t > 0.25:
				print("DRIVE skids=", r.gore.skid_n, " vis=", r.gore.mm_skid.visible_instance_count, " kart z=", P.z, " tilt=", P.tilt_n)
				# look back down the road from above to see the tyre lines
				var f: Vector2 = P.forward()
				r.cam.global_position = Vector3(P.pos.x + f.x * 3.0, P.z + 6.0, P.pos.y + f.y * 3.0)
				r.cam.look_at(Vector3(P.pos.x - f.x * 6.0, P.z, P.pos.y - f.y * 6.0))
				step = 21; t = 0
		21:
			var f2: Vector2 = P.forward()
			r.cam.global_position = Vector3(P.pos.x + f2.x * 3.0, P.z + 6.0, P.pos.y + f2.y * 3.0)
			r.cam.look_at(Vector3(P.pos.x - f2.x * 6.0, P.z, P.pos.y - f2.y * 6.0))
			if t > 0.1:
				_shot("d_lines"); step = 3; t = 0
		3:
			Input.action_release("steer_left")
			var w = r.world
			for k in range(P.seg + 30, P.seg + w.N):
				var kk: int = k % w.N
				if w.fence_w[kk * 2] <= WorldGen.FENCE + 0.5 and w.fence_w[kk * 2 + 1] <= WorldGen.FENCE + 0.5 and w.open_side[kk * 2 + 1] == 0:
					P.pos = w.P[kk]
					P.a = atan2(w.T[kk].y, w.T[kk].x) + 1.35
					P.seg = kk
					P.nr = w.nearest_local(P.pos, kk, 30)
					P.z = w.ground(P.pos, P.nr).x
					P.speed = 20.0
					P.drift_dir = 0
					r.cam_a = atan2(w.T[kk].y, w.T[kk].x) + 0.7
					break
			step = 4; t = 0
		4:
			if (t > 0.1 and r.gore.fx.size() > 0) or t > 3.0:
				step = 5; t = 0; n = 0
		5:
			_shot("d_crash_%d" % n); n += 1
			if n >= 4:
				get_tree().quit()
