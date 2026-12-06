class_name Kart
extends Node3D
## One racer: arcade physics, fence collision, jumps, water, laps,
## AI steering and model animation (wheels steer/spin, body rolls,
## driver leans into turns, drift slides, landing squash).

const SPD := 18.5          # top speed on road, m/s
const GRAV := 57.5
const RADIUS := 1.0

var race: Node
var world: WorldGen
var sp: Dictionary
var is_player := false
var idx := 0
var sp_idx := 0

var model: Node3D
var body: Node3D
var driver: Node3D
var head: Node3D
var wheel_fl: Node3D
var wheel_fr: Node3D
var spins: Array[Node3D] = []
var bone: Node3D
var ghost: Node3D
var blob: MeshInstance3D       # cel shadow on the ground under the kart
var shield_mesh: MeshInstance3D

var pos := Vector2()
var z := 0.0
var vz := 0.0
var on_ground := true
var a := 0.0
var speed := 0.0
var nr := Vector3()
var seg := 0
var lap := -1
var half := false
var prog := -5
var finished := false
var finish_time := -1.0
var place := 0
var ko := 0.0
var drown := false
var ko_pos := Vector3()
var spin := 0.0
var spin_a := 0.0
var invuln := 0.0
var shield := 0.0
var stun := 0.0               # Zap Box shock: no control, sparks, buzzing
var swarm := 0.0              # Beehive: seconds left (includes the swarm's flight in)
var swarm_vis := 0.0          # swarm on a kart someone else controls (visual only)
var swarm_t := 0.0
var swarm_from := Vector3.ZERO
var bees: Node3D
var boost := 0.0
var last_pad := -1
var air_n := 0
var flames: CPUParticles3D
var smoke_l: CPUParticles3D
var smoke_r: CPUParticles3D
var boost_col := Color("ffb347")   # flame colour of the current boost
var tilt_n := Vector3.UP     # smoothed ground normal the kart leans to
var pitch_v := 0.0           # nose pitch while airborne
var items: Array = [null, null]
var sel := 0
var pending := ""
var roulette := 0.0
var item_held := 0.0
var lap_start := 0.0
var last_lap := -1.0
var best_lap := -1.0
var kills := 0
var kos := 0
var off_t := 0.0
var drift_t := 0.0       # mini-turbo charge (MK8 style tiers)
var drift_dir := 0       # -1 / +1 while drifting, 0 otherwise
var drift_tier := 0      # 0 none, 1 blue, 2 orange, 3 pink
var drift_prev := false  # drift button held last frame
var hop_t := 0.0
var drift_in := 0.0      # 0 -> 1 as the kart eases into a drift         # time since the hop (direction can be chosen during it)
const TIER_AT := [0.0, 0.85, 1.9, 3.1]
const TIER_BOOST := [0.0, 0.5, 1.0, 1.6]
const TIER_COL := [Color("f4efe6"), Color("5ec8ff"), Color("ffa040"), Color("ff6fd8")]
var skill := 1.0
var skill_mul := 1.0
var lane_off := 0.0
var ai_t := 0.0
var stuck_t := 0.0
var stuck_rev := 0.0
var ai_drift := false
var mt_count := [0, 0, 0, 0]  # mini-turbos by tier (stats)
var steer_vis := 0.0
## Player steering builds up instead of snapping to full lock (digital keys,
## quick thumb flicks). Lets go quicker than it builds.
var steer_s := 0.0
## Sideways shove from bumping another kart (m/s), fades out quickly.
var nudge := Vector2.ZERO
var last_thr := 0.0
var p_start := Vector2.ZERO    # where the kart was at the start of this physics step
var ob_stuck := 0.0          # time spent pressing into a tree/rock without moving
var ob_cool := 0.0
var unstick_tries := 0
const DRIFT_IN := 0.75       # seconds to swing fully into a drift
const STEER_IN := 0.32       # seconds from straight to full lock
const STEER_OUT := 0.12      # seconds from full lock back to straight
var drift_vis := 0.0
var squash := 0.0
var rank := 0
var anim_t := 0.0
var bloody_tyres := 0.0
# online: a puppet is a kart driven on another device; we only show it
var puppet := false
var net_owner := 0            # net id of the human driving it (0 = AI)
var net_pos := Vector2()
var net_z := 0.0
var net_a := 0.0
var net_age := 0.0
var has_net := false

static func adiff(from: float, to: float) -> float:
	var d := fmod(to - from, TAU)
	if d > PI:
		d -= TAU
	elif d < -PI:
		d += TAU
	return d

func setup(r: Node, w: WorldGen, species: Dictionary, player: bool, slot: int) -> void:
	race = r
	world = w
	sp = species
	sp_idx = Critters.SPECIES.find(species)
	is_player = player
	idx = slot
	model = Critters.build(sp)
	add_child(model)
	body = model.get_node("Body")
	driver = body.get_node("Driver")
	head = driver.get_node("Head")
	wheel_fl = model.get_node("Wheels/WheelFL")
	wheel_fr = model.get_node("Wheels/WheelFR")
	for n in ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]:
		spins.append(model.get_node("Wheels/%s/Spin" % n))
	bone = Critters.build_bone()
	bone.visible = false
	add_child(bone)
	ghost = Critters.build_ghost()
	ghost.visible = false
	race.add_child(ghost)
	blob = MeshInstance3D.new()
	var bpm := PlaneMesh.new()
	bpm.size = Vector2(1, 1)
	blob.mesh = bpm
	blob.material_override = WorldGen.shadow_mat(true)
	blob.top_level = true
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blob)
	shield_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.25
	sm.height = 2.5
	shield_mesh.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.6, 0.88, 1.0, 0.28)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shield_mesh.material_override = mat
	shield_mesh.position.y = 0.75
	shield_mesh.visible = false
	_make_trails()
	add_child(shield_mesh)
	skill = 1.0 if player else [0.9, 0.94, 0.92, 0.96, 0.89][slot % 5]
	lane_off = (randf() - 0.5) * 4.0
	ai_t = randf() * 2.0

func place_on_grid(s: int, lat: float) -> void:
	var nrm := Vector2(-world.T[s].y, world.T[s].x)
	pos = world.P[s] + nrm * lat
	a = atan2(world.T[s].y, world.T[s].x)
	seg = s
	nr = world.nearest_local(pos, s, 10)
	z = world.ground(pos, nr).x
	lap = -1
	prog = -5
	sync_visual(0.0)

func forward() -> Vector2:
	return Vector2(cos(a), sin(a))

# ------------------------------------------------------------------ physics
func step(dt: float, inp: Dictionary) -> void:
	if invuln > 0.0: invuln -= dt
	if shield > 0.0: shield -= dt
	if boost > 0.0: boost -= dt
	if roulette > 0.0:
		roulette -= dt
		if roulette <= 0.0:
			roulette = 0.0
			var fs := free_slot()
			if fs >= 0:
				items[fs] = pending
				if items[sel] == null:
					sel = fs
			item_held = 0.0
			if is_player:
				Sfx.play("get")
	if ko > 0.0:
		ko -= dt
		if ko <= 0.0:
			respawn()
		return
	var thr: float = inp.thr
	last_thr = thr
	p_start = pos
	var st_raw: float = inp.steer
	var st: float = st_raw
	if is_player:
		var target := st_raw
		var building := absf(target) > absf(steer_s) and signf(target) == signf(steer_s) or absf(steer_s) < 0.001
		var rate := (1.0 / STEER_IN) if building else (1.0 / STEER_OUT)
		steer_s = move_toward(steer_s, target, rate * dt)
		# gentle at first, then the rest of the lock comes in
		st = steer_s * (0.45 + 0.55 * absf(steer_s))
	if stun > 0.0:
		stun -= dt
		thr = 0.0
		st = 0.0
		boost = 0.0
		speed *= 1.0 - 2.2 * dt
	if spin > 0.0:
		spin -= dt
		thr = 0.0
		st = 0.0
		spin_a += 16.0 * dt
		speed *= 1.0 - 2.6 * dt
		if spin <= 0.0:
			spin_a = 0.0
	var g0 := world.ground(pos, nr)
	var surf := int(g0.y)
	# slope along the kart's heading (+ uphill, - downhill)
	var slope := 0.0
	if on_ground:
		var fwd := Vector2(cos(a), sin(a))
		slope = clampf((ground_at(pos + fwd * 1.2) - ground_at(pos - fwd * 1.2)) / 2.4, -0.6, 0.6)
	var smul: float = race.speed_mul()
	var max_s := SPD * skill_mul * float(sp.spd) * smul
	# downhill lets you run faster than normal top speed, uphill holds you back
	max_s *= clampf(1.0 - slope * 0.6, 0.75, 1.3)
	if surf == 0:
		max_s *= 0.6
	elif surf == 2:
		max_s *= 0.35
	if swarm > 0.0:
		swarm -= dt
		if swarm < race.SWARM_TIME:          # arrived: bees everywhere, can't see, slow down
			max_s *= race.SWARM_SLOW
	if boost > 0.0:
		max_s *= 1.5
		if thr <= 0.0 and spin <= 0.0:
			thr = 1.0
	if thr > 0.0:
		if speed < max_s:
			speed += minf(max_s - speed, (32.5 if boost > 0.0 else 13.0 * float(sp.acc)) * smul * dt)
		else:
			speed -= minf(speed - max_s, 18.75 * dt)
	elif thr < 0.0:
		speed -= (27.5 if speed > 0.0 else 10.0) * dt
		speed = maxf(speed, -6.0)
	else:
		speed -= speed * 0.45 * dt      # rolling resistance (coasting rolls downhill)
	# gravity along the slope
	speed -= 9.8 * slope * 0.9 * dt
	# faster classes steer a touch sharper so corners stay makeable
	var hmul := 1.0 + (smul - 1.0) * 0.55
	var turn := 2.3 * float(sp.hdl) * hmul * clampf(speed / 6.25, -1.0, 1.0) * (1.0 if on_ground else 0.4)
	# banked corner: turning into the bank grips better (up to about +30%)
	var bk: float = world.bank_at(seg) if on_ground else 0.0
	var bank_grip := 1.0 + 1.6 * absf(bk) if bk * st < 0.0 or bk * float(drift_dir) < 0.0 else 1.0
	turn *= bank_grip
	_drift(dt, inp, thr, st_raw if is_player else st, surf)
	if drift_dir != 0:
		# Locked into the drift: the stick only tightens (into the turn) or
		# widens (away from it); you can never straighten out or turn the other way.
		# drift_in eases the kart into the drift over ~0.45 s instead of snapping.
		drift_in = minf(1.0, drift_in + dt / DRIFT_IN)
		# slow start, then swings round: no snap into the turn
		var e := drift_in * drift_in * (3.0 - 2.0 * drift_in)
		e *= e * (2.0 - e)
		var into := st * float(drift_dir)
		var tight := lerpf(0.3, 0.98, (into + 1.0) * 0.5)
		var drift_rate := float(drift_dir) * 2.3 * float(sp.hdl) * hmul * tight * bank_grip
		a += lerpf(st * turn, drift_rate, e) * dt
		# the back end swings out: a little sideways slide to the outside
		var outside := Vector2(sin(a), -cos(a)) * float(drift_dir)
		pos += outside * speed * 0.07 * e * dt
		steer_vis += (lerpf(st, float(drift_dir) * (0.55 + 0.35 * into), e) - steer_vis) * minf(1.0, 10.0 * dt)
	else:
		a += st * turn * dt
		steer_vis += (st - steer_vis) * minf(1.0, 10.0 * dt)
	drift_vis += ((float(drift_dir) * (0.42 + 0.12 * st * float(drift_dir))) * drift_in - drift_vis) * minf(1.0, 9.0 * dt)
	if squash > 0.0:
		squash = maxf(0.0, squash - dt * 5.0)
	# move + fences
	var np := pos + forward() * speed * dt + nudge * dt
	nudge *= exp(-7.0 * dt)
	if nudge.length_squared() < 0.0004:
		nudge = Vector2.ZERO
	ob_cool = maxf(0.0, ob_cool - dt)
	var nn := world.nearest_local(np, seg, 20)
	var klim: float = world.klim_at(int(nn.x), nn.y)
	if absf(nn.y) > klim and not world.is_open(int(nn.x), nn.y):
		var i := int(nn.x)
		var foot := world.P[i].lerp(world.P[(i + 1) % world.N], nn.z)
		var w := (np - foot).normalized()
		np = foot + w * klim
		var v := forward() * speed
		var vn := v.dot(w)
		if vn > 0.0:
			var imp := vn / maxf(1.0, absf(speed))
			if imp > 0.8:
				speed *= -0.3
				if is_player:
					Sfx.play("bump")
					race.shake = maxf(race.shake, 0.25)
					race.fx.event("bump")
			else:
				speed *= 1.0 - imp * 0.5
				var tv := v - w * vn
				if speed > 0.0:
					a += adiff(a, atan2(tv.y, tv.x)) * 0.4
				if randf() < 0.7:
					race.gore.spark(Vector3(np.x + w.x * 0.4, z + 0.3, np.y + w.y * 0.4), Color("ffe680") if randf() < 0.5 else Color.WHITE)
				if is_player and randf() < 0.12:
					Sfx.play("bump")
		nn = world.nearest_local(np, seg, 20)
	var ng := world.ground(np, nn).x
	if ng - z > 0.8:
		speed *= -0.3
	else:
		pos = np
		nr = nn
	_hit_obstacles(dt)
	_unstick(dt)
	var gg := world.ground(pos, nr)
	var gh := gg.x
	if on_ground:
		# Stay glued to the ground unless following it would need more downward
		# pull than gravity gives: only then (fast over a crest) do you launch.
		# Road shape over 2 m either side: curv < 0 is a crest. Following a crest
		# at speed v needs v^2 * curv of downward pull; more than gravity gives
		# and you take off, otherwise the wheels stay planted (no frame-rate bumps).
		var fw := Vector2(cos(a), sin(a))
		var h_f := ground_at(pos + fw * 2.0)
		var h_b := ground_at(pos - fw * 2.0)
		var curv := (h_f - 2.0 * gh + h_b) / 4.0
		var vz_slope := (h_f - h_b) / 4.0 * speed
		if speed * speed * curv < -GRAV * 1.1 and absf(speed) > 6.0:
			on_ground = false
			vz = vz_slope
			air_n += 1
		else:
			vz = vz_slope
			z = gh
	if not on_ground:
		vz -= GRAV * dt
		z += vz * dt
		if z <= gh:
			# how hard the landing is, relative to the slope you land on
			var fwd2 := Vector2(cos(a), sin(a))
			var land_slope := (ground_at(pos + fwd2 * 1.0) - ground_at(pos - fwd2 * 1.0)) / 2.0
			var impact := vz - land_slope * speed
			if impact < -10.0:
				squash = minf(1.0, -impact / 35.0)
			if is_player and impact < -8.0:
				race.fx.event("land", -impact / 45.0)
			if is_player and impact < -17.0:
				race.shake = maxf(race.shake, 0.15)
				Sfx.play("bump")
			z = gh
			on_ground = true
			vz = 0.0
	if int(gg.y) == 2 and on_ground:
		ko = 1.1
		drown = true
		ko_pos = Vector3(pos.x, z, pos.y)
		speed = 0.0
		race.gore.splash(ko_pos)
		if is_player:
			Sfx.play("splash")
			race.msg("Sploosh! Critters can't swim.", Color("9fe3ff"))
		return
	# blood on the tyres leaves red tracks
	if race.gore.blood_near(pos):
		bloody_tyres = 2.5
	if bloody_tyres > 0.0:
		bloody_tyres -= dt
		if on_ground and absf(speed) > 2.0 and randf() < 0.5:
			var side := Vector2(-sin(a), cos(a)) * 0.6
			race.gore.track(pos + side * (1.0 if randf() < 0.5 else -1.0), z, a, bloody_tyres / 2.5)
	if boost > 0.0 and randf() < 0.25:
		race.gore.spark(Vector3(pos.x, z + 0.4, pos.y) - Vector3(cos(a), 0, sin(a)) * 1.1, Color.from_hsv(randf(), 0.5, 1.0))
	if world.lat_n(int(nr.x), nr.y) > WorldGen.HALF + 1.5:
		off_t += dt
	else:
		off_t = 0.0
	if off_t > (8.0 if is_player else 3.5):
		respawn()
	_update_seg()
	# dash panels
	var pad := world.pad_at(seg, nr.y) if on_ground and world.pads.size() > 0 else -1
	if pad >= 0:
		if pad != last_pad and is_player:
			Sfx.play("boost", 1.1)
			Sfx.play("whoosh", 0.9)
			race.fx.event("pad")
		boost = maxf(boost, 1.1)
		boost_col = Color("ffd24a")
	last_pad = pad

## Mario Kart 8 style drift: press to hop, hold a direction to lock the drift,
## steer into the turn to charge faster. Sparks go blue -> orange -> pink;
## let go for a mini, super or ultra mini-turbo. Braking cancels it.
func _start_drift(st: float) -> void:
	drift_dir = 1 if st > 0.0 else -1
	drift_t = 0.0
	drift_tier = 0
	drift_in = 0.0

func _drift(dt: float, inp: Dictionary, thr: float, st: float, surf: int) -> void:
	var held: bool = inp.get("drift", false) and spin <= 0.0 and stun <= 0.0
	var pressed := held and not drift_prev
	drift_prev = held
	hop_t += dt
	if pressed and on_ground and speed > 5.0:
		# the hop
		on_ground = false
		vz = 6.0
		z += 0.02
		hop_t = 0.0
		squash = 0.35
		if absf(st) > 0.35:
			_start_drift(st)
	# Holding DRIFT without steering just drives straight; the drift starts
	# whenever you then steer, so you can hold it ready before a corner.
	if held and drift_dir == 0 and absf(st) > 0.35 and speed > 5.0:
		if on_ground and hop_t > 0.3:
			squash = 0.25      # a little bounce as the back end kicks out
		_start_drift(st)
	if drift_dir == 0:
		return
	var cancel := thr < 0.0 or speed < 4.0 or spin > 0.0 or stun > 0.0
	if not held or cancel:
		if not cancel and drift_tier > 0:
			boost = maxf(boost, TIER_BOOST[drift_tier])
			boost_col = TIER_COL[drift_tier]
			mt_count[drift_tier] += 1
			if is_player:
				Sfx.play("boost", 0.6 + 0.2 * drift_tier)
				Sfx.play("whoosh", 0.35 + 0.15 * drift_tier)
				race.fx.event("mt", drift_tier)
		drift_dir = 0
		drift_t = 0.0
		drift_tier = 0
		return
	speed *= 1.0 - 0.05 * dt
	# charge: only on the road, faster when steering into the turn
	if on_ground and surf != 0:
		var into := maxf(0.0, st * float(drift_dir))
		drift_t += dt * (1.0 + 1.1 * into)
	while drift_tier < 3 and drift_t >= TIER_AT[drift_tier + 1]:
		drift_tier += 1
		if is_player:
			Sfx.play("beep_hi" if drift_tier == 3 else "beep", 0.35)
	if on_ground and randf() < 0.85:
		var back := Vector3(cos(a), 0, sin(a)) * 0.85
		var sideways := Vector3(-sin(a), 0, cos(a)) * 0.55
		var col: Color = TIER_COL[drift_tier]
		for sgn: float in [-1.0, 1.0]:
			if drift_tier > 0 or randf() < 0.35:
				race.gore.spark(Vector3(pos.x, z + 0.12, pos.y) - back + sideways * sgn, col)

func _update_seg() -> void:
	var N := world.N
	var prev := seg
	seg = int(nr.x)
	if seg > N * 0.4 and seg < N * 0.6:
		half = true
	if prev > N * 0.75 and seg < N * 0.25:
		if lap < 0 or half:
			lap += 1
			half = false
			race.on_lap(self)
	elif prev < N * 0.25 and seg > N * 0.75:
		lap -= 1
		half = true
	prog = lap * N + seg

func respawn() -> void:
	var s := seg
	pos = world.P[s]
	nr = world.nearest_local(pos, s, 4)
	z = world.TH[s]
	vz = 0.0
	on_ground = true
	a = atan2(world.T[s].y, world.T[s].x)
	speed = 0.0
	invuln = 1.6
	ko = 0.0
	spin = 0.0
	stun = 0.0
	swarm = 0.0
	swarm_vis = 0.0
	_clear_motion_visuals()
	off_t = 0.0
	drown = false
	stuck_t = 0.0
	stuck_rev = 0.0
	bone.visible = false
	ghost.visible = false
	_set_wreck(false)
	if is_player:
		race.cam_a = a

func free_slot() -> int:
	if items[0] == null:
		return 0
	if items[1] == null:
		return 1
	return -1

func cur_slot() -> int:
	if items[sel] != null:
		return sel
	if items[1 - sel] != null:
		return 1 - sel
	return -1

func cur_item() -> Variant:
	var i := cur_slot()
	return null if i < 0 else items[i]

# ------------------------------------------------------------------ AI
func ai_input(dt: float) -> Dictionary:
	ai_t -= dt
	if ai_t <= 0.0:
		ai_t = 2.0 + randf() * 3.0
		lane_off = (randf() - 0.5) * 6.2
	var N := world.N
	var look := 6 + int(maxf(0.0, speed) * 4.0 / 14.0)
	var t := (seg + look) % N
	var lo := lane_off
	for q in [t, (t + 8) % N]:
		if world.open_side[q * 2 + 1] == 1:
			lo = minf(lo, -0.75)
		if world.open_side[q * 2] == 1:
			lo = maxf(lo, 0.75)
	var target := world.P[t] + Vector2(-world.T[t].y, world.T[t].x) * lo
	var d := adiff(a, atan2(target.y - pos.y, target.x - pos.x))
	if stuck_rev > 0.0:
		stuck_rev -= dt
		return {"thr": -1.0, "steer": -1.0 if d > 0.0 else 1.0, "drift": false}
	if absf(speed) < 1.25 and race.state != "countdown":
		stuck_t += dt
		if stuck_t > 1.0:
			stuck_t = 0.0
			stuck_rev = 0.8
	else:
		stuck_t = 0.0
	# drift through proper corners, like the player would
	var ahead := (seg + 36) % N
	var bend := adiff(atan2(world.T[seg].y, world.T[seg].x), atan2(world.T[ahead].y, world.T[ahead].x))
	if drift_dir == 0:
		ai_drift = absf(bend) > 0.7 and speed > 11.0 and d * bend > 0.0 and absf(d) < 0.6 and randf() < 0.5 * skill + 0.1
	elif absf(bend) < 0.18 or bend * float(drift_dir) < 0.0 or d * float(drift_dir) < -0.2:
		ai_drift = false
	# don't slide wide off an open (lakeside) edge
	if absf(nr.y) > 3.0 and world.is_open(int(nr.x), nr.y):
		ai_drift = false
	var sv := clampf(d * 2.4, -1.0, 1.0)
	if ai_drift and drift_dir == 0:
		sv = signf(bend)
	return {"thr": 0.0 if (absf(d) > 1.2 and speed > 10.0 and not ai_drift) else 1.0, "steer": sv, "drift": ai_drift}

# ------------------------------------------------------------------ visuals
func _set_wreck(on: bool) -> void:
	driver.visible = not on
	for m in body.get_children():
		if m is MeshInstance3D:
			var mat: ShaderMaterial = m.material_override
			if not mat.has_meta("col"):
				mat.set_meta("col", mat.get_shader_parameter("albedo"))
			mat.set_shader_parameter("albedo", Color("3d3244") if on else mat.get_meta("col"))

## Spins, drifts and leans all add their own twist to how the kart is drawn.
## A knockout cuts them off mid-way, so reset them or the kart comes back
## stuck at an angle.
func _clear_motion_visuals() -> void:
	spin_a = 0.0
	drift_dir = 0
	drift_in = 0.0
	drift_vis = 0.0
	steer_vis = 0.0
	steer_s = 0.0
	nudge = Vector2.ZERO
	ob_stuck = 0.0
	squash = 0.0
	tilt_n = Vector3.UP
	pitch_v = 0.0

## Exhaust flames for boosts and smoke/dust puffs from the back wheels. They
## emit in world space, so trails stay behind as the kart drives on.
func _make_trails() -> void:
	flames = _emitter(0.17, 36, 0.22)
	flames.position = Vector3(0, 0.48, 1.05)       # kart local: +Z is the back
	flames.direction = Vector3(0, 0.15, 1).normalized()
	flames.spread = 10.0
	flames.initial_velocity_min = 5.0
	flames.initial_velocity_max = 8.0
	flames.gravity = Vector3(0, 1.5, 0)
	flames.scale_amount_curve = _curve(1.0, 0.15)
	smoke_l = _emitter(0.25, 16, 0.65)
	smoke_r = _emitter(0.25, 16, 0.65)
	smoke_l.position = Vector3(-0.5, 0.15, 0.8)
	smoke_r.position = Vector3(0.5, 0.15, 0.8)
	for e in [smoke_l, smoke_r]:
		e.direction = Vector3(0, 0.6, 1).normalized()
		e.spread = 35.0
		e.initial_velocity_min = 0.6
		e.initial_velocity_max = 2.0
		e.gravity = Vector3(0, 1.1, 0)
		e.scale_amount_curve = _curve(0.5, 1.7)

func _emitter(radius: float, amount: int, life: float) -> CPUParticles3D:
	var e := CPUParticles3D.new()
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 6
	m.rings = 3
	e.mesh = m
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	e.material_override = mat
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.amount = amount
	e.lifetime = life
	e.local_coords = false
	e.emitting = false
	add_child(e)
	return e

static func _curve(a: float, b: float) -> Curve:
	var c := Curve.new()
	c.max_value = 2.0
	c.add_point(Vector2(0, a))
	c.add_point(Vector2(1, b))
	return c

static func _ramp(c0: Color, c1: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, c0)
	g.set_color(1, c1)
	return g

func _update_trails() -> void:
	var fx_on: bool = race.fx == null or race.fx.level > 0
	var alive := ko <= 0.0 and visible
	var boosting := boost > 0.0 and alive and fx_on
	if boosting != flames.emitting:
		flames.emitting = boosting
	if boosting:
		flames.color_ramp = _ramp(boost_col.lightened(0.35), Color(boost_col.r, boost_col.g * 0.5, boost_col.b * 0.6, 0.0))
	# drift smoke, or dirt/snow kicked up on the grass
	var surf := int(world.ground(pos, nr).y) if alive else 1
	var drifting := drift_dir != 0 and on_ground
	var dusty := surf == 0 and on_ground and absf(speed) > 5.0
	var puff := alive and fx_on and (drifting or dusty)
	if puff:
		var c := Color(0.95, 0.95, 0.97, 0.38)
		if dusty and not drifting:
			c = Tracks.col(world.theme, "grass_b").lerp(Tracks.col(world.theme, "sand"), 0.5)
			c.a = 0.5
		var g := _ramp(c, Color(c.r, c.g, c.b, 0.0))
		smoke_l.color_ramp = g
		smoke_r.color_ramp = g
	smoke_l.emitting = puff and (drifting or dusty)
	smoke_r.emitting = puff

func knock_out() -> void:
	ko = 1.9
	drown = false
	ko_pos = Vector3(pos.x, z, pos.y)
	speed = 0.0
	boost = 0.0
	drift_dir = 0
	drift_t = 0.0
	drift_tier = 0
	items = [null, null]
	roulette = 0.0
	shield = 0.0
	spin = 0.0
	stun = 0.0
	swarm = 0.0
	swarm_vis = 0.0
	_clear_motion_visuals()
	kos += 1
	_set_wreck(true)
	bone.visible = race.gore_level > 0
	bone.position = Vector3(0.1, 0.62, 0.1)
	bone.rotation = Vector3(0.2, 0.7, 0.1)
	ghost.visible = true
	ghost.global_position = ko_pos

## Trees, rocks and signs out on the run-off are solid: glance off them, or
## stop dead (and bounce back a little) if you drive straight into one.
func _hit_obstacles(dt: float) -> void:
	if world.lat_n(int(nr.x), nr.y) < WorldGen.WALL_IN:
		ob_stuck = 0.0
		return
	# push out of every tree/rock we overlap; a few passes so two close
	# trees can't trap the kart by pushing it back and forth
	var hit_n := Vector2.ZERO
	var touching := 0
	for _pass in 3:
		var moved := false
		for ob: Vector3 in world.obstacles_near(pos):
			var c := Vector2(ob.x, ob.y)
			var rr := ob.z + 0.7
			var d := pos - c
			var dl := d.length_squared()
			if dl >= rr * rr:
				continue
			var n := d.normalized() if dl > 0.0001 else -forward()
			pos = c + n * rr
			hit_n += n
			touching += 1
			moved = true
		if not moved:
			break
	if touching == 0:
		return
	# don't let a tree push us through the fence
	var nn := world.nearest_local(pos, seg, 10)
	var klim: float = world.klim_at(int(nn.x), nn.y)
	if absf(nn.y) > klim and not world.is_open(int(nn.x), nn.y):
		var i := int(nn.x)
		var foot := world.P[i].lerp(world.P[(i + 1) % world.N], nn.z)
		pos = foot + (pos - foot).normalized() * klim
	var n := hit_n.normalized() if hit_n.length_squared() > 0.0001 else -forward()
	var fwd := forward() * signf(speed + 0.0001)
	var into := -fwd.dot(n)          # 1 = head on
	var tang := Vector2(-n.y, n.x)
	if tang.dot(forward()) < 0.0:
		tang = -tang
	if into > 0.0:
		if into > 0.65 and absf(speed) > 5.0 and ob_cool <= 0.0:
			speed *= -0.25
			squash = 0.6
			ob_cool = 0.5
			if is_player:
				Sfx.play("bump")
				race.fx.event("hit")
			for _s in 4:
				race.gore.spark(Vector3(pos.x - n.x * 0.6, z + 0.4, pos.y - n.y * 0.6), Color("ffe680") if randf() < 0.5 else Color("c8b89a"))
		else:
			# glance off: lose some speed and turn along the trunk (frame-rate independent)
			speed -= speed * into * 3.0 * dt
			if speed > 0.0:
				a += adiff(a, atan2(tang.y, tang.x)) * minf(1.0, 6.0 * dt)
			if is_player and ob_cool <= 0.0:
				ob_cool = 0.35
				Sfx.play("bump", 0.6)
				race.fx.event("bump")

## Off the road, holding the gas and going nowhere (jammed in trees and rocks,
## against the fence, or at a bank too steep to climb)? After half a second,
## pop out towards the road (always clear) and point back along the track.
func _unstick(dt: float) -> void:
	if ko > 0.0 or finished or nr.x < 0:
		ob_stuck = 0.0
		return
	var off_road: bool = world.lat_n(int(nr.x), nr.y) > WorldGen.HALF - 0.5
	var real_v := pos.distance_to(p_start) / maxf(dt, 0.001)
	if off_road and last_thr != 0.0 and real_v < 1.5 and spin <= 0.0 and stun <= 0.0:
		ob_stuck += dt
	else:
		ob_stuck = maxf(0.0, ob_stuck - dt * 2.0)
	if not off_road or real_v > 4.0:
		unstick_tries = 0
	if ob_stuck < 0.5:
		return
	ob_stuck = 0.0
	var ii := int(nr.x)
	var foot := world.P[ii].lerp(world.P[(ii + 1) % world.N], nr.z)
	var to_road := (foot - pos).normalized()
	var along: Vector2 = world.T[ii]
	# try the road first, then diagonals, then along the fence either way
	for dir: Vector2 in [to_road, (to_road + along).normalized(), (to_road - along).normalized(), along, -along]:
		if _path_clear(dir):
			nudge = dir * 6.0
			var aim := (along + to_road * 0.6).normalized()
			a += adiff(a, atan2(aim.y, aim.x)) * 0.6
			if speed < 0.0:
				speed = 0.0
			unstick_tries += 1
			if is_player:
				Sfx.play("bump", 0.5)
			break
	# boxed in on every side, or still jammed after a few goes: back on the road
	if unstick_tries >= 3 or nudge.length() < 1.0:
		unstick_tries = 0
		respawn()

## True if the kart could move 2.4 m this way without hitting a tree, rock or fence.
func _path_clear(dir: Vector2) -> bool:
	for d: float in [0.8, 1.6, 2.4]:
		var q := pos + dir * d
		for ob: Vector3 in world.obstacles_near(q):
			if q.distance_to(Vector2(ob.x, ob.y)) < ob.z + 0.75:
				return false
		var nq := world.nearest_local(q, seg, 20)
		if absf(nq.y) > world.klim_at(int(nq.x), nq.y) - 0.1 and not world.is_open(int(nq.x), nq.y):
			return false
		if world.ground(q, nq).x - z > 0.8:
			return false
	return true

## Ground height at a point near this kart (road, kerb or terrain).
func ground_at(p: Vector2) -> float:
	return world.ground(p, world.nearest_local(p, seg, 6)).x

## Lean the kart to the ground under its four wheels: pitch on hills, roll
## over kerbs, verges and banks; level out gently while airborne.
func _update_tilt(dt: float) -> void:
	var target := Vector3.UP
	if on_ground and ko <= 0.0:
		var fwd := Vector2(cos(a), sin(a))
		var side := Vector2(-sin(a), cos(a))
		var hf := ground_at(pos + fwd * 0.95)
		var hb := ground_at(pos - fwd * 0.95)
		var hl := ground_at(pos + side * 0.7)
		var hr := ground_at(pos - side * 0.7)
		var along := Vector3(fwd.x * 1.9, hf - hb, fwd.y * 1.9)
		var across := Vector3(side.x * 1.4, hl - hr, side.y * 1.4)
		target = across.cross(along).normalized()
		if target.y < 0.0:
			target = -target
		pitch_v = 0.0
	else:
		# nose follows the jump: up on take-off, down as it falls
		var fwd3 := Vector3(cos(a), 0, sin(a))
		pitch_v = lerpf(pitch_v, clampf(vz * 0.025, -0.35, 0.3), minf(1.0, 6.0 * dt))
		target = (Vector3.UP - fwd3 * pitch_v).normalized()
	tilt_n = tilt_n.lerp(target, minf(1.0, (14.0 if on_ground else 5.0) * dt)).normalized()

## Bees buzzing round the kart while swarmed (they fly in from the hive first).
func _update_bees(dt: float) -> void:
	var left := maxf(swarm, swarm_vis)
	if puppet:
		swarm_vis = maxf(0.0, swarm_vis - dt)
	if left <= 0.0 or ko > 0.0:
		if bees:
			bees.visible = false
		return
	if bees == null:
		bees = Node3D.new()
		bees.top_level = true
		add_child(bees)
		var body := SphereMesh.new()
		body.radius = 0.09
		body.height = 0.15
		body.radial_segments = 6
		body.rings = 3
		var wing := BoxMesh.new()
		wing.size = Vector3(0.16, 0.01, 0.08)
		var ym := WorldGen.toon(Color("ffd23f"), false, 0.02)
		var wm := WorldGen.toon(Color(1, 1, 1, 1))
		for i in 12:
			var b := MeshInstance3D.new()
			b.mesh = body
			b.material_override = ym
			var w := MeshInstance3D.new()
			w.mesh = wing
			w.material_override = wm
			w.position = Vector3(0, 0.07, 0)
			b.add_child(w)
			bees.add_child(b)
	bees.visible = true
	swarm_t += dt
	var here := Vector3(pos.x, z + 0.9, pos.y)
	var fly := clampf(swarm_t / race.SWARM_TRAVEL, 0.0, 1.0)
	var c := swarm_from.lerp(here, fly * fly * (3.0 - 2.0 * fly)) if swarm_from != Vector3.ZERO else here
	bees.global_position = c
	var spread := lerpf(0.5, 1.3, fly)
	for i in bees.get_child_count():
		var b: Node3D = bees.get_child(i)
		var ph: float = float(i) * 2.399 + race.t * (3.0 + float(i % 4) * 0.7)
		b.position = Vector3(cos(ph) * spread * (0.7 + 0.3 * sin(ph * 1.7)), sin(ph * 2.3 + i) * 0.45 + 0.2, sin(ph) * spread)
		b.rotation.y = -ph
		b.get_child(0).scale.x = 1.0 if int(race.t * 40.0 + i) % 2 == 0 else 0.4   # wings flapping

## Keep the cel shadow on the ground, a little downwind of the sun; it
## shrinks and fades as the kart gets higher in the air.
func _place_blob(va: float, lean: Basis) -> void:
	blob.visible = true
	var gy := z
	if not on_ground and nr.x >= 0:
		gy = world.ground(pos, nr).x
	var up := clampf(z - gy, 0.0, 6.0)
	var k := 1.0 - up / 9.0
	var fall := WorldGen.sun_fall() * (0.25 + up * WorldGen.SUN_RUN)
	var yaw := Basis(Vector3.UP, atan2(-cos(va), -sin(va)))
	blob.global_transform = Transform3D((lean if on_ground else Basis.IDENTITY) * yaw * Basis.from_scale(Vector3(1.75 * k, 1, 2.5 * k)),
		Vector3(pos.x + fall.x, gy + 0.09, pos.y + fall.y))

func sync_visual(dt: float) -> void:
	anim_t += dt
	if ko > 0.0:
		blob.visible = false
		global_position = ko_pos
		visible = not drown
		if ghost.visible:
			ghost.global_position = ko_pos + Vector3(0, 1.0 + (1.9 - ko) * 3.0, 0)
			ghost.rotation.y += dt * 2.0
		return
	visible = not (invuln > 0.0 and int(anim_t * 16.0) % 2 == 1)
	global_position = Vector3(pos.x, z, pos.y)
	var va := a + spin_a + drift_vis
	_update_tilt(dt)
	var yaw := Basis(Vector3.UP, atan2(-cos(va), -sin(va)))
	var lean := Basis(Quaternion(Vector3.UP, tilt_n)) if tilt_n.dot(Vector3.UP) < 0.99999 else Basis.IDENTITY
	global_basis = lean * yaw
	_place_blob(va, lean)
	_update_bees(dt)
	var bob := sin(anim_t * 30.0 + idx) * 0.025 if (on_ground and absf(speed) > 1.0) else 0.0
	# set the whole position every frame (the stun shake must never add up,
	# or the body wanders off its wheels)
	body.position = Vector3(0.0, bob, 0.0)
	body.rotation.z = steer_vis * 0.08 * signf(speed + 0.01)
	body.scale = Vector3(1.0 + squash * 0.12, 1.0 - squash * 0.22, 1.0 + squash * 0.12)
	if stun > 0.0:
		body.position += Vector3(randf_range(-0.05, 0.05), randf_range(0.0, 0.06), randf_range(-0.05, 0.05))
		body.rotation.z += randf_range(-0.12, 0.12)
	driver.rotation.z = -steer_vis * 0.22
	head.rotation.z = -steer_vis * 0.12
	head.rotation.y = -steer_vis * 0.25
	wheel_fl.rotation.y = -steer_vis * 0.45
	wheel_fr.rotation.y = -steer_vis * 0.45
	for s in spins:
		s.rotation.x -= speed / 0.25 * dt
	shield_mesh.visible = shield > 0.0 and (shield > 2.0 or int(anim_t * 10.0) % 2 == 0)
	_update_trails()

# ------------------------------------------------------------------ online
## State sent to other players (slot first).
func net_pack() -> PackedFloat32Array:
	return PackedFloat32Array([idx, pos.x, pos.y, z, a, speed, steer_vis, drift_vis, drift_tier,
		boost, ko, 1.0 if drown else 0.0, shield, spin_a, invuln, lap, seg, prog,
		1.0 if finished else 0.0, finish_time, squash, 1.0 if on_ground else 0.0, kos, stun, swarm])

func net_apply(d: PackedFloat32Array) -> void:
	if d.size() < 23:
		return
	net_pos = Vector2(d[1], d[2])
	net_z = d[3]
	net_a = d[4]
	speed = d[5]
	steer_vis = d[6]
	drift_vis = d[7]
	drift_tier = int(d[8])
	boost = d[9]
	var nko := d[10]
	if nko > 0.0 and ko <= 0.0:
		pos = net_pos
		z = net_z
		knock_out()
		kos -= 1
	elif nko <= 0.0 and ko > 0.0:
		ko = 0.0
		bone.visible = false
		ghost.visible = false
		_set_wreck(false)
		pos = net_pos
		z = net_z
		a = net_a
	ko = nko
	drown = d[11] > 0.5
	shield = d[12]
	spin_a = d[13]
	invuln = d[14]
	lap = int(d[15])
	seg = int(d[16])
	prog = int(d[17])
	if d[18] > 0.5 and not finished:
		finished = true
		finish_time = d[19]
	squash = d[20]
	on_ground = d[21] > 0.5
	kos = int(d[22])
	if d.size() > 23:
		stun = d[23]
	if d.size() > 24:
		swarm_vis = d[24]
	net_age = 0.0
	if not has_net:
		has_net = true
		pos = net_pos
		z = net_z
		a = net_a

## Smoothly follow the latest state, predicting ahead with the kart's speed.
func net_tick(dt: float) -> void:
	net_age += dt
	if ko > 0.0:
		ko = maxf(0.0001, ko - dt)
		return
	if not has_net:
		return
	var ahead := Vector2(cos(net_a), sin(net_a)) * speed * minf(net_age, 0.25)
	var target := net_pos + ahead
	var f := 1.0 - exp(-14.0 * dt)
	if pos.distance_to(target) > 8.0:
		pos = target
	else:
		pos = pos.lerp(target, f)
	z = lerpf(z, net_z, f)
	a += adiff(a, net_a) * f
	if invuln > 0.0:
		invuln -= dt
	if shield > 0.0:
		shield -= dt
