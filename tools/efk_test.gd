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
	var batches := [["user"], ["user"]]
	if step >= batches.size() * 3:
		get_tree().quit()
		return
	var b: int = step / 3
	var ph: int = step % 3
	if ph == 0:
		var f: Vector2 = P.forward()
		var side := Vector2(-f.y, f.x)
		for i in 1:
			var e = ClassDB.instantiate("EffekseerEmitter3D")
			e.effect = load("res://efk/CarnageFX/explosion.efkefc")
			r.add_child(e)
			var q: Vector2 = P.pos + f * 9.0
			e.global_position = Vector3(q.x, P.z + 1.2, q.y)
			e.scale = Vector3.ONE * (1.0 if b == 0 else 0.4)
			e.play()
		step += 1; t = 0
	elif t > [0.0, 0.12, 0.45][ph]:
		_shot("b%d_%d" % [b, ph])
		step += 1
		if ph == 2:
			t = -1.6
