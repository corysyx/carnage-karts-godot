extends Node
## Debug: godot --path . -- --loadtest=/tmp/dir   (captures the loading screen and the first countdown frame)
var dir := ""
var step := 0
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--loadtest="):
			dir = a.substr(11)
	var r = get_parent()
	r.load_map(1)
	r.begin_mode("quick")
	process_priority = 100
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
func _process(_dt: float) -> void:
	var r = get_parent()
	if step == 0 and r.state == "loading" and r.load_f == 9:
		_shot("loading"); step = 1
	elif step == 1 and r.state == "countdown":
		print("LOADTEST frames=", r.load_f, " time=", snappedf(r.load_t, 0.01), " particles=", r.gore.count, " projectiles=", r.projectiles.size(), " shield=", r.player.shield, " boost=", r.player.boost)
		step = 2
	elif step == 2 and r.cd < 3.6:
		_shot("countdown"); get_tree().quit()
