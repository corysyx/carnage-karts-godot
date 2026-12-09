extends Node
## Debug: godot --path . -- --efktest=/tmp/dir   (plays Effekseer sample effects in front of the kart)
var dir := ""
var t := 0.0
var step := 0
var names := ["ef_fire01", "ef_fire02", "ef_fire03", "ef_parts_hit01", "ef_parts_hit02", "ef_lightning01", "ef_wind01", "ef_ice01"]
var shot_i := 0
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--efktest="):
			dir = a.substr(10)
	var r = get_parent()
	r.load_map(0)
	r.begin_mode("tt")
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
func _process(dt: float) -> void:
	var r = get_parent()
	var P = r.player
	if r.state != "race":
		return
	t += dt
	r.hud.visible = false
	var batches := [["ef_fire01", "ef_fire02", "ef_fire03"], ["ef_parts_hit01", "ef_parts_hit02", "ef_lightning01"], ["ef_lightning02", "ef_lightning03", "ef_wind02"]]
	if step >= batches.size() * 3:
		get_tree().quit()
		return
	var b: int = step / 3
	var ph: int = step % 3
	if ph == 0:
		var f: Vector2 = P.forward()
		var side := Vector2(-f.y, f.x)
		for i in 3:
			var e = ClassDB.instantiate("EffekseerEmitter3D")
			e.effect = load("res://efk/fx/%s.efkefc" % batches[b][i])
			r.add_child(e)
			var q: Vector2 = P.pos + f * 9.0 + side * (float(i) - 1.0) * 5.0
			e.global_position = Vector3(q.x, P.z + 0.6, q.y)
			e.scale = Vector3.ONE * 0.4
			e.play()
		step += 1; t = 0
	elif t > [0.0, 0.3, 0.9][ph]:
		_shot("b%d_%d" % [b, ph])
		step += 1
		if ph == 2:
			t = -1.6
