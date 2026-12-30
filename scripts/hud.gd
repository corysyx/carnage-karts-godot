class_name Hud
extends Control
## Heads-up display, menus, results, pause, CRT overlay and touch controls.
## Layout uses "design units": the screen is 225 units tall (like the browser version).

var race: Node
var font: Font
var u := 1.0
var W := 400.0
var touch_mode := false
var joy_vy := 0.0
var screen_blood: Array[Dictionary] = []
var fingers := {}          # touch index -> role
var joy_origin := Vector2()
var joy_pos := Vector2()
var joy_active := false

var results: Control
var pause_panel: Control
var crt: ColorRect
var char_buttons: Array[Button] = []
var res_title: Label
var res_grid: GridContainer
var seg_buttons := {}

const YELLOW := Color("ffe36e")
const INKC := Color("2a1830")
const RANKCOL := [Color("ffe36e"), Color("e6e9ff"), Color("ffb27a"), Color.WHITE, Color.WHITE, Color.WHITE]

static func ordinal(n: int) -> String:
	var suf := "th"
	if n % 100 < 11 or n % 100 > 13:
		suf = {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
	return str(n) + suf

static func fmt(tm: float) -> String:
	if tm < 0.0:
		return "--:--.--"
	var m := int(tm / 60.0)
	var s := tm - m * 60.0
	return "%d:%05.2f" % [m, s]

func setup(r: Node) -> void:
	race = r
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = get_theme_default_font()
	touch_mode = DisplayServer.is_touchscreen_available()
	_build_crt()
	_build_menus()
	_build_results()
	_build_pause()
	set_crt(race.settings.get_value("video", "crt", true))

# ------------------------------------------------------------------ widgets
func _style(col: Color, radius := 14, border := Color(1, 1, 1, 0.25)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(3)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

## The highlight round whatever the joypad or keyboard has selected.
func _ring(radius := 999) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(radius)
	sb.border_color = YELLOW
	sb.set_border_width_all(5)
	sb.set_expand_margin_all(5)
	return sb

func _button(text: String, col := Color("ff4f8b"), size := 26) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", _style(col, 999, col.darkened(0.35)))
	b.add_theme_stylebox_override("hover", _style(col.lightened(0.1), 999, col.darkened(0.35)))
	b.add_theme_stylebox_override("pressed", _style(col.darkened(0.15), 999, col.darkened(0.35)))
	b.add_theme_stylebox_override("focus", _ring())
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_outline_color", INKC)
	b.add_theme_constant_override("outline_size", 6)
	return b

func _label(text: String, size: int, col := Color.WHITE, outline := 8) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", INKC)
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _overlay() -> Control:
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.05, 0.16, 0.55)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var sc := ScrollContainer.new()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	bg.add_child(sc)
	var cc := CenterContainer.new()
	cc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cc.custom_minimum_size = Vector2(0, 0)
	sc.add_child(cc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	cc.add_child(vb)
	bg.set_meta("vb", vb)
	bg.set_meta("cc", cc)
	return bg

func _seg(vb: VBoxContainer, title: String, opts: Array, cur: int, cb: Callable) -> void:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_BEGIN
	hb.add_theme_constant_override("separation", 6)
	var tl := _label(title, 20, Color.WHITE, 6)
	tl.custom_minimum_size = Vector2(150, 0)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(tl)
	var group: Array[Button] = []
	for i in opts.size():
		var b := _button(opts[i], Color("ff4f6e") if i == cur else Color(1, 1, 1, 0.14), 18)
		b.toggle_mode = false
		var idx := i
		b.pressed.connect(func():
			for j in group.size():
				var c := Color("ff4f6e") if j == idx else Color(1, 1, 1, 0.14)
				group[j].add_theme_stylebox_override("normal", _style(c, 999, c.darkened(0.3)))
				group[j].add_theme_stylebox_override("hover", _style(c.lightened(0.1), 999, c.darkened(0.3)))
			cb.call(idx))
		group.append(b)
		hb.add_child(b)
	vb.add_child(hb)

func _build_crt() -> void:
	crt = ColorRect.new()
	crt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float rows = 225.0;
void fragment() {
	vec2 uv = UV;
	float line = 0.5 + 0.5 * cos(uv.y * rows * 6.2831853);
	float scan = (1.0 - line) * 0.26;
	vec2 d = (uv - 0.5) * vec2(1.0, 1.15);
	float vig = smoothstep(0.42, 0.78, length(d));
	float roll = smoothstep(0.06, 0.0, abs(fract(uv.y - TIME * 0.12) - 0.5)) * 0.05;
	float mask = mod(floor(FRAGCOORD.x), 3.0);
	vec3 tint = mask < 1.0 ? vec3(1.0, 0.3, 0.3) : (mask < 2.0 ? vec3(0.3, 1.0, 0.4) : vec3(0.35, 0.45, 1.0));
	COLOR = vec4(mix(vec3(0.0), tint, 0.25), scan + vig * 0.6);
	COLOR.rgb += roll;
	COLOR.a = max(COLOR.a, roll);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	crt.material = m
	add_child(crt)

func set_crt(on: bool) -> void:
	crt.visible = on
	race.settings.set_value("video", "crt", on)
	race.settings.save("user://settings.cfg")

## Fullscreen: the browser's Fullscreen API on the web (Android, desktop),
## window fullscreen on desktop builds. iPhones don't allow it for web pages,
## so explain the Add to Home Screen route there.
func toggle_fullscreen() -> void:
	Sfx.play("pick", 0.5)
	if not OS.has_feature("web"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	var ok := str(JavaScriptBridge.eval("""(function(){
		var d=document, el=d.documentElement;
		var req=el.requestFullscreen||el.webkitRequestFullscreen;
		if(d.fullscreenElement||d.webkitFullscreenElement){(d.exitFullscreen||d.webkitExitFullscreen).call(d);return 'exit';}
		if(!req){return 'none';}
		var p=req.call(el,{navigationUI:'hide'});
		var lock=function(){try{screen.orientation.lock('landscape').catch(function(){});}catch(e){}};
		if(p&&p.then){p.then(lock).catch(function(){});}else{lock();}
		return 'ok';})()""", true))
	if ok == "none":
		race.msg("On iPhone: tap Share, then Add to Home Screen, and open the game from there for fullscreen.", Color("9fe3ff"), 6.0)
		if race.state == "menu":
			_flash_note("On iPhone: tap Share → Add to Home Screen, then open the game from your home screen to play fullscreen.")

var note_label: Label
func _flash_note(t: String) -> void:
	if note_label == null:
		note_label = _label("", 16, Color("ffd2a0"), 5)
		note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		note_label.custom_minimum_size = Vector2(620, 0)
		note_label.position = Vector2(W * 0.5 - 310, 470)
		add_child(note_label)
	note_label.text = t
	note_label.visible = true
	get_tree().create_timer(7.0).timeout.connect(func(): note_label.visible = false)

# ------------------------------------------------------------------ flow
func set_shadows(on: bool) -> void:
	Env.set_shadows(on)
	race.settings.set_value("video", "shadows", on)
	race.settings.save("user://settings.cfg")

# ------------------------------------------------------------------ screens
var screens := {}
var cur_screen := ""
var history: Array[String] = []
var char_name: Label
var char_next: Button
var letter_keys: Array[Button] = []
var char_blurb: Label
var char_stats: Control
var map_cards: Array[PanelContainer] = []
var map_title: Label
var map_start: Button
var map_note: Label
var previews: Array = []
var res_buttons: HBoxContainer

func _card_style(col: Color, sel: bool) -> StyleBoxFlat:
	var sb := _style(col, 18, YELLOW if sel else Color(1, 1, 1, 0.25))
	sb.set_border_width_all(5 if sel else 3)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

func _hbox(sep := 12) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", sep)
	return hb

func _back_button(vb: Container) -> void:
	var b := _button("Back", Color("6c5ce7"), 22)
	b.pressed.connect(go_back)
	var cc := CenterContainer.new()
	cc.add_child(b)
	vb.add_child(cc)

func show_screen(n: String, remember := true) -> void:
	if remember and cur_screen != "" and cur_screen != n:
		history.append(cur_screen)
	for k in screens:
		screens[k].visible = k == n
	cur_screen = n
	race.menu_view = "garage" if n == "character" else "orbit"
	if n == "map":
		_refresh_maps()
	if n == "character":
		_refresh_char()
	if n == "lobby":
		_refresh_lobby()
	if n == "mode" and mode_note:
		mode_note.text = race_summary()
	if n == "online" and name_edit:
		# the pad types into the name box until a name is set, then the code box
		var t: LineEdit = name_edit if name_edit.text == "" else code_edit
		t.grab_focus()
		pad_target = t
	if n == "help":
		_fill_help()
	if Pad.on:
		focus_first()

# ------------------------------------------------------------------ joypad menus
## Any menu, results or pause screen that takes button presses.
func menu_open() -> bool:
	if pause_panel.visible or results.visible:
		return true
	for k in screens:
		if screens[k].visible:
			return true
	return false

func _open_root() -> Control:
	if settings_from_pause:
		return screens["settings"]
	if pause_panel.visible:
		return pause_panel
	if results.visible:
		return results
	return screens.get(cur_screen)

## Puts the highlight on the most useful button of the open screen.
func focus_first() -> void:
	var root := _open_root()
	if root == null or not root.visible:
		return
	var want: Control = null
	if root == screens.get("character"):
		want = char_buttons[race.selected]
	elif root == screens.get("map"):
		want = map_start if race.mode == "gp" else map_cards[race.map_idx]
	elif root == screens.get("lobby") and lobby_start.is_visible_in_tree():
		want = lobby_start
	elif root.has_meta("first"):
		want = root.get_meta("first")
	if want == null or not want.is_visible_in_tree():
		want = _first_button(root)
	if want:
		want.grab_focus()

func _first_button(n: Node) -> Control:
	for c in n.get_children():
		if c is Button and c.is_visible_in_tree() and c.focus_mode == Control.FOCUS_ALL and not c.is_queued_for_deletion():
			return c
		var r := _first_button(c)
		if r:
			return r
	return null

func focus_letters() -> void:
	if letter_keys.size() > 10:
		letter_keys[10].grab_focus()

func pad_back() -> void:
	if settings_from_pause:
		go_back()
	elif pause_panel.visible:
		race.toggle_pause()
	elif not results.visible and cur_screen != "title" and cur_screen != "lobby":
		go_back()

## The player swapped between joypad, touch and keyboard.
func on_controls_changed() -> void:
	for k in letter_keys:
		k.focus_mode = Control.FOCUS_ALL if Pad.on else Control.FOCUS_NONE
	_fill_tip()
	if cur_screen == "help":
		help_page = -1
		_fill_help()

func release_touch() -> void:
	fingers.clear()
	joy_active = false
	joy_vy = 0.0
	race.touch_steer = 0.0
	race.touch_drift = false
	race.touch_brake = false
	race.touch_back = false

func pad_note(t: String) -> void:
	if race.state == "menu":
		_flash_note(t)
	else:
		race.msg(t, Color("9fe3ff"), 2.0)

func go_back() -> void:
	Sfx.play("get", 0.4)
	if settings_from_pause:
		_close_pause_settings()
		return
	if history.is_empty():
		show_screen("title", false)
	else:
		show_screen(history.pop_back(), false)

func _build_menus() -> void:
	for th in Tracks.THEMES:
		previews.append(WorldGen.preview(th))
	_build_title()
	_build_help()
	_build_race_setup()
	_build_modes()
	_build_character()
	_build_maps()
	_build_settings()
	_build_online()
	_build_lobby()
	show_screen("title", false)

func _build_title() -> void:
	var o := _overlay()
	screens["title"] = o
	var vb: VBoxContainer = o.get_meta("vb")
	var title := _label("Carnage Karts", 76, YELLOW, 20)
	title.add_theme_color_override("font_shadow_color", Color("e0306f"))
	title.add_theme_constant_override("shadow_offset_y", 6)
	vb.add_child(title)
	vb.add_child(_label("Six cute critters. Very messy finishes.", 20, Color.WHITE, 6))
	tip_label = _label("", 17, Color("ffd2a0"), 6)
	tip_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	tip_label.position += Vector2(14, -12)
	o.add_child(tip_label)
	_fill_tip()
	var fsb := _button("Fullscreen", Color("38b6a3"), 16)
	fsb.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	fsb.position += Vector2(-150, 12)
	fsb.pressed.connect(toggle_fullscreen)
	o.add_child(fsb)
	# build stamp, bottom-right: shows which update this device is running
	var ver := _label("update " + BuildInfo.STAMP + " UTC", 13, Color(1, 1, 1, 0.55), 4)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.position -= Vector2(12, 8)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	o.add_child(ver)
	vb.add_child(Control.new())
	for item in [["Play", Color("ff4f8b"), func(): show_screen("race_setup")], ["Play Online", Color("f5a623"), func(): show_screen("online")], ["Settings", Color("6c5ce7"), func(): show_screen("settings")]]:
		var b := _button(item[0], item[1], 32)
		b.custom_minimum_size = Vector2(320, 64)
		b.pressed.connect(item[2])
		if item[0] == "Play":
			o.set_meta("first", b)
		var cc := CenterContainer.new()
		cc.add_child(b)
		vb.add_child(cc)
	var hp := _button("How to Play", Color(1, 1, 1, 0.16), 20)
	hp.pressed.connect(func(): Sfx.play("get", 0.4); show_screen("help"))
	var hc := CenterContainer.new()
	hc.add_child(hp)
	vb.add_child(hc)

## Controls and tips, out of the way of the title screen.
func _build_help() -> void:
	var o := _overlay()
	screens["help"] = o
	var vb: VBoxContainer = o.get_meta("vb")
	vb.add_child(_label("How to Play", 44, YELLOW, 14))
	var tabs := _hbox(10)
	for i in 2:
		var tb := _button(["Touch" if DisplayServer.is_touchscreen_available() else "Keyboard", "Joypad"][i], Color(1, 1, 1, 0.14), 18)
		tb.pressed.connect(func(): help_page = i; Sfx.play("get", 0.4); _fill_help())
		help_tabs.append(tb)
		tabs.add_child(tb)
	vb.add_child(tabs)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _style(Color(0, 0, 0, 0.4), 16, Color(1, 1, 1, 0.15)))
	var g := GridContainer.new()
	help_grid = g
	g.columns = 2
	g.add_theme_constant_override("h_separation", 22)
	g.add_theme_constant_override("v_separation", 5)
	pc.add_child(g)
	var pcc := CenterContainer.new()
	pcc.add_child(pc)
	vb.add_child(pcc)
	_back_button(vb)

var help_grid: GridContainer
var help_tabs: Array[Button] = []
var help_page := -1          # -1 = whatever is being used

var tip_label: Label
## The title screen's one-line reminder of the counter button, for whatever is being used.
func _fill_tip() -> void:
	var k := "the BACK button" if touch_mode else ("%s or D-pad down" % Pad.key("back") if Pad.on else "E")
	tip_label.text = "Rocket behind you? Press %s to send an item backwards and blow it up." % k
	tip_label.position.y = tip_label.get_parent_control().size.y - 34 if tip_label.get_parent_control() else tip_label.position.y

func _fill_help() -> void:
	var g := help_grid
	for c in g.get_children():
		g.remove_child(c)
		c.queue_free()
	var pad_page := Pad.on if help_page < 0 else help_page == 1
	for i in 2:
		var c := Color("ff4f6e") if (i == 1) == pad_page else Color(1, 1, 1, 0.14)
		help_tabs[i].add_theme_stylebox_override("normal", _style(c, 999, c.darkened(0.3)))
		help_tabs[i].add_theme_stylebox_override("hover", _style(c.lightened(0.1), 999, c.darkened(0.3)))
	var rows: Array
	if pad_page:
		rows = [["Drive", "%s  or  %s" % [Pad.key("gas"), Pad.key("gas2")]], ["Brake / Reverse", "%s  or  %s" % [Pad.key("brake"), Pad.key("brake2")]],
			["Steer", "Left stick  or  D-pad"], ["Drift", "%s: hold and steer into the bend" % Pad.key("drift")],
			["Item", Pad.key("item")], ["Send it backwards", "%s  or  D-pad down (blows up a rocket behind you)" % Pad.key("back")], ["Swap item", "D-pad up"],
			["Look back", "%s (items fire backwards)" % Pad.key("look")], ["Start boost", "Press gas just before GO"],
			["Camera / Pause", "%s / %s" % [Pad.key("cam"), Pad.key("pause")]], ["Back to track", "Click the right stick"],
			["Not working?", "Press any button on the joypad to wake it up"]]
	elif touch_mode or DisplayServer.is_touchscreen_available():
		rows = [["Steer", "Touch and drag anywhere on the left"], ["Drive", "Automatic"], ["Item", "ITEM button"], ["Send it backwards", "BACK button (blows up a rocket behind you)"],
			["Drift", "Hold DRIFT and steer into the bend"], ["Boost", "Let go on blue / orange / pink sparks"], ["Look back", "Hold LOOK (items fire backwards)"],
			["Start boost", "Tap the meter in the green at the countdown"], ["Swap item", "Tap the item slots at the top"], ["Camera", "CAM button"], ["Pause", "II button"]]
	else:
		rows = [["Drive / Brake", "W S  or  Up Down"], ["Steer", "A D  or  Left Right"], ["Drift", "Shift: hold and steer into the bend"],
			["Boost", "Let go on blue / orange / pink sparks"], ["Item", "Space (hold Up/Down to aim)"], ["Send it backwards", "E (blows up a rocket behind you)"], ["Swap item", "Q"],
			["Look back", "B (items fire backwards)"], ["Camera", "V"], ["Start boost", "Hold gas just before GO"], ["Back to track", "R"], ["Pause / Mute", "P / M"]]
	for r in rows:
		var a := _label(r[0], 18, Color("ffd2a0"), 5)
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		g.add_child(a)
		g.add_child(_label(r[1], 18, Color.WHITE, 5))

## Race settings: chosen before the mode.
var speed_desc: Label
var mode_note: Label
func _build_race_setup() -> void:
	var o := _overlay()
	screens["race_setup"] = o
	var vb: VBoxContainer = o.get_meta("vb")
	vb.add_child(_label("Race Settings", 44, YELLOW, 14))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_seg(box, "Speed:", race.SPEED_NAME, race.speed_class, func(i):
		race.speed_class = i
		race.save_settings()
		speed_desc.text = SPEED_DESC[i])
	speed_desc = _label(SPEED_DESC[race.speed_class], 15, Color(1, 1, 1, 0.75), 4)
	box.add_child(speed_desc)
	_seg(box, "AI difficulty:", ["Easy", "Normal", "Hard"], race.difficulty, func(i): race.difficulty = i; race.save_settings())
	_seg(box, "Laps:", ["1", "2", "3", "4", "5"], race.laps - 1, func(i): race.laps = i + 1; race.save_settings())
	var bc := CenterContainer.new()
	bc.add_child(box)
	vb.add_child(bc)
	var hb := _hbox(12)
	var back := _button("Back", Color("6c5ce7"), 22)
	back.pressed.connect(go_back)
	var nxt := _button("Next", Color("ff4f8b"), 30)
	nxt.custom_minimum_size = Vector2(220, 60)
	nxt.pressed.connect(func(): Sfx.play("pick", 0.5); show_screen("mode"))
	hb.add_child(back)
	hb.add_child(nxt)
	vb.add_child(hb)
	o.set_meta("first", nxt)

const SPEED_DESC := ["Eco: relaxed speed, easy to learn the tracks.", "Normal: 25% faster. The classic.", "Pro Sport: 50% faster. Hold on to your ears."]

func race_summary() -> String:
	return "%s speed · %s AI · %d lap%s" % [race.SPEED_NAME[race.speed_class], race.DIFF_NAME[race.difficulty], race.laps, "" if race.laps == 1 else "s"]

func _build_modes() -> void:
	var o := _overlay()
	screens["mode"] = o
	var vb: VBoxContainer = o.get_meta("vb")
	vb.add_child(_label("Choose a mode", 46, YELLOW, 14))
	mode_note = _label("", 17, Color("ffd2a0"), 5)
	vb.add_child(mode_note)
	var hb := _hbox(16)
	var info := [
		["quick", "Quick Race", "One race on any track\nagainst five critters.", Color("ff4f8b")],
		["gp", "Grand Prix", "All four tracks in a row.\nPoints decide the champion.", Color("f5a623")],
		["tt", "Time Trial", "Just you and the clock.\nNo items. Beat your record.", Color("38b6a3")],
	]
	for m in info:
		var b := Button.new()
		b.text = ""
		b.custom_minimum_size = Vector2(250, 190)
		var inner := VBoxContainer.new()
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.alignment = BoxContainer.ALIGNMENT_CENTER
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation", 10)

		var tt := _label(m[1], 32, YELLOW, 9)
		var dd := _label(m[2], 17, Color.WHITE, 5)
		for l in [tt, dd]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			inner.add_child(l)

		b.add_child(inner)
		b.add_theme_font_size_override("font_size", 21)
		b.add_theme_color_override("font_color", Color.WHITE)
		b.add_theme_color_override("font_outline_color", INKC)
		b.add_theme_constant_override("outline_size", 6)
		b.add_theme_stylebox_override("normal", _card_style(m[3], false))
		b.add_theme_stylebox_override("focus", _ring(20))
		b.add_theme_stylebox_override("hover", _card_style(m[3].lightened(0.1), true))
		b.add_theme_stylebox_override("pressed", _card_style(m[3].darkened(0.1), true))
		var mm: String = m[0]
		b.pressed.connect(func():
			race.mode = mm
			Sfx.play("pick", 0.5)
			show_screen("character"))
		hb.add_child(b)
	vb.add_child(hb)
	_back_button(vb)

func _build_character() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	screens["character"] = root
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _style(Color(0.12, 0.05, 0.16, 0.72), 22, Color(1, 1, 1, 0.2)))
	pc.anchor_left = 0.0
	pc.anchor_top = 0.0
	pc.anchor_bottom = 1.0
	pc.offset_left = 18
	pc.offset_top = 18
	pc.offset_bottom = -18
	pc.custom_minimum_size = Vector2(400, 0)
	root.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	pc.add_child(vb)
	vb.add_child(_label("Choose your critter", 30, YELLOW, 10))
	char_name = _label("", 44, Color.WHITE, 12)
	vb.add_child(char_name)
	char_blurb = _label("", 17, Color(1, 1, 1, 0.9), 5)
	char_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	char_blurb.custom_minimum_size = Vector2(360, 0)
	vb.add_child(char_blurb)
	char_stats = Control.new()
	char_stats.custom_minimum_size = Vector2(360, 96)
	char_stats.draw.connect(_draw_stats)
	vb.add_child(char_stats)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for i in Critters.SPECIES.size():
		var sp: Dictionary = Critters.SPECIES[i]
		var b := _button(sp.name, sp.kart, 18)
		b.custom_minimum_size = Vector2(116, 46)
		var idx := i
		b.pressed.connect(func():
			_select(idx)
			if Pad.on:
				char_next.grab_focus())
		char_buttons.append(b)
		grid.add_child(b)
	var gc := CenterContainer.new()
	gc.add_child(grid)
	vb.add_child(gc)
	var hb := _hbox(12)
	var back := _button("Back", Color("6c5ce7"), 22)
	back.pressed.connect(go_back)
	var nxt := _button("Next", Color("ff4f8b"), 26)
	char_next = nxt
	nxt.custom_minimum_size = Vector2(160, 0)
	nxt.pressed.connect(func():
		Sfx.play("pick", 0.5)
		if race.net.active:
			race.net.pick(race.selected)
			history.clear()
			show_screen("lobby", false)
		else:
			show_screen("map"))
	hb.add_child(back)
	hb.add_child(nxt)
	vb.add_child(hb)

func _draw_stats() -> void:
	var sp: Dictionary = Critters.SPECIES[race.selected]
	var rows := [["Speed", float(sp.spd)], ["Acceleration", float(sp.acc)], ["Handling", float(sp.hdl)]]
	var f := font
	for i in rows.size():
		var y := 10.0 + i * 30.0
		char_stats.draw_string_outline(f, Vector2(0, y + 15), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, INKC)
		char_stats.draw_string(f, Vector2(0, y + 15), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
		var bx := 140.0
		var bw := 210.0
		char_stats.draw_rect(Rect2(bx, y, bw, 18), Color(1, 1, 1, 0.15))
		var v := clampf((rows[i][1] - 0.9) / 0.2, 0.08, 1.0)
		char_stats.draw_rect(Rect2(bx, y, bw * v, 18), sp.kart)
		char_stats.draw_rect(Rect2(bx, y, bw, 18), INKC, false, 2.0)

func _select(i: int, quiet := false) -> void:
	race.selected = i
	if not quiet:
		race._spawn_racers(true)
		Sfx.play("get", 0.5)
	_refresh_char()

func _refresh_char() -> void:
	var sp: Dictionary = Critters.SPECIES[race.selected]
	if char_name:
		char_name.text = sp.name
		char_blurb.text = sp.blurb
		char_stats.queue_redraw()
	for j in char_buttons.size():
		var b := char_buttons[j]
		var c: Color = Critters.SPECIES[j].kart
		var border: Color = YELLOW if j == race.selected else c.darkened(0.35)
		b.add_theme_stylebox_override("normal", _style(c, 999, border))
		b.add_theme_stylebox_override("hover", _style(c.lightened(0.1), 999, border))

func _track_preview(pts: PackedVector2Array, col: Color) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(176, 96)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var sz := c.size
		var mn := Vector2(INF, INF)
		var mx := Vector2(-INF, -INF)
		for q in pts:
			mn = mn.min(q)
			mx = mx.max(q)
		var sc := minf((sz.x - 24.0) / (mx.x - mn.x), (sz.y - 24.0) / (mx.y - mn.y))
		var off := (sz - (mx - mn) * sc) * 0.5
		var arr := PackedVector2Array()
		for k in range(0, pts.size(), 3):
			arr.append(off + (pts[k] - mn) * sc)
		arr.append(arr[0])
		c.draw_polyline(arr, INKC, 11.0, true)
		c.draw_polyline(arr, col, 6.0, true)
		c.draw_circle(arr[0], 6.0, YELLOW))
	return c

func _build_maps() -> void:
	var o := _overlay()
	screens["map"] = o
	var vb: VBoxContainer = o.get_meta("vb")
	map_title = _label("Choose a track", 42, YELLOW, 14)
	vb.add_child(map_title)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	for i in Tracks.THEMES.size():
		var th: Dictionary = Tracks.THEMES[i]
		var pc := PanelContainer.new()
		pc.mouse_filter = Control.MOUSE_FILTER_STOP
		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 4)
		cvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_child(cvb)
		cvb.add_child(_track_preview(previews[i], Tracks.col(th, "sky_top").lerp(Color.WHITE, 0.35)))
		var nm := _label(th.name, 19, Color.WHITE, 6)
		cvb.add_child(nm)
		var bl := _label(th.blurb, 12, Color(1, 1, 1, 0.85), 4)
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.custom_minimum_size = Vector2(176, 0)
		pc.custom_minimum_size = Vector2(206, 0)
		cvb.add_child(bl)
		var rec := _label("", 13, YELLOW, 4)
		rec.name = "Record"
		cvb.add_child(rec)
		for ch in cvb.get_children():
			ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var idx := i
		pc.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and race.mode != "gp":
				Sfx.play("get", 0.5)
				race.load_map(idx)
				_refresh_maps()
			elif ev.is_action_pressed("ui_accept") and race.mode != "gp":
				pc.accept_event()
				Sfx.play("get", 0.5)
				race.load_map(idx)
				_refresh_maps()
				map_start.grab_focus())
		pc.focus_mode = Control.FOCUS_ALL
		var ring := _ring(20)
		pc.draw.connect(func():
			if Pad.on and pc.has_focus():
				pc.draw_style_box(ring, Rect2(Vector2.ZERO, pc.size)))
		pc.focus_entered.connect(pc.queue_redraw)
		pc.focus_exited.connect(pc.queue_redraw)
		map_cards.append(pc)
		grid.add_child(pc)
	vb.add_child(grid)
	map_note = _label("", 16, Color.WHITE, 5)
	vb.add_child(map_note)
	var hb := _hbox(12)
	var back := _button("Back", Color("6c5ce7"), 22)
	back.pressed.connect(go_back)
	map_start = _button("Start Race", Color("ff4f8b"), 30)
	map_start.custom_minimum_size = Vector2(280, 62)
	map_start.pressed.connect(func():
		history.clear()
		race.begin_mode(race.mode))
	hb.add_child(back)
	hb.add_child(map_start)
	vb.add_child(hb)

func _refresh_maps() -> void:
	var gp: bool = race.mode == "gp"
	map_title.text = "The Critter Cup" if gp else ("Time Trial: choose a track" if race.mode == "tt" else "Choose a track")
	map_start.text = "Start Grand Prix" if gp else "Start Race"
	map_note.text = "Four races, one after another. 10, 8, 6, 4, 2, 1 points per race." if gp else race_summary() if race.mode != "tt" else "%s speed · %d laps · no items" % [race.SPEED_NAME[race.speed_class], race.laps]
	for i in map_cards.size():
		var th: Dictionary = Tracks.THEMES[i]
		var sel: bool = (not gp) and i == race.map_idx
		map_cards[i].add_theme_stylebox_override("panel", _card_style(Tracks.col(th, "asphalt").lerp(Tracks.col(th, "sky_top"), 0.35), sel or gp))
		var rec: Label = map_cards[i].find_child("Record", true, false)
		var r: float = race.record_for(i)
		if gp:
			rec.text = "Race %d" % (i + 1)
		else:
			rec.text = ("Record " + fmt(r)) if r > 0.0 else "No record yet"

func _build_settings() -> void:
	var o := _overlay()
	screens["settings"] = o
	var vb: VBoxContainer = o.get_meta("vb")
	vb.add_child(_label("Settings", 44, YELLOW, 14))
	var st: ConfigFile = race.settings
	# two columns so everything fits on a phone screen without scrolling
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 30)
	cols.alignment = BoxContainer.ALIGNMENT_CENTER
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	for c in [left, right]:
		c.add_theme_constant_override("separation", 11)
		cols.add_child(c)
	vb.add_child(cols)
	left.add_child(_label("Game", 22, Color("ffd2a0"), 6))
	right.add_child(_label("Graphics", 22, Color("ffd2a0"), 6))
	var vols := [0.0, 0.35, 0.7, 1.0]
	var vcur := 3
	for i in vols.size():
		if absf(vols[i] - Sfx.volume) < 0.05:
			vcur = i
	_seg(left, "Sound:", ["Off", "Low", "Med", "High"], vcur, func(i): Sfx.volume = vols[i]; st.set_value("audio", "volume", vols[i]); st.save("user://settings.cfg"); Sfx.play("pick"))
	_seg(left, "Gore:", ["Off", "On", "Extra"], race.gore_level, func(i): race.gore_level = i; race.gore.level = i; race.save_settings())
	_seg(left, "Camera:", ["Normal", "Far", "Bumper"], race.cam_mode - 1, func(i): race.set_cam_mode(i + 1))
	_seg(left, "Speed effects:", ["Off", "Low", "Full"], race.fx.level, func(i): race.fx.set_level(i))
	_seg(left, "Motion blur:", ["Off", "On"], 1 if race.fx.motion_blur else 0, func(i): race.fx.set_blur(i == 1))
	_seg(right, "Resolution:", View3D.MODE_NAME, race.view.mode, func(i): race.view.set_mode(i))
	_seg(right, "Smooth edges:", ["Off", "On"], 1 if race.view.smooth else 0, func(i): race.view.set_smooth(i == 1))
	_seg(right, "Pixel look:", ["Off", "On"], 1 if race.view.pixel else 0, func(i): race.view.set_pixel(i == 1))
	_seg(right, "CRT filter:", ["Off", "On"], 1 if st.get_value("video", "crt", true) else 0, func(i): set_crt(i == 1))
	right.add_child(_label("Joypad", 22, Color("ffd2a0"), 6))
	Pad.rumble_on = st.get_value("input", "rumble", true)
	_seg(right, "Rumble:", ["Off", "On"], 1 if Pad.rumble_on else 0, func(i):
		Pad.stop_rumble()
		Pad.rumble_on = i == 1
		st.set_value("input", "rumble", i == 1)
		st.save("user://settings.cfg")
		Pad.rumble("pad"))
	var hb := _hbox(12)
	var back := _button("Back", Color("6c5ce7"), 22)
	back.pressed.connect(go_back)
	var fs := _button("Fullscreen", Color("38b6a3"), 22)
	fs.pressed.connect(toggle_fullscreen)
	hb.add_child(back)
	hb.add_child(fs)
	vb.add_child(hb)

# ------------------------------------------------------------------ flow
func on_race_start() -> void:
	load_tip = randi()
	start_meter_reset()
	for k in screens:
		screens[k].visible = false
	results.visible = false
	screen_blood.clear()

func to_menu() -> void:
	if race.net.active:
		race.net.leave()
	race.net_roster = []
	race.state = "menu"
	race.paused = false
	results.visible = false
	pause_panel.visible = false
	race.gore.reset()
	for p in race.projectiles:
		p.node.queue_free()
	race.projectiles.clear()
	race.mode = "quick" if race.mode == "gp" else race.mode
	race._spawn_racers(true)
	history.clear()
	show_screen("title", false)

func show_pause(on: bool) -> void:
	pause_panel.visible = on
	if not on and settings_from_pause:
		settings_from_pause = false
		screens["settings"].visible = false
	if on and Pad.on:
		focus_first()

func _build_results() -> void:
	results = _overlay()
	results.visible = false
	var vb: VBoxContainer = results.get_meta("vb")
	res_title = _label("Results", 44, YELLOW, 14)
	vb.add_child(res_title)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _style(Color(0, 0, 0, 0.35), 16, Color(1, 1, 1, 0.15)))
	res_grid = GridContainer.new()
	res_grid.add_theme_constant_override("h_separation", 26)
	res_grid.add_theme_constant_override("v_separation", 4)
	pc.add_child(res_grid)
	vb.add_child(pc)
	res_buttons = _hbox(14)
	vb.add_child(res_buttons)

func _build_pause() -> void:
	pause_panel = _overlay()
	pause_panel.visible = false
	var vb: VBoxContainer = pause_panel.get_meta("vb")
	vb.add_child(_label("Paused", 48, YELLOW, 14))
	for item in [["Resume", Color("ff4f8b"), func(): race.toggle_pause()],
			["Settings", Color("6c5ce7"), func(): _open_pause_settings()],
			["Fullscreen", Color("38b6a3"), func(): toggle_fullscreen()],
			["Quit to Menu", Color(1, 1, 1, 0.18), func(): race.paused = false; pause_panel.visible = false; to_menu()]]:
		var b := _button(item[0], item[1], 26)
		b.custom_minimum_size = Vector2(280, 54)
		b.pressed.connect(item[2])
		var cc := CenterContainer.new()
		cc.add_child(b)
		vb.add_child(cc)
		if item[0] == "Quit to Menu":
			pause_panel.set_meta("quit", b)

var settings_from_pause := false

func _open_pause_settings() -> void:
	Sfx.play("get", 0.4)
	settings_from_pause = true
	pause_panel.visible = false
	(screens["settings"] as ColorRect).color = Color(0.1, 0.04, 0.13, 0.88)
	screens["settings"].visible = true
	move_child(screens["settings"], get_child_count() - 1)
	if Pad.on:
		focus_first()

func _close_pause_settings() -> void:
	settings_from_pause = false
	screens["settings"].visible = false
	(screens["settings"] as ColorRect).color = Color(0.12, 0.05, 0.16, 0.55)
	if race.paused or race.online():
		pause_panel.visible = true
		if Pad.on:
			focus_first()

func _res_row(cells: Array, col: Color, size := 22) -> void:
	for c in cells:
		res_grid.add_child(_label(str(c), size, col, 6))

func _res_button(text: String, col: Color, cb: Callable) -> void:
	var b := _button(text, col)
	b.pressed.connect(cb)
	res_buttons.add_child(b)
	if Pad.on and res_buttons.get_children().filter(func(c): return c is Button and not c.is_queued_for_deletion()).size() == 1:
		# a short wait, so a button still held from the race can't press this
		get_tree().create_timer(0.7).timeout.connect(func():
			if results.visible and is_instance_valid(b) and not b.is_queued_for_deletion():
				b.grab_focus())

func show_results() -> void:
	for c in res_grid.get_children():
		c.queue_free()
	for c in res_buttons.get_children():
		c.queue_free()
	var rows: Array = race.final_rows()
	var place := 0
	for i in rows.size():
		if rows[i].k.is_player:
			place = i + 1
	var tname: String = race.theme().name
	match race.mode:
		"tt":
			res_grid.columns = 2
			var P: Kart = race.player
			res_title.text = "NEW RECORD!" if race.tt_record else "Time Trial"
			_res_row(["Track", tname], Color.WHITE)
			_res_row(["Your time", fmt(P.finish_time)], YELLOW)
			_res_row(["Best lap", fmt(P.best_lap)], Color.WHITE)
			_res_row(["Record", fmt(race.record_for(race.map_idx))], YELLOW if race.tt_record else Color.WHITE)
			_res_button("Retry", Color("ff4f8b"), func(): results.visible = false; race.start_race())
			_res_button("Change Track", Color("38b6a3"), func(): results.visible = false; race.state = "menu"; show_screen("map", false))
			_res_button("Main Menu", Color("6c5ce7"), func(): to_menu())
		"gp":
			res_grid.columns = 4
			res_title.text = "Race %d of 4: %s" % [race.gp_round + 1, tname]
			_res_row(["#", "Racer", "Points", "Total"], Color(1, 1, 1, 0.7), 16)
			for e in race.gp_last:
				var sp: Dictionary = Critters.SPECIES[e.sp_idx]
				var me: bool = e.sp_idx == race.selected
				_res_row([ordinal(e.place), sp.name + (" (you)" if me else ""), "+%d" % e.pts, race.gp_points[e.sp_idx]], YELLOW if me else Color.WHITE)
			if race.gp_round < Tracks.THEMES.size() - 1:
				_res_button("Next Race", Color("ff4f8b"), func(): results.visible = false; race.next_gp_race())
			else:
				_res_button("Final Standings", Color("f5a623"), func(): _show_gp_final())
			_res_button("Quit", Color("6c5ce7"), func(): to_menu())
		_:
			res_grid.columns = 4
			res_title.text = "Champion Critter!" if place == 1 else "You finished " + ordinal(place)
			_res_row(["#", "Racer", "Time", "Splats" if race.gore_level > 0 else "Bonks"], Color(1, 1, 1, 0.7), 16)
			for i in rows.size():
				var k: Kart = rows[i].k
				_res_row([ordinal(i + 1), k.sp.name + (" (you)" if k.is_player else (" (%s)" % race.net.tag_of(k.net_owner) if k.net_owner != 0 else "")), fmt(rows[i].t) + (" *" if rows[i].est else ""), k.kills], YELLOW if k.is_player else Color.WHITE)
			if race.online():
				if race.net.is_host:
					_res_button("Back to Lobby", Color("ff4f8b"), func(): race.net.back_to_lobby())
				else:
					res_buttons.add_child(_label("Waiting for the host…", 20, Color.WHITE, 6))
				_res_button("Leave", Color("6c5ce7"), func(): to_menu())
				results.visible = true
				return
			_res_button("Race Again", Color("ff4f8b"), func(): results.visible = false; race.start_race())
			_res_button("Change Track", Color("38b6a3"), func(): results.visible = false; race.state = "menu"; show_screen("map", false))
			_res_button("Main Menu", Color("6c5ce7"), func(): to_menu())
	results.visible = true

func _show_gp_final() -> void:
	for c in res_grid.get_children():
		c.queue_free()
	for c in res_buttons.get_children():
		c.queue_free()
	var idx: Array = range(Critters.SPECIES.size())
	idx.sort_custom(func(a, b): return race.gp_points[a] > race.gp_points[b])
	var winner: Dictionary = Critters.SPECIES[idx[0]]
	res_title.text = ("You win the Critter Cup!" if idx[0] == race.selected else winner.name + " wins the Critter Cup!")
	res_grid.columns = 3
	_res_row(["#", "Racer", "Points"], Color(1, 1, 1, 0.7), 16)
	for i in idx.size():
		var sp: Dictionary = Critters.SPECIES[idx[i]]
		var me: bool = idx[i] == race.selected
		_res_row([ordinal(i + 1), sp.name + (" (you)" if me else ""), race.gp_points[idx[i]]], YELLOW if me else RANKCOL[mini(i, 2)] if i < 3 else Color.WHITE, 26 if i == 0 else 22)
	_res_button("Main Menu", Color("6c5ce7"), func(): to_menu())

func add_screen_blood(n: int, big: bool) -> void:
	if race.gore_level == 0:
		return
	for i in n:
		var r := (12.0 if big else 6.0) + randf() * (24.0 if big else 12.0)
		var s := {"x": randf() * W, "y": randf() * 190.0, "r": r, "life": 2.6 + randf() * 1.6, "blobs": [], "drips": []}
		for b in 7:
			var a := randf() * TAU
			var d := r * (0.6 + randf() * 0.8)
			s.blobs.append(Vector3(cos(a) * d, sin(a) * d, r * (0.15 + randf() * 0.3)))
		for d in 2 + randi() % 3:
			s.drips.append({"dx": (randf() - 0.5) * r * 1.3, "w": 1.5 + randf() * 3.0, "len": 0.0, "sp": 6.0 + randf() * 18.0})
		screen_blood.append(s)
	if screen_blood.size() > 40:
		screen_blood = screen_blood.slice(screen_blood.size() - 40)

# ------------------------------------------------------------------ touch
func _btn_pos(name: String) -> Vector3:
	# returns (x, y, radius) in design units
	match name:
		"item": return Vector3(W - 30, 192, 24)
		"drift": return Vector3(W - 80, 200, 18)
		"brake": return Vector3(W - 122, 205, 16)
		"pause": return Vector3(W / 2.0 + 60, 18, 11)
		"cam": return Vector3(W / 2.0 + 86, 18, 11)
		"back": return Vector3(W - 30, 146, 15)
		"fire": return Vector3(W - 72, 160, 16)
	return Vector3.ZERO

func _hit(name: String, p: Vector2) -> bool:
	var b := _btn_pos(name)
	return p.distance_to(Vector2(b.x, b.y)) < b.z * 1.15

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		touch_mode = true
	if not touch_mode or not (race.state == "race" or race.state == "countdown" or race.state == "finished") or race.paused:
		return
	if e is InputEventScreenTouch:
		var p: Vector2 = e.position / u
		if e.pressed:
			var role := ""
			if sm_on and not sm_locked and race.state == "countdown" and _in_meter(p):
				start_meter_tap()
				return
			if _hit("item", p):
				role = "item"
				race.item_pressed = true
			elif _hit("fire", p):
				role = "fire"
				race.back_pressed = true
			elif _hit("drift", p):
				role = "drift"
				race.touch_drift = true
			elif _hit("brake", p):
				role = "brake"
				race.touch_brake = true
			elif _hit("pause", p):
				role = "pause"
				race.toggle_pause()
			elif _hit("cam", p):
				role = "cam"
				race.cycle_camera()
			elif _hit("back", p):
				role = "back"
				race.touch_back = true
			elif p.y < 46 and absf(p.x - W / 2.0) < 42:
				role = "slot"
				race.swap_slot(race.player, 0 if p.x < W / 2.0 else 1)
			elif p.x < W / 2.0 and not joy_active:
				role = "joy"
				joy_active = true
				joy_origin = p
				joy_pos = p
			fingers[e.index] = role
		else:
			var role: String = fingers.get(e.index, "")
			fingers.erase(e.index)
			match role:
				"drift": race.touch_drift = false
				"back": race.touch_back = false
				"brake": race.touch_brake = false
				"joy":
					joy_active = false
					race.touch_steer = 0.0
					joy_vy = 0.0
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		if fingers.get(e.index, "") == "joy":
			var p: Vector2 = e.position / u
			var d := p - joy_origin
			var R := 26.0
			if d.length() > R:
				d = d.normalized() * R
			joy_pos = joy_origin + d
			var v := d.x / R
			v = 0.0 if absf(v) < 0.08 else (v - signf(v) * 0.08) / 0.92
			race.touch_steer = clampf(v, -1.0, 1.0)
			joy_vy = clampf(-d.y / R, -1.0, 1.0)
		get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ drawing helpers
func T(s: String, x: float, y: float, size: float, align := HORIZONTAL_ALIGNMENT_LEFT, col := Color.WHITE) -> void:
	var fs := int(size * u)
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var px := x * u
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		px -= w * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		px -= w
	draw_string_outline(font, Vector2(px, y * u), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, int(fs * 0.22)), INKC)
	draw_string(font, Vector2(px, y * u), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

## Big centred text that grows or shrinks. The letters are made once at one size and
## the drawing is scaled: a new size every frame would rebuild the lettering each time.
func TZ(s: String, x: float, y: float, size: float, zoom: float, col: Color) -> void:
	draw_set_transform(Vector2(x, y) * u, 0.0, Vector2(zoom, zoom))
	T(s, 0, 0, size, HORIZONTAL_ALIGNMENT_CENTER, col)
	draw_set_transform(Vector2.ZERO)

func C(x: float, y: float, r: float, col: Color) -> void:
	draw_circle(Vector2(x, y) * u, r * u, col)

func RR(x: float, y: float, w: float, h: float, col: Color, border := Color(0, 0, 0, 0), bw := 0.0, rad := 8.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(rad * u))
	if bw > 0.0:
		sb.border_color = border
		sb.set_border_width_all(int(maxf(1.0, bw * u)))
	draw_style_box(sb, Rect2(x * u, y * u, w * u, h * u))

## Filled circle with an ink outline.
func _ic(c: Vector2, r: float, col: Color, ink := 1.3) -> void:
	draw_circle(c, r + ink * u, INKC)
	draw_circle(c, r, col)

## Filled polygon with an ink outline.
func _ip(pts: PackedVector2Array, col: Color, ink := 2.4) -> void:
	var loop := pts.duplicate()
	loop.append(pts[0])
	loop.append(pts[1])
	draw_polyline(loop, INKC, ink * u)
	draw_colored_polygon(pts, col)

## Item icons, cel style: bold shapes, ink outlines, a white highlight on each.
func icon(it: String, cx: float, cy: float, s: float) -> void:
	var c := Vector2(cx, cy) * u
	var k := s * u
	var white := Color.WHITE
	match it:
		"rocket":
			# carrot pointing up-right, leafy tail, jet flame
			var d := Vector2(0.72, -0.7).normalized()
			var n := Vector2(-d.y, d.x)
			_ip(PackedVector2Array([c - d * 0.22 * k + n * 0.1 * k, c - d * 0.5 * k, c - d * 0.22 * k - n * 0.1 * k]), Color("ffd23f"))
			for sg: float in [-1.0, 1.0]:
				_ip(PackedVector2Array([c - d * 0.1 * k, c - d * 0.34 * k + n * sg * 0.3 * k, c - d * 0.26 * k + n * sg * 0.08 * k]), Color("4fc25a"))
			_ip(PackedVector2Array([c + d * 0.5 * k, c - d * 0.16 * k + n * 0.2 * k, c - d * 0.24 * k, c - d * 0.16 * k - n * 0.2 * k]), Color("ff8a2a"))
			draw_line(c + d * 0.3 * k - n * 0.03 * k, c - d * 0.05 * k - n * 0.1 * k, white, 1.4 * u)
			draw_circle(c + d * 0.12 * k + n * 0.05 * k, 0.045 * k, INKC)
		"saw":
			var pts := PackedVector2Array()
			var rot: float = race.t * 6.0
			for i in 10:
				var a0 := rot + i / 10.0 * TAU
				pts.append(c + Vector2(cos(a0), sin(a0)) * k * 0.3)
				pts.append(c + Vector2(cos(a0 + 0.5), sin(a0 + 0.5)) * k * 0.46)
			_ip(pts, Color("eeeaf6"))
			draw_circle(c, 0.24 * k, Color("b6afc9"))
			draw_arc(c, 0.19 * k, rot, rot + 1.4, 8, white, 1.4 * u)
			_ic(c, 0.1 * k, Color("ff3355"))
			draw_circle(c, 0.035 * k, white)
		"mine":
			for i in 8:
				var a := i / 8.0 * TAU + 0.39
				var d := Vector2(cos(a), sin(a))
				var n := Vector2(-d.y, d.x)
				_ip(PackedVector2Array([c + d * 0.48 * k, c + d * 0.24 * k + n * 0.07 * k, c + d * 0.24 * k - n * 0.07 * k]), Color("e8e4f2"), 2.0)
			_ic(c, 0.29 * k, Color("3d3758"))
			draw_rect(Rect2(c + Vector2(-0.28, 0.06) * k, Vector2(0.56, 0.08) * k), Color("ff3355"))
			draw_circle(c + Vector2(-0.12, -0.14) * k, 0.05 * k, white)
			for sx: float in [-1.0, 1.0]:
				draw_circle(c + Vector2(sx * 0.1, -0.02) * k, 0.06 * k, white)
				draw_circle(c + Vector2(sx * 0.09, -0.01) * k, 0.03 * k, INKC)
				draw_line(c + Vector2(sx * 0.18, -0.12) * k, c + Vector2(sx * 0.03, -0.06) * k, INKC, 1.6 * u)
			_ic(c + Vector2(0, -0.36) * k, 0.07 * k, Color("ff3355") if int(race.t * 3.0) % 2 == 0 else Color("8a1830"))
		"slime":
			var g := Color("7be04f")
			for pass_i in 2:
				for b in [[Vector2(0, 0.14), 0.44, 0.42], [Vector2(-0.3, 0.2), 0.2, 0.5], [Vector2(0.32, 0.2), 0.18, 0.5]]:
					draw_set_transform(c + b[0] * k, 0, Vector2(1, b[2]))
					draw_circle(Vector2.ZERO, b[1] * k + (1.3 * u if pass_i == 0 else 0.0), INKC if pass_i == 0 else g)
				draw_set_transform(Vector2.ZERO)
				draw_circle(c + Vector2(0, -0.04) * k, 0.24 * k + (1.3 * u if pass_i == 0 else 0.0), INKC if pass_i == 0 else Color("96ee62"))
			draw_circle(c + Vector2(-0.1, -0.16) * k, 0.05 * k, white)
			for sx: float in [-1.0, 1.0]:
				draw_circle(c + Vector2(sx * 0.09, -0.03) * k, 0.055 * k, white)
				draw_circle(c + Vector2(sx * 0.09, -0.02) * k, 0.03 * k, INKC)
		"boost":
			# swirly lollipop with speed lines
			draw_line(c + Vector2(0, 0.1) * k, c + Vector2(0, 0.48) * k, INKC, 4.0 * u)
			draw_line(c + Vector2(0, 0.1) * k, c + Vector2(0, 0.47) * k, Color("fff7e8"), 2.0 * u)
			_ic(c + Vector2(0, -0.12) * k, 0.3 * k, Color("ff6fa8"))
			draw_arc(c + Vector2(0, -0.12) * k, 0.19 * k, race.t * 4.0, race.t * 4.0 + 4.4, 12, white, 2.2 * u)
			draw_arc(c + Vector2(0, -0.12) * k, 0.08 * k, race.t * 4.0 + 2.0, race.t * 4.0 + 6.0, 8, white, 2.0 * u)
			for i in 3:
				draw_line(c + Vector2(-0.5, -0.24 + i * 0.13) * k, c + Vector2(-0.36, -0.24 + i * 0.13) * k, Color("ffe36e"), 1.6 * u)
		"beehive":
			for pass_i in 2:
				for r in 3:
					var w := (0.42 - absf(float(r) - 1.0) * 0.08) * k
					var y := (-0.26 + r * 0.22) * k
					var rc := Rect2(c + Vector2(-w, y), Vector2(w * 2.0, 0.2 * k))
					if pass_i == 0:
						draw_rect(rc.grow(1.3 * u), INKC)
					else:
						draw_rect(rc, Color("ffc93c") if r % 2 == 0 else Color("e8a020"))
			draw_circle(c + Vector2(0, 0.14) * k, 0.07 * k, INKC)
			draw_line(c + Vector2(-0.26, -0.2) * k, c + Vector2(-0.1, -0.2) * k, white, 1.6 * u)
			_bee_icon(c + Vector2(0.36, -0.32) * k, 0.5 * k / 22.0)
		"fakebox":
			var bs := 0.36 * k
			var rc := Rect2(c - Vector2(bs, bs), Vector2(bs, bs) * 2.0)
			draw_rect(rc.grow(1.4 * u), INKC)
			draw_rect(rc, Color.from_hsv(fmod(race.t * 0.25, 1.0), 0.5, 1.0))
			draw_rect(Rect2(rc.position + Vector2(0.06, 0.06) * k, Vector2(0.2, 0.07) * k), Color(1, 1, 1, 0.8))
			var bolt := PackedVector2Array([c + Vector2(0.12, -0.3) * k, c + Vector2(-0.14, 0.02) * k, c + Vector2(0.0, 0.02) * k, c + Vector2(-0.1, 0.3) * k, c + Vector2(0.18, -0.06) * k, c + Vector2(0.03, -0.06) * k])
			var loop := bolt.duplicate()
			loop.append(bolt[0])
			draw_polyline(loop, INKC, 2.6 * u)
			draw_colored_polygon(PackedVector2Array([bolt[0], bolt[1], bolt[2], bolt[5]]), Color("fff36e"))
			draw_colored_polygon(PackedVector2Array([bolt[2], bolt[3], bolt[4], bolt[5]]), Color("fff36e"))
		"shield":
			draw_circle(c, 0.42 * k + 1.3 * u, INKC)
			draw_circle(c, 0.42 * k, Color("7fd6ff"))
			draw_circle(c, 0.33 * k, Color("c8eeff"))
			draw_arc(c, 0.37 * k, 0, TAU, 20, white, 1.6 * u)
			draw_set_transform(c + Vector2(-0.14, -0.16) * k, -0.7, Vector2(1, 0.55))
			draw_circle(Vector2.ZERO, 0.11 * k, white)
			draw_set_transform(Vector2.ZERO)
			draw_circle(c + Vector2(0.13, 0.16) * k, 0.035 * k, white)

# ------------------------------------------------------------------ draw
# ------------------------------------------------------------------ carrot lock-on
var lock_target: Kart = null
var lock_t := 0.0           # 0 when a new target is picked, grows as the reticle snaps in
var warn_beep := 0.0

func _draw_lock_on() -> void:
	var P: Kart = race.player
	if P == null or race.cam == null or not (race.state == "race" or race.state == "finished"):
		lock_target = null
		return
	var dt := draw_dt
	# reticle on whoever a Carrot Rocket would chase right now
	var tg: Kart = null
	if P.cur_item() == "rocket" and P.ko <= 0.0 and not P.finished and P.roulette <= 0.0:
		tg = race.rocket_target(P, race.aim_dir() < 0)
	if tg != lock_target:
		lock_target = tg
		lock_t = 0.0
		if tg:
			Sfx.play("lock", 0.7)
	if tg:
		lock_t += dt
		var wp := Vector3(tg.pos.x, tg.z + 0.9, tg.pos.y)
		if not race.cam.is_position_behind(wp):
			var sp: Vector2 = race.view.project(wp) / u
			var snap := clampf(lock_t / 0.25, 0.0, 1.0)
			var r := lerpf(34.0, 13.0, snap) + sin(race.t * 8.0) * 0.8 * snap
			var col := Color(1.0, 0.25, 0.3, 0.35 + 0.6 * snap)
			var rot: float = race.t * 2.0 + (1.0 - snap) * 3.0
			draw_arc(sp * u, r * u, 0, TAU, 32, Color(INKC, col.a * 0.6), 3.5 * u)
			draw_arc(sp * u, r * u, 0, TAU, 32, col, 1.6 * u)
			for i in 4:
				var a: float = rot + i * PI * 0.5
				var d := Vector2(cos(a), sin(a))
				draw_line((sp + d * (r - 4.0)) * u, (sp + d * (r + 5.0)) * u, Color(INKC, col.a), 3.5 * u)
				draw_line((sp + d * (r - 4.0)) * u, (sp + d * (r + 5.0)) * u, col, 1.6 * u)
			draw_circle(sp * u, 1.4 * u, col)
			if snap >= 1.0:
				T("LOCKED", sp.x, sp.y - r - 4.0, 6, HORIZONTAL_ALIGNMENT_CENTER, Color("ff5a6a"))
	_draw_rocket_warning(P, dt)

var warned := false          # a rocket is after the player right now
## A Carrot Rocket is after you. While it is still coming: a small note and slow beeps.
## Once it hangs behind you: a big flashing carrot with a ring that runs out as it gets
## ready to strike, quicker and quicker beeps, and rumble to match.
func _draw_rocket_warning(P: Kart, dt: float) -> void:
	var p: Dictionary = race.rocket_on(P)
	warned = not p.is_empty() and P.ko <= 0.0
	if not warned:
		warn_beep = 0.0
		return
	var mode: String = p.get("mode", "chase")
	var g := 0.0             # 0 when it arrives behind you, 1 when it strikes
	if mode == "hover":
		g = clampf(p.hover_t / race.ROCKET_HOVER, 0.0, 1.0)
	elif mode == "strike":
		g = 1.0
	warn_beep -= dt
	if warn_beep <= 0.0:
		warn_beep = 0.5 if mode == "chase" else lerpf(0.28, 0.08, g)
		Sfx.play("lock", 0.6 if mode == "chase" else 0.85 + 0.15 * g)
		if mode != "chase":
			Pad.rumble("lock", g)
	var cx := W * 0.5
	var flash := int(race.t * (5.0 if mode == "chase" else 7.0 + g * 9.0)) % 2 == 0
	if mode == "chase":
		if flash:
			C(cx - 48, 71, 6, Color("ff3355"))
			T("!", cx - 48, 75, 10, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
		T("CARROT INCOMING!", cx - 39, 74, 8.5, HORIZONTAL_ALIGNMENT_LEFT, Color("ff7a8a"))
		return
	var cy := 82.0
	var col := Color("ffb060").lerp(Color("ff2e4d"), g)
	C(cx, cy, 15.5, INKC)
	C(cx, cy, 14.0, col if flash else col.darkened(0.45))
	draw_arc(Vector2(cx, cy) * u, 18.0 * u, 0, TAU, 40, INKC, 5.0 * u)
	draw_arc(Vector2(cx, cy) * u, 18.0 * u, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - g), 40, Color.WHITE, 3.0 * u)
	icon("rocket", cx, cy, 24)
	# what to press, if you hold something that helps
	var s: int = race._back_slot(P)
	var it = P.items[s] if s >= 0 else null
	var key := "BACK" if touch_mode else (Pad.key("back") if Pad.on else "E")
	var tip := "ROCKET BEHIND YOU!"
	if P.shield > 0.0:
		tip = "BUBBLE READY!"
	elif it != null and it in race.COUNTERS:
		tip = "%s: FIRE BACK!" % key
	elif it == "shield":
		tip = "%s: BUBBLE!" % key
	elif "boost" in P.items:
		tip = "SUGAR RUSH NOW!" if g * race.ROCKET_HOVER < race.ROCKET_ESCAPE else "ROCKET BEHIND YOU!"
	T(tip, cx, cy + 30, 9.5, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE if flash else Color("ffe36e"))

# ------------------------------------------------------------------ bee swarm
## A tiny cartoon bee (s = scale in HUD units).
func _bee_icon(p: Vector2, s: float, flap := 0.0) -> void:
	var wy := 1.0 - 0.6 * flap
	draw_set_transform(p + Vector2(-2, -4) * s * u, -0.4, Vector2(1, wy))
	draw_circle(Vector2.ZERO, 3.2 * s * u, Color(1, 1, 1, 0.85))
	draw_set_transform(p + Vector2(2, -4) * s * u, 0.4, Vector2(1, wy))
	draw_circle(Vector2.ZERO, 3.2 * s * u, Color(1, 1, 1, 0.85))
	draw_set_transform(p, 0, Vector2(1.35, 1))
	draw_circle(Vector2.ZERO, 4.2 * s * u, INKC)
	draw_circle(Vector2.ZERO, 3.3 * s * u, Color("ffd23f"))
	draw_set_transform(Vector2.ZERO)
	for sx: float in [-1.4, 1.4]:
		draw_rect(Rect2(p + Vector2(sx - 0.7, -3.2) * s * u, Vector2(1.4, 6.4) * s * u), INKC)

## Swarmed: bees zip across your screen and the edges go honey-coloured.
func _draw_swarm() -> void:
	var P: Kart = race.player
	if P == null or P.swarm <= 0.0 or P.swarm > race.SWARM_TIME:
		return
	var left: float = P.swarm
	var a: float = clampf(left / 0.5, 0.0, 1.0) * clampf((race.SWARM_TIME - left) / 0.3, 0.0, 1.0)
	draw_rect(Rect2(0, 0, W * u, 225.0 * u), Color(1.0, 0.8, 0.2, 0.08 * a))
	draw_rect(Rect2(3 * u, 3 * u, (W - 6) * u, 219 * u), Color(1.0, 0.78, 0.15, 0.45 * a), false, 6.0 * u)
	var n := int(12 * a)
	for i in n:
		var ph: float = float(i) * 1.73 + race.t * (0.9 + float(i % 5) * 0.25)
		var x: float = fposmod(float(i) * 61.0 + race.t * (60.0 + float(i % 3) * 35.0) * (1.0 if i % 2 == 0 else -1.0), W + 40.0) - 20.0
		var y: float = 40.0 + fposmod(float(i) * 37.0, 150.0) + sin(ph * 3.1) * 14.0
		_bee_icon(Vector2(x, y) * u, 0.9 + 0.35 * float(i % 3), float(int(race.t * 30.0 + i) % 2))

# ------------------------------------------------------------------ loading screen
const LOAD_TIPS := ["Hold DRIFT into a bend, let go on blue, orange or pink sparks for a boost.",
	"In 1st place you only get traps: slime, mines and Zap Boxes.",
	"A Zap Box spins the wrong way and its question marks are upside down.",
	"Look back while holding an item to fire it behind you.",
	"A Bubble Shield blocks rockets, saws, Zap Boxes and bees.",
	"Hit the dash panels at the foot of a hill to fly up it.",
	"Turning into a banked corner gives you extra grip."]
var load_tip := 0

## Covers the screen while the race warms up behind it.
## Under the loading screen's background: draw the big lettering, item pictures and every
## kind of shape once, a few per frame. Large letters take a while to make at 4K, and this
## way that happens now instead of in the middle of a race.
func _draw_ahead(n: int) -> void:
	var cx := W * 0.5
	var line := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 !?.,:'%()/-—·+"
	match n:
		1: for s in ["1st", "2nd", "3rd"]: T(s, cx, 100, 36)
		2: for s in ["4th", "5th", "6th"]: T(s, cx, 100, 36)
		3: T("SPLAT!", cx, 100, 30)
		4: T("FINISH!", cx, 100, 34)
		5: T("321GO!", cx, 100, 44)
		6: T(line, 0, 100, 9.5)
		7:
			T("WRONG WAY!", cx, 100, 16)
			T("0123456789", cx, 100, 18)
			T(line, 0, 100, 7)
		8:
			T("0123456789:.", cx, 100, 12)
			T("LAP 0123456789/", cx, 100, 15)
			T(line, 0, 100, 7.5)
			T("CARROT INCOMING!", cx, 100, 8.5)
	if n >= 2:
		draw_line(Vector2(9, 9), Vector2(60, 40), Color.WHITE, 3.0)
		draw_arc(Vector2(50, 50), 20, 0, 5, 24, Color.WHITE, 4.0)
		draw_rect(Rect2(9, 9, 50, 50), Color.RED, false, 6.0)
		draw_rect(Rect2(9, 9, 50, 50), Color.RED)
		RR(20, 20, 30, 30, Color(1, 1, 1, 0.3), Color.WHITE, 2.0)
		icon(race.ITEMS[n % race.ITEMS.size()], 60, 60, 30)
		_draw_minimap(Vector2(20, 80), 64.0)
		_bee_icon(Vector2(90, 90), 2.0)

func _draw_loading() -> void:
	_draw_ahead(race.load_f)
	var th: Dictionary = Tracks.THEMES[race.map_idx]
	draw_rect(Rect2(0, 0, W * u, 225.0 * u), Color("1a1023"))
	# soft stripes in the track's sky colour
	var sky := Tracks.col(th, "sky_top")
	for i in 7:
		var x := fposmod(i * 70.0 + race.t * 25.0, W + 140.0) - 100.0
		draw_colored_polygon(PackedVector2Array([Vector2(x, 0) * u, Vector2(x + 28, 0) * u, Vector2(x - 32, 225) * u, Vector2(x - 60, 225) * u]), Color(sky.r, sky.g, sky.b, 0.1))
	T(String(th.name), W * 0.5, 84, 30, HORIZONTAL_ALIGNMENT_CENTER, YELLOW)
	T("%s  ·  %d lap%s" % [race.SPEED_NAME[race.speed_class], race.laps, "" if race.laps == 1 else "s"], W * 0.5, 104, 10, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)
	# progress bar
	var bw := 170.0
	var bx := W * 0.5 - bw * 0.5
	var pr: float = race.load_progress()
	draw_rect(Rect2((bx - 2) * u, 126 * u, (bw + 4) * u, 14 * u), INKC)
	draw_rect(Rect2(bx * u, 128 * u, bw * u, 10 * u), Color(1, 1, 1, 0.14))
	draw_rect(Rect2(bx * u, 128 * u, bw * pr * u, 10 * u), Color("ff4f8b"))
	draw_rect(Rect2(bx * u, 128 * u, bw * pr * u, 3.5 * u), Color("ff8fb5"))
	T("Getting the race ready...", W * 0.5, 152, 8, HORIZONTAL_ALIGNMENT_CENTER, Color(1, 1, 1, 0.8))
	T("TIP: " + LOAD_TIPS[load_tip % LOAD_TIPS.size()], W * 0.5, 196, 8, HORIZONTAL_ALIGNMENT_CENTER, Color("ffd2a0"))

# ------------------------------------------------------------------ start meter
## Phone start boost: during the countdown a meter swings back and forth.
## Tap it once; the closer to the middle of the green, the bigger the boost at GO.
var sm_on := false
var sm_t := 0.0
var sm_pos := 0.5
var sm_locked := false
var sm_tier := -1           # -1 no tap, 0 weak, 1 good, 2 great, 3 perfect
var sm_flash := 0.0
const SM_NAMES := ["Weak start", "Good start!", "Great start!", "PERFECT START!"]
const SM_BOOST := [0.4, 0.8, 1.2, 1.6]
const SM_COL := [Color("ff8a6e"), Color("ffe36e"), Color("8ef07a"), Color("7fd6ff")]

func start_meter_reset() -> void:
	sm_on = (touch_mode and not Pad.on) or OS.has_environment("STARTMETER")
	sm_t = randf() * 2.0
	sm_locked = false
	sm_tier = -1
	sm_flash = 0.0

func start_meter_tick(dt: float) -> void:
	if not sm_on:
		return
	if not sm_locked:
		sm_t += dt
		sm_pos = 0.5 + 0.5 * sin(sm_t * TAU * 0.95)
	sm_flash = maxf(0.0, sm_flash - dt)

func start_meter_tap() -> void:
	sm_locked = true
	var off := absf(sm_pos - 0.5)
	sm_tier = 3 if off < 0.06 else (2 if off < 0.16 else (1 if off < 0.3 else 0))
	sm_flash = 0.6
	Sfx.play("pick", 0.5 + 0.2 * sm_tier)

## Boost (seconds) earned by the tap, or 0 if the player never tapped.
func start_meter_boost() -> float:
	return SM_BOOST[sm_tier] if sm_tier >= 0 else 0.0

func _meter_rect() -> Rect2:
	return Rect2(W * 0.5 - 95, 132, 190, 52)

func _in_meter(p: Vector2) -> bool:
	return _meter_rect().grow(14).has_point(p)

func _draw_start_meter() -> void:
	if not sm_on or race.state != "countdown":
		return
	var r := _meter_rect()
	draw_rect(Rect2(r.position * u, r.size * u), Color(0.12, 0.05, 0.16, 0.78))
	draw_rect(Rect2(r.position * u, r.size * u), Color(1, 1, 1, 0.5), false, 1.5 * u)
	var bx := r.position.x + 10
	var bw := r.size.x - 20
	var by := r.position.y + 22
	var bh := 13.0
	# zones: red | yellow | green | blue (perfect) | green | yellow | red
	var zones := [[0.0, 0.2, Color("e2475e")], [0.2, 0.34, Color("f2c94c")], [0.34, 0.44, Color("6fd16b")], [0.44, 0.56, Color("5ec8ff")],
		[0.56, 0.66, Color("6fd16b")], [0.66, 0.8, Color("f2c94c")], [0.8, 1.0, Color("e2475e")]]
	for z in zones:
		draw_rect(Rect2((bx + bw * z[0]) * u, by * u, bw * (z[1] - z[0]) * u, bh * u), z[2])
	draw_rect(Rect2(bx * u, by * u, bw * u, bh * u), INKC, false, 1.5 * u)
	var mx := bx + bw * sm_pos
	var pts := PackedVector2Array([Vector2(mx - 5, by - 6) * u, Vector2(mx + 5, by - 6) * u, Vector2(mx, by + 2) * u])
	draw_colored_polygon(pts, Color.WHITE)
	draw_rect(Rect2((mx - 1.2) * u, (by - 1) * u, 2.4 * u, (bh + 2) * u), Color.WHITE)
	if sm_locked:
		T(SM_NAMES[sm_tier], W * 0.5, r.position.y + 13, 9, HORIZONTAL_ALIGNMENT_CENTER, SM_COL[sm_tier])
	else:
		T("TAP IN THE BLUE FOR A BOOST!", W * 0.5, r.position.y + 13, 7, HORIZONTAL_ALIGNMENT_CENTER, Color.WHITE)

func _draw() -> void:
	var vs := get_viewport_rect().size
	u = vs.y / 225.0
	W = vs.x / u
	if race.state == "loading":
		_draw_loading()
		return
	# screen blood
	for s in screen_blood:
		var a := clampf(s.life / 1.2, 0.0, 1.0) * 0.88
		var col := Color(0.59, 0.0, 0.05, a)
		C(s.x, s.y, s.r, col)
		for b in s.blobs:
			C(s.x + b.x, s.y + b.y, b.z, col)
		for d in s.drips:
			var l := minf(d.len, 60.0)
			draw_rect(Rect2((s.x + d.dx - d.w / 2.0) * u, s.y * u, d.w * u, l * u), col)
			C(s.x + d.dx, s.y + l, d.w * 0.75, col)
		C(s.x - s.r * 0.2, s.y - s.r * 0.2, s.r * 0.55, Color(0.35, 0.0, 0.03, a * 0.6))
	_draw_swarm()
	if race.zap_flash > 0.0:
		var za: float = race.zap_flash * (0.6 + 0.4 * sin(race.t * 60.0))
		draw_rect(Rect2(0, 0, W * u, 225.0 * u), Color(0.5, 0.85, 1.0, za * 0.18))
		draw_rect(Rect2(4 * u, 4 * u, (W - 8) * u, 217 * u), Color(0.55, 0.9, 1.0, za * 0.6), false, 5.0 * u)
	if race.hit_flash > 0.0:
		var fc := Color(0.8, 0.0, 0.08) if race.gore_level > 0 else Color(1.0, 0.9, 0.43)
		for i in 6:
			var inset := i * 6.0
			draw_rect(Rect2(inset * u, inset * u, (W - inset * 2.0) * u, (225.0 - inset * 2.0) * u), Color(fc, race.hit_flash * 0.18), false, 6.0 * u)
	if race.state == "menu" or race.player == null:
		return
	var P: Kart = race.player
	var CX := W / 2.0
	var RX := W - 10.0
	T("LAP %d/%d" % [clampi(P.lap + 1, 1, race.laps), race.laps], 10, 20, 15)
	T(fmt(0.0 if race.state == "countdown" else (P.finish_time if P.finished else race.race_time)), 10, 36, 12, HORIZONTAL_ALIGNMENT_LEFT, YELLOW)
	if P.last_lap >= 0.0:
		T("last %s · best %s" % [fmt(P.last_lap), fmt(P.best_lap)], 10, 47, 7)
	if race.mode == "tt":
		var rec: float = race.record_for(race.map_idx)
		T("record " + (fmt(rec) if rec > 0.0 else "none yet"), 10, 58, 7, HORIZONTAL_ALIGNMENT_LEFT, YELLOW)
	elif race.mode == "gp":
		T("Grand Prix · race %d/4" % (race.gp_round + 1), 10, 58, 7, HORIZONTAL_ALIGNMENT_LEFT, YELLOW)
	for i in race.order.size():
		var k: Kart = race.order[i]
		var y: float = 62.0 + i * 11.0
		C(14, y - 3, 4.6, INKC)
		C(14, y - 3, 3.6, k.sp.fur)
		C(14, y - 3, 1.6, k.sp.kart)
		var who: String = k.sp.name
		if race.online() and k.net_owner != 0 and not k.is_player:
			who += " (%s)" % race.net.tag_of(k.net_owner)
		T("%d. %s%s" % [i + 1, who, " ☠" if (k.ko > 0.0 and not k.drown) else ""], 22, y, 7.5, HORIZONTAL_ALIGNMENT_LEFT, YELLOW if k.is_player else Color.WHITE)
	var r := P.rank + 1
	T(ordinal(r), RX, 42, 36, HORIZONTAL_ALIGNMENT_RIGHT, RANKCOL[r - 1])
	T("of %d" % race.racers.size(), RX, 54, 8, HORIZONTAL_ALIGNMENT_RIGHT)
	# item slots
	var cs := P.cur_slot()
	var rs := P.free_slot() if P.roulette > 0.0 else -1
	for si in 2:
		var act := si == (P.sel if cs < 0 else cs)
		var bs := 36.0 if act else 28.0
		var bx := CX + (21.0 if si else -21.0) - bs / 2.0
		var yy := 6.0 + (0.0 if act else 4.0)
		RR(bx, yy, bs, bs, Color(1, 0.89, 0.43, 0.28) if act else Color(1, 1, 1, 0.16), YELLOW if act else Color(1, 1, 1, 0.7), 3.0 if act else 1.8, 8)
		var it = null
		if si == rs:
			it = race.ITEMS[int(race.t * 14.0) % race.ITEMS.size()]
		elif P.items[si] != null:
			it = P.items[si]
		if it != null:
			icon(it, bx + bs / 2.0, yy + bs / 2.0, bs * 0.85)
		T(str(si + 1), bx + 3, yy + bs - 3, 6, HORIZONTAL_ALIGNMENT_LEFT, YELLOW if act else Color.WHITE)
	var ci = P.cur_item()
	if ci != null:
		var hint := "" if touch_mode or Pad.on else " · E back"
		var sw := ""
		if P.items[0] != null and P.items[1] != null:
			sw = " · tap to swap" if touch_mode else (" · D-pad up to swap" if Pad.on else " · Q swap")
		T(race.ITEM_NAME[ci] + ("" if touch_mode else (" — " + Pad.key("item") if Pad.on else " — SPACE")) + hint + sw, CX, 54, 7, HORIZONTAL_ALIGNMENT_CENTER)
	if P.shield > 0.0:
		T("shield %ds" % ceili(P.shield), CX, 64 if ci != null else 54, 7, HORIZONTAL_ALIGNMENT_CENTER, Color("9fe3ff"))
	# minimap
	_draw_minimap(Vector2(RX - 64, 62) if touch_mode else Vector2(8, 225 - 80), 64.0 if touch_mode else 72.0)
	# speed
	var spd := "%d km/h" % roundi(absf(P.speed) * 3.6)
	if touch_mode:
		T(spd, CX, 220, 10, HORIZONTAL_ALIGNMENT_CENTER, Color("ff8ad0") if P.boost > 0.0 else Color.WHITE)
	else:
		T("%d" % roundi(absf(P.speed) * 3.6), RX, 212, 18, HORIZONTAL_ALIGNMENT_RIGHT, Color("ff8ad0") if P.boost > 0.0 else Color.WHITE)
		T("km/h", RX, 220, 6, HORIZONTAL_ALIGNMENT_RIGHT)
	if P.drift_tier > 0:
		var tn: String = ["", "MINI-TURBO", "SUPER MINI-TURBO", "ULTRA MINI-TURBO!"][P.drift_tier]
		T(tn, CX if touch_mode else RX, 188, 7, HORIZONTAL_ALIGNMENT_CENTER if touch_mode else HORIZONTAL_ALIGNMENT_RIGHT, Kart.TIER_COL[P.drift_tier])
	# centre messages
	if race.state == "countdown":
		var n := ceili(race.cd)
		if n > 0 and n <= 3:
			var sc: float = 1.0 + (race.cd - floorf(race.cd)) * 0.5
			TZ(str(n), CX, 105, 44, sc, [Color("7be05a"), YELLOW, Color("ff7a8a")][n - 1])
	if race.go_t > 0.0:
		TZ("GO!", CX, 105, 44, 1.0 + (1.0 - race.go_t) * 0.45, Color("7be05a"))
	if P.ko > 0.0 and not P.drown and race.gore_level > 0:
		T("SPLAT!", CX, 110, 30, HORIZONTAL_ALIGNMENT_CENTER, Color("ff5a6e"))
	# while the big GO! is up, messages sit below it, then glide back up as it fades
	var my := 78.0 + 62.0 * clampf(race.go_t * 2.5, 0.0, 1.0)
	if warned:
		my = maxf(my, 126.0)       # below the rocket warning
	for i in race.msgs.size():
		var m: Dictionary = race.msgs[i]
		T(m.text, CX, my + i * 13, 9.5, HORIZONTAL_ALIGNMENT_CENTER, Color(m.col, clampf(m.t * 2.0, 0.0, 1.0)))
	if race.state == "race" and P.ko <= 0.0 and P.speed > 2.5:
		var tg: Vector2 = race.world.T[P.seg]
		if P.forward().dot(tg) < -0.4 and int(race.t * 3.0) % 2 == 0:
			T("WRONG WAY!", CX, 130, 16, HORIZONTAL_ALIGNMENT_CENTER, Color("ff7a8a"))
	if P.off_t > 2.5 and P.ko <= 0.0 and race.state == "race":
		T("Lost? Hang tight…" if touch_mode else ("Lost? Click the right stick" if Pad.on else "Lost? Press R"), CX, 150, 9, HORIZONTAL_ALIGNMENT_CENTER)
	if race.state == "finished":
		T("FINISH!", CX, 118, 34, HORIZONTAL_ALIGNMENT_CENTER, YELLOW)
	if Sfx.muted:
		T("muted", RX, 70, 7, HORIZONTAL_ALIGNMENT_RIGHT)
	if touch_mode:
		_draw_touch()

	_draw_start_meter()
	_draw_lock_on()

var map_key: Array = []
var map_pts := PackedVector2Array()

func _draw_minimap(o: Vector2, s: float) -> void:
	var w: WorldGen = race.world
	var sc := s / (2.0 * w.map_half)
	var lw := clampf(sc * 3.0, 0.45, 1.6)
	var c := o + Vector2(s, s) * 0.5
	# the track line only changes with the track or the window
	var mk := [w.get_instance_id(), c, sc, u]
	if mk != map_key:
		map_key = mk
		map_pts = PackedVector2Array()
		for i in range(0, w.N + 1, 4):
			map_pts.append((c + w.P[i % w.N] * sc) * u)
	var pts := map_pts
	draw_polyline(pts, Color(0.16, 0.09, 0.19, 0.75), 7.0 * u * lw)
	draw_polyline(pts, Color.WHITE, 3.5 * u * lw)
	C(c.x + w.P[0].x * sc, c.y + w.P[0].y * sc, 2.5, YELLOW)
	for p in race.projectiles:
		if p.speed > 0.0 or p.type == "fakebox":
			continue
		var q: Vector2 = c + p.pos * sc
		draw_rect(Rect2((q - Vector2(1.5, 1.5)) * u, Vector2(3, 3) * u), Color("ff3355") if p.type == "mine" else Color("7be05a"))
	var rev: Array = race.order.duplicate()
	rev.reverse()
	for k in rev:
		var kp: Vector2 = Vector2(k.ko_pos.x, k.ko_pos.z) if k.ko > 0.0 else k.pos
		var q: Vector2 = c + kp * sc
		var rr := 4.2 if k.is_player else 3.2
		C(q.x, q.y, rr + 1.0, Color.WHITE if k.is_player else INKC)
		C(q.x, q.y, rr, k.sp.kart)

func _draw_touch() -> void:
	if race.state != "race" and race.state != "countdown" and race.state != "finished":
		return
	for nm in ["brake", "drift", "item", "back", "fire"]:
		var b := _btn_pos(nm)
		var held: bool = (nm == "brake" and race.touch_brake) or (nm == "drift" and race.touch_drift) or (nm == "back" and race.touch_back)
		var base := Color(1, 0.31, 0.55, 0.5) if nm == "item" else Color(1.0, 0.55, 0.15, 0.5) if nm == "fire" else Color(0.16, 0.09, 0.19, 0.35)
		C(b.x, b.y, b.z, Color(1, 1, 1, 0.5) if held else base)
		draw_arc(Vector2(b.x, b.y) * u, b.z * u, 0, TAU, 32, Color(1, 1, 1, 0.6), 2.0 * u)
		T({"back": "LOOK", "fire": "BACK"}.get(nm, nm.to_upper()), b.x, b.y + 3.5, 9 if nm != "item" else 12, HORIZONTAL_ALIGNMENT_CENTER)
	var pb := _btn_pos("pause")
	C(pb.x, pb.y, pb.z, Color(0.16, 0.09, 0.19, 0.4))
	draw_arc(Vector2(pb.x, pb.y) * u, pb.z * u, 0, TAU, 24, Color(1, 1, 1, 0.6), 1.5 * u)
	T("II", pb.x, pb.y + 3.5, 9, HORIZONTAL_ALIGNMENT_CENTER)
	var cbp := _btn_pos("cam")
	C(cbp.x, cbp.y, cbp.z, Color(0.16, 0.09, 0.19, 0.4))
	draw_arc(Vector2(cbp.x, cbp.y) * u, cbp.z * u, 0, TAU, 24, Color(1, 1, 1, 0.6), 1.5 * u)
	T("CAM", cbp.x, cbp.y + 2.5, 6, HORIZONTAL_ALIGNMENT_CENTER)
	if joy_active:
		C(joy_origin.x, joy_origin.y, 26, Color(0.16, 0.09, 0.19, 0.25))
		draw_arc(joy_origin * u, 26 * u, 0, TAU, 32, Color(1, 1, 1, 0.45), 2.0 * u)
		C(joy_pos.x, joy_pos.y, 11, Color(1, 1, 1, 0.7))

var hud_skip := false
## Called every frame by the race. When running fast, the display only needs redrawing
## every other frame, unless something on it is moving quickly.
func refresh(dt: float) -> void:
	hud_skip = not hud_skip and dt < 0.021 and race.state == "race" and race.go_t <= 0.0 and lock_target == null and not warned and not joy_active \
		and screen_blood.is_empty() and race.hit_flash <= 0.0 and race.zap_flash <= 0.0 and race.player.swarm <= 0.0
	if not hud_skip:
		draw_dt = dt * (2.0 if skipped else 1.0)
		queue_redraw()
	skipped = hud_skip
var skipped := false
var draw_dt := 0.016

func _process(dt: float) -> void:
	if race == null or race.paused:
		return
	for s in screen_blood:
		s.life -= dt
		for d in s.drips:
			d.len += d.sp * dt
	screen_blood = screen_blood.filter(func(s): return s.life > 0.0)

# ------------------------------------------------------------------ online
var online_status: Label
var code_edit: LineEdit
var name_edit: LineEdit
var pad_target: LineEdit

func _code_box(ph: String, maxlen: int, sz: Vector2, fs: int) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = ph
	e.max_length = maxlen
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.custom_minimum_size = sz
	e.add_theme_font_size_override("font_size", fs)
	e.add_theme_stylebox_override("normal", _style(Color(1, 1, 1, 0.92), 14, Color("2a1830")))
	e.add_theme_stylebox_override("focus", _style(Color.WHITE, 14, Color("ff4f8b")))
	e.add_theme_color_override("font_color", Color("2a1830"))
	e.add_theme_color_override("font_placeholder_color", Color(0.16, 0.09, 0.19, 0.35))
	return e
var lobby_code: Label
var lobby_list: Label
var lobby_track: Label
var lobby_start: Button
var lobby_wait: Label
var lobby_host_box: Control
var lobby_status: Label
var lobby_invite: Button

func invite_link() -> String:
	var base := "https://corysyx.github.io/carnage-karts-godot/"
	if OS.has_feature("web"):
		base = str(JavaScriptBridge.eval("location.origin + location.pathname", true))
	return base + "?join=" + race.net.code

func _copy_invite() -> void:
	var link := invite_link()
	Sfx.play("pick", 0.5)
	if OS.has_feature("web"):
		# share sheet on phones, clipboard elsewhere
		JavaScriptBridge.eval("(function(u){if(navigator.share){navigator.share({title:'Carnage Karts',text:'Race me in Carnage Karts!',url:u}).catch(function(){});}else if(navigator.clipboard){navigator.clipboard.writeText(u);}})(" + JSON.stringify(link) + ")", true)
	else:
		DisplayServer.clipboard_set(link)
	lobby_invite.text = "Link ready!"
	get_tree().create_timer(2.0).timeout.connect(func(): lobby_invite.text = "Copy invite link")

func _build_online() -> void:
	var o := _overlay()
	screens["online"] = o
	var vb: VBoxContainer = o.get_meta("vb")
	vb.add_theme_constant_override("separation", 8)
	vb.add_child(_label("Play Online", 46, YELLOW, 14))
	vb.add_child(_label("Race your friends: one hosts, the rest join with the code. AI fills empty places.", 15, Color.WHITE, 5))
	var nr := _hbox(10)
	nr.add_child(_label("Your name", 20, Color.WHITE, 6))
	name_edit = _code_box("tap to type", 12, Vector2(250, 46), 24)
	name_edit.text = race.net.my_typed_name() if race.net else ""
	name_edit.text_changed.connect(func(t: String):
		race.settings.set_value("online", "name", Net.clean_name(t))
		race.settings.save("user://settings.cfg"))
	name_edit.focus_entered.connect(func(): pad_target = name_edit)
	nr.add_child(name_edit)
	vb.add_child(nr)
	var host := _button("Host a game", Color("ff4f8b"), 26)
	host.custom_minimum_size = Vector2(280, 52)
	host.pressed.connect(func():
		Sfx.play("pick", 0.5)
		race.net.host()
		show_screen("lobby"))
	var cc := CenterContainer.new()
	cc.add_child(host)
	vb.add_child(cc)
	var hb := _hbox(10)
	code_edit = _code_box("CODE", 4, Vector2(170, 52), 30)
	code_edit.text_changed.connect(func(t: String):
		var up := t.to_upper()
		if up != t:
			var c := code_edit.caret_column
			code_edit.text = up
			code_edit.caret_column = c)
	code_edit.focus_entered.connect(func(): pad_target = code_edit)
	code_edit.text_submitted.connect(func(_t): _do_join())
	var join := _button("Join", Color("38b6a3"), 26)
	join.custom_minimum_size = Vector2(130, 52)
	join.pressed.connect(_do_join)
	hb.add_child(code_edit)
	hb.add_child(join)
	vb.add_child(hb)
	# on-screen letter pad: phone browsers don't open their keyboard for the game
	var pad := GridContainer.new()
	pad.columns = 10
	pad.add_theme_constant_override("h_separation", 5)
	pad.add_theme_constant_override("v_separation", 4)
	var keys: Array = Array("1234567890ABCDEFGHIJKLMNOPQRSTUVWXYZ".split("")) + ["Space", "←"]
	for ch in keys:
		var kb := _button(ch, Color(1, 1, 1, 0.18) if ch != "←" else Color("ff4f6e"), 18 if ch != "Space" else 13)
		kb.custom_minimum_size = Vector2(52, 34)
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb: StyleBoxFlat = kb.get_theme_stylebox(st).duplicate()
			sb.content_margin_top = 2
			sb.content_margin_bottom = 2
			kb.add_theme_stylebox_override(st, sb)
		kb.focus_mode = Control.FOCUS_NONE
		letter_keys.append(kb)
		var c: String = ch
		kb.pressed.connect(func():
			Sfx.play("get", 0.3)
			var e: LineEdit = pad_target if pad_target else code_edit
			if c == "←":
				e.text = e.text.substr(0, maxi(0, e.text.length() - 1))
			elif e.text.length() < e.max_length:
				if c == "Space":
					if e == name_edit and e.text != "":
						e.text += " "
				else:
					e.text += c
			e.caret_column = e.text.length()
			e.text_changed.emit(e.text))
		pad.add_child(kb)
	var padc := CenterContainer.new()
	padc.add_child(pad)
	vb.add_child(padc)
	online_status = _label("", 18, Color("ffd2a0"), 5)
	online_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	online_status.custom_minimum_size = Vector2(620, 0)
	vb.add_child(online_status)
	_back_button(vb)

func _do_join() -> void:
	if code_edit.text.strip_edges().length() < 4 and OS.has_feature("web"):
		online_status.text = "Type the 4-letter room code your friend sees."
		return
	Sfx.play("pick", 0.5)
	race.net.join(code_edit.text)
	show_screen("lobby")

func _build_lobby() -> void:
	var o := _overlay()
	screens["lobby"] = o
	var vb: VBoxContainer = o.get_meta("vb")
	lobby_code = _label("", 44, YELLOW, 14)
	vb.add_child(lobby_code)
	lobby_status = _label("", 17, Color(1, 1, 1, 0.85), 5)
	lobby_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby_status.custom_minimum_size = Vector2(640, 0)
	vb.add_child(lobby_status)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _style(Color(0, 0, 0, 0.35), 16, Color(1, 1, 1, 0.15)))
	lobby_list = _label("", 22, Color.WHITE, 6)
	lobby_list.custom_minimum_size = Vector2(360, 0)
	pc.add_child(lobby_list)
	var pcc := CenterContainer.new()
	pcc.add_child(pc)
	vb.add_child(pcc)
	var ch := _button("Change critter", Color("38b6a3"), 20)
	ch.pressed.connect(func(): Sfx.play("get", 0.4); show_screen("character"))
	lobby_invite = _button("Copy invite link", Color("f5a623"), 20)
	lobby_invite.pressed.connect(_copy_invite)
	var chc := _hbox(10)
	chc.add_child(ch)
	chc.add_child(lobby_invite)
	vb.add_child(chc)
	lobby_track = _label("", 22, Color.WHITE, 6)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 8)
	var th := _hbox(10)
	var prev := _button("◀", Color("6c5ce7"), 22)
	prev.pressed.connect(func(): _lobby_track(-1, 0))
	var nx := _button("▶", Color("6c5ce7"), 22)
	nx.pressed.connect(func(): _lobby_track(1, 0))
	var lm := _button("− lap", Color("6c5ce7"), 18)
	lm.pressed.connect(func(): _lobby_track(0, -1))
	var lp := _button("+ lap", Color("6c5ce7"), 18)
	lp.pressed.connect(func(): _lobby_track(0, 1))
	var spb := _button("Speed", Color("f5a623"), 18)
	spb.pressed.connect(func(): _lobby_track(0, 0, 1))
	th.add_child(prev)
	th.add_child(lobby_track)
	th.add_child(nx)
	th.add_child(lm)
	th.add_child(lp)
	th.add_child(spb)
	hv.add_child(th)
	lobby_host_box = hv
	vb.add_child(hv)
	lobby_wait = _label("", 22, Color.WHITE, 6)
	vb.add_child(lobby_wait)
	var hb := _hbox(12)
	var leave := _button("Leave", Color("6c5ce7"), 22)
	leave.pressed.connect(func():
		race.net.leave()
		history.clear()
		show_screen("online", false))
	lobby_start = _button("Start Race", Color("ff4f8b"), 30)
	lobby_start.custom_minimum_size = Vector2(260, 62)
	lobby_start.pressed.connect(func(): race.net.start())
	hb.add_child(leave)
	hb.add_child(lobby_start)
	vb.add_child(hb)
	race.net.lobby_changed.connect(_refresh_lobby)
	race.net.status_changed.connect(func(_t): _refresh_lobby())

func _lobby_track(dm: int, dl: int, ds := 0) -> void:
	var n: Net = race.net
	if not n.is_host:
		return
	Sfx.play("get", 0.4)
	var m := (n.lobby_map + dm + Tracks.THEMES.size()) % Tracks.THEMES.size()
	var l := clampi(n.lobby_laps + dl, 1, 5)
	n.set_track(m, l, (n.lobby_speed + ds) % 3)

func _refresh_lobby() -> void:
	if lobby_code == null:
		return
	var n: Net = race.net
	if n.active and n.lobby_map != race.map_idx and race.state == "menu" and n.players.size() > 0:
		race.load_map(n.lobby_map)
	var connected := n.ready_in_room()
	if n.is_host:
		lobby_code.text = ("Room code: " + n.code) if connected else "Opening room…"
	else:
		lobby_code.text = ("Room " + n.code) if connected else ("Joining " + n.code + "…")
	if not n.active:
		lobby_code.text = "Not connected"
	var stat := n.status
	if n.is_host and connected:
		stat = "Tell your friends to open the game, tap Play Online and type " + n.code + "." if n.players.size() < 2 else "%d players in the room." % n.players.size()
	lobby_status.text = stat
	var ids := n.players.keys()
	ids.sort()
	var lines := []
	for id in ids:
		var sp: Dictionary = Critters.SPECIES[n.players[id].sp]
		var nm: String = n.names.get(id, "")
		lines.append("%s  %s%s%s%s" % [n.name_of(id), sp.name, " (%s)" % nm if nm != "" else "", "  (host)" if id == 1 else "", "  ← you" if id == n.my_id else ""])
	var free := 6 - ids.size()
	if ids.size() > 0 and free > 0:
		lines.append("+ %d AI critter%s" % [free, "" if free == 1 else "s"])
	lobby_list.text = "\n".join(lines) if lines.size() > 0 else "…"
	var th: Dictionary = Tracks.THEMES[n.lobby_map]
	lobby_track.text = "%s · %d lap%s · %s" % [th.name, n.lobby_laps, "" if n.lobby_laps == 1 else "s", race.SPEED_NAME[n.lobby_speed]]
	lobby_host_box.visible = connected
	for c in lobby_host_box.get_child(0).get_children():
		if c is Button:
			c.visible = n.is_host
	lobby_start.visible = n.is_host and connected
	lobby_invite.visible = connected and not n.use_enet
	lobby_wait.visible = connected and not n.is_host
	lobby_wait.text = "Waiting for the host to start…"
	if online_status:
		online_status.text = "" if n.active else n.status

func on_net_status(why: String) -> void:
	if online_status:
		online_status.text = why
	if cur_screen == "lobby" or race.state == "menu":
		history.clear()
		show_screen("online", false)
		online_status.text = why
