extends Node
## Debug: godot --path . -- --beetest=/tmp/dir
var dir := ""
var t := 0.0
var step := 0
var v0 := 0.0
var vmin := 99.0
var shooter
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--beetest="):
			dir = a.substr(10)
	var r = get_parent()
	for rank in 6:
		var c := {}
		for i in 2000:
			var it: String = r.roll_item(rank)
			c[it] = c.get(it, 0) + 1
		print("BEETEST rank", rank, " beehive=", c.get("beehive", 0) / 20.0, "%")
	r.load_map(0)
	r.begin_mode("quick")
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
func _process(dt: float) -> void:
	var r = get_parent()
	var P = r.player
	t += dt
	match step:
		0:
			if r.state == "race" and r.race_time > 6.0:
				var last = r.order[r.order.size() - 1]
				shooter = last if last != P else r.order[r.order.size() - 2]
				v0 = P.speed
				P.shield = 0.0
				shooter.items = ["beehive", null]
				r.use_item(shooter, 0)
				var ahead := 0
				for o in r.racers:
					if o.swarm > 0.0:
						ahead += 1
				print("BEETEST shooter=", shooter.sp.name, " rank=", shooter.rank, " swarmed karts=", ahead, " player swarm=", P.swarm, " player rank=", P.rank)
				step = 1; t = 0
		1:
			if t > 0.3:
				_shot("bees_flying"); step = 2
		2:
			if t > 0.8:
				vmin = minf(vmin, P.speed)
			if P.swarm < 3.0 and P.swarm > 0.0 and step == 2:
				_shot("swarmed"); step = 3
		3:
			vmin = minf(vmin, P.speed)
			if t > 4.4:
				print("BEETEST speed before=", snappedf(v0, 0.1), " lowest while swarmed=", snappedf(vmin, 0.1), " swarm left=", P.swarm, " max=", snappedf(P.SPD if "SPD" in P else 0.0, 0.1))
				step = 4; t = 0
		4:
			if t > 1.5:
				print("BEETEST speed after=", snappedf(P.speed, 0.1))
				get_tree().quit()
