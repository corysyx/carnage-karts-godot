class_name Pad
extends Node
## Joypad support: in-race controls, menu navigation and "which controls are in use".
## Button names are positions, so Xbox, PlayStation and Switch pads all feel the same.

## True while the joypad is the last thing the player used.
static var on := false
## The pad being used (-1 = none yet).
static var device := -1
static var kind := "xbox"

const NAMES := {
	"xbox": {"gas": "A", "brake": "B", "drift": "RB", "item": "LB", "back": "X", "look": "Y", "gas2": "RT", "brake2": "LT", "cam": "View", "pause": "Menu"},
	"ps": {"gas": "Cross", "brake": "Circle", "drift": "R1", "item": "L1", "back": "Square", "look": "Triangle", "gas2": "R2", "brake2": "L2", "cam": "Share", "pause": "Options"},
	"switch": {"gas": "B", "brake": "A", "drift": "R", "item": "L", "back": "Y", "look": "X", "gas2": "ZR", "brake2": "ZL", "cam": "Minus", "pause": "Plus"},
}

const BUTTONS := {
	"accelerate": [JOY_BUTTON_A], "brake": [JOY_BUTTON_B], "drift": [JOY_BUTTON_RIGHT_SHOULDER],
	"use_item": [JOY_BUTTON_LEFT_SHOULDER], "fire_back": [JOY_BUTTON_X, JOY_BUTTON_DPAD_DOWN], "look_back": [JOY_BUTTON_Y],
	"swap_item": [JOY_BUTTON_DPAD_UP], "camera": [JOY_BUTTON_BACK], "pause": [JOY_BUTTON_START],
	"respawn": [JOY_BUTTON_RIGHT_STICK], "ui_accept": [JOY_BUTTON_A],
}
const TRIGGERS := {"accelerate": JOY_AXIS_TRIGGER_RIGHT, "brake": JOY_AXIS_TRIGGER_LEFT}
const DEAD := 0.16

var race: Node
var hud: Hud

static func key(n: String) -> String:
	return NAMES[kind][n]

func setup(r: Node, h: Hud) -> void:
	race = r
	hud = h
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a: String in BUTTONS:
		for b: int in BUTTONS[a]:
			var e := InputEventJoypadButton.new()
			e.device = -1
			e.button_index = b as JoyButton
			InputMap.action_add_event(a, e)
	for a: String in TRIGGERS:
		var m := InputEventJoypadMotion.new()
		m.device = -1
		m.axis = TRIGGERS[a]
		m.axis_value = 1.0
		InputMap.action_add_event(a, m)
		InputMap.action_set_deadzone(a, 0.25)
	Input.joy_connection_changed.connect(_on_connection)

func _on_connection(dev: int, connected: bool) -> void:
	if connected:
		hud.pad_note("Joypad connected")
		return
	if dev != device:
		return
	device = -1
	if on:
		_leave()
		if DisplayServer.is_touchscreen_available():
			hud.touch_mode = true
		# don't let the kart drive on by itself
		if race.state in ["race", "countdown"] and not race.online() and not race.paused:
			race.toggle_pause()
	hud.pad_note("Joypad disconnected")

func _enter(dev: int) -> void:
	if dev != device:
		device = dev
		var n := Input.get_joy_name(dev).to_lower()
		kind = "xbox"
		for w in ["sony", "playstation", "dualsense", "dualshock", "ps3", "ps4", "ps5", "054c", "wireless controller"]:
			if w in n:
				kind = "ps"
		for w in ["nintendo", "switch", "joy-con", "057e"]:
			if w in n:
				kind = "switch"
		if "xbox" in n:
			kind = "xbox"
	if on:
		return
	on = true
	hud.release_touch()
	hud.touch_mode = false
	hud.sm_on = false          # joypads time the gas button instead of the tap meter
	hud.on_controls_changed()

func _leave() -> void:
	on = false
	hud.on_controls_changed()

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or e is InputEventJoypadMotion:
		if e is InputEventJoypadMotion and absf(e.axis_value) < 0.5:
			return
		if e is InputEventJoypadButton and not e.pressed:
			return
		_enter(e.device)
		if hud.menu_open():
			_menu(e)
	elif on and (e is InputEventScreenTouch or (e is InputEventKey and e.pressed) or (e is InputEventMouseButton and e.pressed)):
		_leave()

func _menu(e: InputEvent) -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f == null or not f.is_visible_in_tree():
		# nothing is highlighted yet: this press only brings up the highlight
		hud.focus_first()
		if not e.is_action("pause"):
			get_viewport().set_input_as_handled()
		return
	if e is InputEventJoypadButton:
		if e.button_index == JOY_BUTTON_B:
			hud.pad_back()
			get_viewport().set_input_as_handled()
		elif e.button_index == JOY_BUTTON_A and f is LineEdit:
			# jump from a text box to the on-screen letters
			hud.focus_letters()
			get_viewport().set_input_as_handled()

## -1..1 from the left stick or the d-pad.
static func steer() -> float:
	if not on or device < 0:
		return 0.0
	var v := Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
	v = 0.0 if absf(v) < DEAD else (v - signf(v) * DEAD) / (1.0 - DEAD)
	if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_LEFT):
		v = -1.0
	if Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_RIGHT):
		v = 1.0
	return clampf(v, -1.0, 1.0)

## Item aim: stick up = throw forwards, stick down = drop behind (X or d-pad down does it in one press).
static func aim() -> int:
	if device < 0:
		return 0
	var y := Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)
	if y > 0.55:
		return -1
	return 1 if y < -0.55 else 0

# ------------------------------------------------------------------ rumble
static var rumble_on := true
static var _r_until := 0        # when the current buzz ends (ms)
static var _r_level := 0.0
static var last_rumble := ""    # for tools/pad_test.gd

## Buzz for something that happened to the player's kart. A weak buzz never cuts
## off a stronger one that is still going.
static func rumble(what: String, amount := 1.0) -> void:
	if not on or not rumble_on or device < 0:
		return
	var weak := 0.0       # the light, buzzy motor
	var strong := 0.0     # the heavy, thumping motor
	var ms := 0
	match what:
		"drift":
			weak = 0.1 + 0.05 * amount; ms = 160
		"tier":
			weak = 0.4 + 0.1 * amount; strong = 0.15; ms = 90
		"mt":
			weak = 0.4 + 0.1 * amount; strong = 0.2 + 0.12 * amount; ms = int(160 + 60 * amount)
		"pad", "boost":
			weak = 0.6; strong = 0.6; ms = 350
		"land":
			strong = clampf(0.25 + amount, 0.3, 0.8); ms = 130
		"bump":
			weak = 0.3; strong = 0.5; ms = 140
		"hit":
			weak = 0.7; strong = 0.9; ms = 350
		"zap":
			weak = 1.0; strong = 0.3; ms = 900
		"lock":            # a rocket behind you: stronger as it gets closer to striking
			weak = 0.35 + 0.5 * amount; strong = 0.15 + 0.6 * amount; ms = 110
		"counter":
			weak = 0.8; strong = 0.7; ms = 260
		"ko":
			weak = 1.0; strong = 1.0; ms = 600
	var now := Time.get_ticks_msec()
	var lv := maxf(weak, strong)
	if ms == 0 or (now < _r_until and lv <= _r_level and not (what == "drift" and _r_level < 0.3 and _r_until - now < 40)):
		return
	_r_until = now + ms
	_r_level = lv
	last_rumble = what
	if OS.has_feature("web"):
		# Godot's web build has no joypad rumble, so ask the browser directly
		JavaScriptBridge.eval("(function(){try{var g=(navigator.getGamepads()||[])[%d];var a=g&&g.vibrationActuator;if(a&&a.playEffect){var p=a.playEffect('dual-rumble',{startDelay:0,duration:%d,weakMagnitude:%.2f,strongMagnitude:%.2f});if(p&&p.catch)p.catch(function(){});}}catch(e){}})()" % [device, ms, weak, strong], true)
	else:
		Input.start_joy_vibration(device, weak, strong, ms / 1000.0)

static func stop_rumble() -> void:
	_r_until = 0
	if device < 0:
		return
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(function(){try{var g=(navigator.getGamepads()||[])[%d];var a=g&&g.vibrationActuator;if(a&&a.reset){var p=a.reset();if(p&&p.catch)p.catch(function(){});}}catch(e){}})()" % device, true)
	else:
		Input.stop_joy_vibration(device)
