extends Node
## Debug: godot --path . -- --concept=/tmp/dir   (kart line-up, front and back)
var dir := ""
var t := 0.0
var step := 0
var base := Vector2.ZERO
var f := Vector2.ZERO
var gz := 0.0
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--concept="):
			dir = a.substr(10)
	var r = get_parent()
	r.load_map(0)
	r.begin_mode("quick")
	process_priority = 100
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
func _line(face: float, gap: float, per_row: int) -> void:
	var r = get_parent()
	var side := Vector2(-f.y, f.x)
	var ks: Array = r.racers.duplicate()
	ks.sort_custom(func(x, y): return String(x.sp.id) < String(y.sp.id))
	for i in ks.size():
		var k = ks[i]
		var row := i / per_row
		var col := i % per_row
		k.pos = base + side * (float(col) - (per_row - 1) * 0.5) * gap + f * row * 2.6
		k.a = atan2(f.y, f.x) + face
		k.z = gz
		k.sync_visual(0.016)
func _cam(off: Vector3, look: Vector3, fov: float) -> void:
	var r = get_parent()
	var side := Vector2(-f.y, f.x)
	var o := Vector3(base.x, gz, base.y)
	var F := Vector3(f.x, 0, f.y)
	var S := Vector3(side.x, 0, side.y)
	r.cam.global_position = o + S * off.x + Vector3.UP * off.y + F * off.z
	r.cam.look_at(o + S * look.x + Vector3.UP * look.y + F * look.z)
	r.cam.fov = fov
	r.hud.visible = false
func _process(dt: float) -> void:
	var r = get_parent()
	var P = r.player
	if r.state != "countdown":
		return
	if step == 0:
		f = P.forward()
		base = P.pos + f * 12.0
		gz = P.z
		step = 1
	r.cd = 2.5
	t += dt
	var shots := [["karts_front_a", PI * 0.78, 0], ["karts_front_b", PI * 0.78, 1], ["karts_back_a", -0.6, 0], ["karts_back_b", -0.6, 1]]
	var idx := step - 1
	if idx >= shots.size():
		get_tree().quit()
		return
	_line(shots[idx][1], 2.9, 3)
	# hide one row so each picture shows three karts large
	var ks: Array = r.racers.duplicate()
	ks.sort_custom(func(x, y): return String(x.sp.id) < String(y.sp.id))
	for i in ks.size():
		ks[i].visible = (i / 3) == shots[idx][2]
		ks[i].blob.visible = ks[i].visible
	var rowz: float = shots[idx][2] * 2.6
	if shots[idx][1] > 1.0:
		_cam(Vector3(0.3, 1.7, rowz - 6.6), Vector3(0, 0.6, rowz), 46.0)
	else:
		_cam(Vector3(0.3, 1.9, rowz - 6.6), Vector3(0, 0.6, rowz), 46.0)
	if t > 0.4:
		_shot(shots[idx][0]); step += 1; t = 0
