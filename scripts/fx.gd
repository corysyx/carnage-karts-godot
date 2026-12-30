class_name Fx
extends Node
## Sense-of-speed effects for the player's view:
##  - camera: dynamic FOV, pull-back/surge, drift roll and swing, layered shake
##  - screen: zoom blur, anime speed lines, boost flash + vignette (view3d.gdshader)
##  - wind streaks: thin lines whipping past the camera at high speed
##  - wind rush sound
## Level (Settings > Speed effects): 0 off, 1 low (no blur, softer), 2 full.

const BASE_FOV := 72.0
const TIER_COL := [Color(1, 1, 1), Color("7fd6ff"), Color("ffb060"), Color("ff86e0")]

var race: Node
var level := 2
var motion_blur := true

# camera outputs read by race._follow_cam
var fov := BASE_FOV
var dist_extra := 0.0
var height_off := 0.0
var roll := 0.0
var yaw_off := 0.0
var shake_pos := Vector3.ZERO
var shake_rot := Vector3.ZERO

# event state
var kick := 0.0            # FOV punch from boosts (decays)
var surge := 0.0           # camera falls behind on a boost (decays)
var flash := 0.0
var line_boost := 0.0      # extra speed lines after a boost kicks in
var line_col := Color.WHITE
var trauma := 0.0          # event shake (decays); shake = trauma^2
var t := 0.0
var noise := FastNoiseLite.new()

var screen_on := false
var mat: ShaderMaterial
var streaks: MultiMeshInstance3D
var streak_pos: Array[Vector3] = []
const STREAKS := 30

func setup(r: Node) -> void:
	race = r
	noise.frequency = 1.0
	noise.fractal_octaves = 2
	level = int(race.settings.get_value("video", "speed_fx", 2))
	motion_blur = bool(race.settings.get_value("video", "motion_blur", true))
	mat = race.view.mat             # the speed effects are part of the shader that shows the 3D picture
	# wind streaks
	var box := BoxMesh.new()
	box.size = Vector3(0.018, 0.018, 3.2)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(1, 1, 1, 0.55)
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = STREAKS
	mm.visible_instance_count = 0
	streaks = MultiMeshInstance3D.new()
	streaks.multimesh = mm
	streaks.material_override = sm
	streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streaks.extra_cull_margin = 1000.0
	add_child(streaks)
	for i in STREAKS:
		streak_pos.append(_new_streak(randf_range(-30.0, 4.0)))

## Resting field of view for the current camera: Close is a zoomed-in
## version of the chase view, Bumper is a bit wider.
func mode_fov() -> float:
	match int(race.cam_mode):
		0: return 64.0
		3: return BASE_FOV + 8.0
	return BASE_FOV

## How strongly the speed effects play on each camera, tuned so all four feel
## about as fast: [speed zoom-out, speed lines / blur / vignette]
func mode_gain() -> Vector2:
	match int(race.cam_mode):
		0: return Vector2(1.3, 1.2)
		3: return Vector2(0.75, 0.8)
	return Vector2(1.0, 1.0)

func _screen(blur: float, lines: float, fl: float, vig: float) -> void:
	screen_on = blur + lines + fl + vig > 0.0
	mat.set_shader_parameter("blur", blur)
	mat.set_shader_parameter("lines", lines)
	mat.set_shader_parameter("line_col", line_col)
	mat.set_shader_parameter("flash", fl)
	mat.set_shader_parameter("vignette", vig)

func set_level(l: int) -> void:
	level = l
	race.settings.set_value("video", "speed_fx", l)
	race.settings.save("user://settings.cfg")

func set_blur(on: bool) -> void:
	motion_blur = on
	race.settings.set_value("video", "motion_blur", on)
	race.settings.save("user://settings.cfg")

## Something exciting happened to the player's kart.
## kind: "mt" (mini-turbo, amount = tier 1..3), "pad", "boost", "land", "hit", "bump"
func event(kind: String, amount := 1.0) -> void:
	Pad.rumble(kind, amount)
	if level == 0:
		return
	match kind:
		"mt":
			kick = maxf(kick, 5.0 + 3.0 * amount)
			surge = maxf(surge, 0.4 + 0.25 * amount)
			flash = maxf(flash, 0.12 + 0.06 * amount)
			line_boost = maxf(line_boost, 0.5 + 0.2 * amount)
			line_col = TIER_COL[clampi(int(amount), 0, 3)]
			_shake(0.25 + 0.1 * amount)
		"pad":
			kick = maxf(kick, 10.0)
			surge = maxf(surge, 1.0)
			flash = maxf(flash, 0.25)
			line_boost = maxf(line_boost, 1.0)
			line_col = Color("ffd24a")
			_shake(0.45)
		"boost":
			kick = maxf(kick, 11.0)
			surge = maxf(surge, 1.1)
			flash = maxf(flash, 0.28)
			line_boost = maxf(line_boost, 1.0)
			line_col = Color("ffffff")
			_shake(0.4)
		"land":
			_shake(clampf(amount, 0.1, 0.5))
		"hit":
			_shake(0.8)
		"bump":
			_shake(0.3)

func _shake(a: float) -> void:
	trauma = clampf(maxf(trauma, a), 0.0, 1.0)

func _new_streak(z: float) -> Vector3:
	# somewhere around the edges of the view, never right in front of the camera
	var ang := randf() * TAU
	var rad := randf_range(2.2, 6.5)
	return Vector3(cos(ang) * rad * 1.4, sin(ang) * rad * 0.6 + 0.6, z)

## Loading screen: draw a few wind streaks once so they are ready.
func warm(n: int) -> void:
	var mm := streaks.multimesh
	mm.visible_instance_count = 3 if n >= 3 and n < 9 else 0
	for i in 3:
		mm.set_instance_transform(i, Transform3D(race.cam.global_basis, race.cam.global_position + race.cam.global_basis * Vector3(i - 1, 0, -6)))

func update(dt: float) -> void:
	t += dt
	var p: Kart = race.player
	var racing: bool = race.state in ["race", "finished", "countdown"] and p != null
	if not racing or level == 0:
		fov = lerpf(fov, mode_fov() if racing else BASE_FOV, minf(1.0, 4.0 * dt))
		dist_extra = 0.0
		height_off = 0.0
		roll = 0.0
		yaw_off = 0.0
		shake_pos = Vector3.ZERO
		shake_rot = Vector3.ZERO
		if screen_on:
			_screen(0.0, 0.0, 0.0, 0.0)
		streaks.multimesh.visible_instance_count = 0
		Sfx.wind_update(0.0)
		if race.cam:
			race.cam.fov = fov
		return
	var lite := level == 1
	var top: float = Kart.SPD * race.speed_mul()
	var s := clampf(p.speed / top, 0.0, 1.6) if p.ko <= 0.0 else 0.0
	var boosting := p.boost > 0.0 and p.ko <= 0.0
	var drifting := p.drift_dir != 0
	# --- FOV: widens with speed, punches out on boosts, a touch more while drifting
	kick = maxf(0.0, kick - dt * 9.0)
	var base: float = mode_fov()
	# each camera has its own strength (see mode_gain)
	var gain := mode_gain()
	var k := gain.x
	var target := base + (13.0 * pow(minf(s, 1.3), 1.5) + (4.0 if boosting else 0.0) + (2.5 if drifting else 0.0) + kick) * k
	if lite:
		target = base + (target - base) * 0.6
	fov = lerpf(fov, minf(target, base + 24.0 * k), minf(1.0, 6.0 * dt))
	race.cam.fov = fov
	# --- camera distance/height: lower and further back at speed, surge on boosts
	surge = maxf(0.0, surge - dt * 2.4)
	dist_extra = lerpf(dist_extra, 0.8 * minf(s, 1.3) + surge, minf(1.0, 5.0 * dt))
	height_off = lerpf(height_off, -0.35 * minf(s, 1.2), minf(1.0, 4.0 * dt))
	# --- drift: roll into the turn and swing out to see more of the corner
	var r_target := -p.drift_vis * 0.16 if drifting else 0.0
	roll = lerpf(roll, r_target, minf(1.0, 6.0 * dt))
	yaw_off = lerpf(yaw_off, -float(p.drift_dir) * 0.1 * p.drift_in if drifting else 0.0, minf(1.0, 4.0 * dt))
	# --- shake: events (trauma) + rumble near top speed / on grass
	trauma = maxf(0.0, trauma - dt * 1.6)
	var rumble := 0.0
	if p.on_ground and p.ko <= 0.0:
		rumble = maxf(0.0, s - 0.85) * 0.25
		var g: Vector2 = race.world.ground(p.pos, p.nr)
		if int(g.y) == 0 and s > 0.25:
			rumble += 0.12 * s
	var sh: float = trauma * trauma + rumble * rumble * 4.0 + float(race.shake) * 0.5
	if lite:
		sh *= 0.5
	var nt := t * 28.0
	shake_pos = Vector3(noise.get_noise_2d(nt, 0.0), noise.get_noise_2d(0.0, nt), 0.0) * sh * 0.45
	shake_rot = Vector3(noise.get_noise_2d(nt, 50.0), noise.get_noise_2d(50.0, nt), noise.get_noise_2d(nt, nt)) * sh * 0.05
	# --- screen effects
	flash = maxf(0.0, flash - dt * 2.5)
	line_boost = maxf(0.0, line_boost - dt * 1.2)
	var lines := 0.0
	if boosting:
		lines = 0.4 + 0.4 * line_boost
	lines = maxf(lines, maxf(0.0, s - 1.05) * 1.5)
	if not boosting and line_boost <= 0.0:
		line_col = Color.WHITE
	var blur := 0.0
	if motion_blur and not lite:
		blur = clampf((s - 0.5) * 0.6, 0.0, 0.3) + (0.18 if boosting else 0.0)
	if lite:
		lines *= 0.6
	lines *= gain.y
	blur = minf(blur * gain.y, 0.5)
	var vig := (clampf((s - 0.7) * 0.6, 0.0, 0.25) + (0.15 if boosting else 0.0)) * gain.y
	var any := blur > 0.01 or lines > 0.01 or flash > 0.01 or vig > 0.01
	if any:
		_screen(blur, lines, flash, vig)
	elif screen_on:
		_screen(0.0, 0.0, 0.0, 0.0)
	# --- wind streaks around the camera
	var wind := clampf((s - 0.6) * 2.0, 0.0, 1.0)
	if boosting:
		wind = 1.0
	if lite:
		wind *= 0.5
	var count := int(STREAKS * wind)
	var mm := streaks.multimesh
	mm.visible_instance_count = count
	if count > 0:
		var cb: Basis = race.cam.global_basis
		var co: Vector3 = race.cam.global_position
		var flow: float = maxf(p.speed, 8.0) * 1.7 * dt
		for i in count:
			var q := streak_pos[i]
			q.z += flow
			if q.z > 4.0:
				q = _new_streak(randf_range(-32.0, -18.0))
			streak_pos[i] = q
			mm.set_instance_transform(i, Transform3D(cb, co + cb * q))
	Sfx.wind_update(clampf((s - 0.55) * 1.6, 0.0, 1.0) + (0.4 if boosting else 0.0))
