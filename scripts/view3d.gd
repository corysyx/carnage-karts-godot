class_name View3D
extends Node
## The 3D picture. The game world is drawn into its own image (a SubViewport) and
## shown on screen by one shader that also does edge smoothing and the speed effects.
## Menus, text, the map and item icons are drawn on top at full size, so they stay
## sharp whatever the resolution.
##
## Why not Godot's own 3D scaling and MSAA: on Windows browsers both copy the depth
## buffer through the processor every frame (about 30 ms at 1080p), and reading the
## screen back for the speed effects was just as slow at 4K. This needs none of them.

enum Mode { AUTO, HIGH, MEDIUM, LOW }
const MODE_NAME := ["Auto", "High", "Medium", "Low"]
const MODE_SCALE := [1.0, 1.0, 0.7, 0.5]
## Sizes Auto moves between.
const AUTO_STEPS := [1.0, 0.85, 0.7, 0.55]
## Pixel look: about this many rows of chunky pixels.
const PIXEL_ROWS := [270.0, 360.0, 270.0, 200.0]

const TARGET_FPS := 60.0
const SLOW_AFTER := 1.5        # seconds of slow frames before Auto steps down
const GOOD_AFTER := 8.0        # seconds of good frames before it tries a step up
const MIN_GAP := 5.0           # never two changes closer together than this

var race: Node
var vp: SubViewport
var rect: ColorRect
var mat: ShaderMaterial
var layer: CanvasLayer
var mode := Mode.AUTO
var pixel := false
var smooth := true
var fixed_scale := 0.0         # tests only

# auto
var step := 0
var too_high := -1             # a step that proved too slow this race
var slow_t := 0.0
var good_t := 0.0
var since := 99.0
var avg := 1.0 / 60.0
var before_fps := 0.0          # frame rate before the first step down
var gave_up := false           # a smaller picture didn't help on this device
var changes := 0
var last_win := Vector2i.ZERO

func setup(r: Node) -> void:
	race = r
	process_mode = Node.PROCESS_MODE_ALWAYS
	var st: ConfigFile = race.settings
	mode = clampi(int(st.get_value("video", "res_mode", Mode.AUTO)), 0, 3) as Mode
	pixel = bool(st.get_value("video", "pixel", false))
	smooth = bool(st.get_value("video", "aa", true))
	vp = SubViewport.new()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.gui_disable_input = true
	vp.handle_input_locally = false
	add_child(vp)
	# the window itself draws no 3D any more, only this picture and the HUD
	get_tree().root.disable_3d = true
	layer = CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	rect = ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/view3d.gdshader")
	rect.material = mat
	layer.add_child(rect)
	mat.set_shader_parameter("view_lin", vp.get_texture())
	apply()

func scale() -> float:
	if fixed_scale > 0.0:
		return fixed_scale
	return AUTO_STEPS[step] if mode == Mode.AUTO else MODE_SCALE[mode]

func apply() -> void:
	var win := get_tree().root.size
	last_win = win
	var sz: Vector2i
	if pixel:
		# a whole number of screen pixels per chunky pixel, so they are all the same size
		var n := maxi(2, roundi(float(win.y) / PIXEL_ROWS[mode]))
		sz = Vector2i(ceili(float(win.x) / n), ceili(float(win.y) / n))
		mat.set_shader_parameter("cover", Vector2(win) / (Vector2(sz) * n))
	else:
		sz = Vector2i((Vector2(win) * scale()).round())
		mat.set_shader_parameter("cover", Vector2.ONE)
	sz = sz.max(Vector2i(64, 36))
	if vp.size != sz:
		vp.size = sz
	mat.set_shader_parameter("pixel_look", pixel)
	mat.set_shader_parameter("smooth_edges", smooth and not pixel)
	mat.set_shader_parameter("texel", Vector2.ONE / Vector2(sz))
	if race.get("hud") and race.hud and race.hud.crt:
		# keep the CRT lines in step with the chunky pixels, or the two patterns clash
		(race.hud.crt.material as ShaderMaterial).set_shader_parameter("rows", float(sz.y) if pixel else 225.0)

func set_mode(m: int) -> void:
	mode = m as Mode
	gave_up = false
	reset_auto()
	step = 0
	apply()
	_save("res_mode", m)

func set_pixel(on: bool) -> void:
	pixel = on
	apply()
	_save("pixel", on)

func set_smooth(on: bool) -> void:
	smooth = on
	apply()
	_save("aa", on)

func _save(k: String, v: Variant) -> void:
	race.settings.set_value("video", k, v)
	race.settings.save("user://settings.cfg")

## Where a point in the world lands on screen, in HUD (canvas) units.
func project(p: Vector3) -> Vector2:
	return race.cam.unproject_position(p) / Vector2(vp.size) * race.hud.get_viewport_rect().size

func reset_auto() -> void:
	too_high = -1
	slow_t = 0.0
	good_t = 0.0
	since = 0.0
	before_fps = 0.0

func _process(dt: float) -> void:
	if get_tree().root.size != last_win:
		apply()
	var racing: bool = race.state == "race" or race.state == "finished"
	if mode == Mode.AUTO and not pixel and racing and not race.paused:
		auto_tick(dt)

## Auto: watch the frame time and move one step at a time.
func auto_tick(dt: float) -> void:
	since += dt
	if dt > 0.25:
		return                 # a one-off hitch or the tab was in the background
	avg = lerpf(avg, dt, minf(1.0, dt * 4.0))
	if gave_up:
		return
	var fps := 1.0 / avg
	# Screens often jump straight from 60 to 30, so one step down may show nothing.
	# Only judge at the bottom: if even that is no faster, the picture size isn't the
	# problem, so go back to the sharp picture and leave it there.
	if step == AUTO_STEPS.size() - 1 and before_fps > 0.0 and since > 3.0:
		if fps < before_fps * 1.1 and fps < TARGET_FPS * 0.93:
			gave_up = true
			step = 0
			_changed()
			return
		before_fps = 0.0
	if fps < TARGET_FPS * 0.93:
		slow_t += dt
		good_t = 0.0
	else:
		slow_t = maxf(0.0, slow_t - dt)
		good_t += dt
	if slow_t > SLOW_AFTER and since > MIN_GAP and step < AUTO_STEPS.size() - 1:
		if good_t < 1.0:
			too_high = maxi(too_high, step)     # don't climb back to this one this race
		if before_fps <= 0.0:
			before_fps = fps
		step += 1
		_changed()
	elif good_t > GOOD_AFTER and since > MIN_GAP and step > 0 and step - 1 > too_high:
		step -= 1
		_changed()

func _changed() -> void:
	since = 0.0
	slow_t = 0.0
	good_t = 0.0
	changes += 1
	apply()
