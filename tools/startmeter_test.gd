extends Node
## Debug: godot --path . -- --smtest=/tmp/dir
## Starts a quick race with the phone start meter, taps it dead centre, checks the boost,
## then opens pause -> Settings -> Back and screenshots each step.
var dir := ""
var t := 0.0
var step := 0
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--smtest="):
			dir = a.substr(9)
	var r = get_parent()
	r.hud.touch_mode = true
	r.mode = "quick"
	r.begin_mode("quick")
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
func _process(dt: float) -> void:
	var r = get_parent()
	var h = r.hud
	t += dt
	match step:
		0:
			if r.state == "countdown" and r.cd < 2.2:
				_shot("meter_swing"); step = 1
		1:
			if r.state == "countdown" and absf(h.sm_pos - 0.5) < 0.03:
				h.start_meter_tap(); step = 2
		2:
			if r.state == "countdown" and t > 0:
				await get_tree().process_frame
				_shot("meter_tapped"); step = 3
		3:
			if r.state == "race":
				await get_tree().process_frame
				print("SMTEST tier=", h.sm_tier, " boost=", r.player.boost)
				_shot("go"); step = 4; t = 0
		4:
			if t > 1.0:
				r.toggle_pause(); step = 5; t = 0
		5:
			if t > 0.4:
				_shot("pause"); h._open_pause_settings(); step = 6; t = 0
		6:
			if t > 0.4:
				_shot("pause_settings"); h.go_back(); step = 7; t = 0
		7:
			if t > 0.4:
				_shot("pause_back")
				print("SMTEST pause_visible=", h.pause_panel.visible, " settings_visible=", h.screens["settings"].visible, " paused=", r.paused)
				get_tree().quit()
