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
	"xbox": {"gas": "A", "brake": "B", "drift": "RB", "item": "LB", "item2": "X", "look": "Y", "gas2": "RT", "brake2": "LT", "cam": "View", "pause": "Menu"},
	"ps": {"gas": "Cross", "brake": "Circle", "drift": "R1", "item": "L1", "item2": "Square", "look": "Triangle", "gas2": "R2", "brake2": "L2", "cam": "Share", "pause": "Options"},
	"switch": {"gas": "B", "brake": "A", "drift": "R", "item": "L", "item2": "Y", "look": "X", "gas2": "ZR", "brake2": "ZL", "cam": "Minus", "pause": "Plus"},
}

const BUTTONS := {
	"accelerate": [JOY_BUTTON_A], "brake": [JOY_BUTTON_B], "drift": [JOY_BUTTON_RIGHT_SHOULDER],
	"use_item": [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_X], "look_back": [JOY_BUTTON_Y],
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

## Item aim: stick up = throw forwards, stick or d-pad down = drop behind.
static func aim() -> int:
	if device < 0:
		return 0
	var y := Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)
	if y > 0.55 or Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN):
		return -1
	return 1 if y < -0.55 else 0
