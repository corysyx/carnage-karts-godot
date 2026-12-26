class_name WorldGen
extends Node3D
## Builds the whole course procedurally from a seed: spline track, terrain,
## road with kerbs, wooden picket fences, lakes (with open edges along big
## lakes), trees and distant scenery. Also answers "how high is the ground
## here?" and "how far from the road centre am I?" for the physics.

const HALF := 5.5        # half road width (asphalt + kerb)
const KERB := 0.7
const WALL_IN := 6.75    # edge of grass verge
const FENCE := 7.1       # fence line
const WALL_OUT := 7.5
const BLEND := 7.0
const WATER := 1.5
const KLIM := 6.25       # kart centre can't go further from the road centre than this where there's a fence
const SPACING := 0.5
const BK := 8.0

var N := 0
var P := PackedVector2Array()      # track centre (x, z)
var TH := PackedFloat32Array()     # road height
var T := PackedVector2Array()      # unit tangent
var open_side := PackedByteArray() # N*2: 1 = no fence on that side (beside a big lake)
var box_spots: Array[Vector3] = []
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var gn := 0
var hgrid := PackedFloat32Array()
var buckets := {}
var rng := RandomNumberGenerator.new()
var theme: Dictionary = Tracks.THEMES[0]
var seed_v := 0
var ext_x := 84.0        # terrain half-size (x)
var ext_z := 84.0        # terrain half-size (z)
var grid := 1.5
var gnx := 0
var map_half := 60.0     # half-size of the track bounds (minimap)
var rock_h := 14.0
var snow_h := 19.0
# hand-traced layouts
var lay: Dictionary = {}
var lay_c := Vector2.ZERO
var lay_s := 1.0
var forest := PackedVector2Array()
var lake_c := Vector2.ZERO
var lake_r := Vector2.ONE
const FCELL := 6.0
var fnx := 0
var fnz := 0
var f_road := PackedFloat32Array()
var f_dist := PackedFloat32Array()
var f_out := PackedFloat32Array()

const TOON := preload("res://shaders/toon.gdshader")
const OUTLINE := preload("res://shaders/outline.gdshader")

# ------------------------------------------------------------------ materials
static func toon(col: Color, flat := false, outline := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("flat_shading", flat)
	if outline > 0.0:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		o.set_shader_parameter("width", outline)
		m.next_pass = o
	return m

# ------------------------------------------------------------------ build
func _c(key: String) -> Color:
	return Tracks.col(theme, key)

func _setup_noise(th: Dictionary) -> void:
	theme = th
	seed_v = int(th.seed)
	rng.seed = seed_v
	noise.seed = seed_v
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.014
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	detail.seed = seed_v + 7
	detail.frequency = 0.09
	lay = th.get("layout", {})

func _px(v: Vector2) -> Vector2:
	return (v - lay_c) * lay_s

func build(th: Dictionary) -> void:
	_setup_noise(th)
	_gen_track()
	_build_field()
	_gen_widths()
	_gen_open_sides()
	_gen_banks()
	_gen_runoff()
	_build_hgrid()
	_place_runoff_rocks()
	_compute_sign_spots()
	_place_trees()
	_build_terrain()
	_build_road()
	_build_fences()
	_build_water()
	_build_trees()
	_build_pads()
	_build_roadside()
	_build_scenery()
	_plug_obstacle_gaps()
	var fracs: Array = [0.16, 0.4, 0.62, 0.84] if N * SPACING < 600.0 else [0.12, 0.27, 0.43, 0.58, 0.73, 0.88]
	for f: float in fracs:
		var k := int(f * N)
		var nrm := Vector2(-T[k].y, T[k].x)
		var spread := 1.0 + xw[k] / (HALF - KERB)
		for off: float in [-3.4, -1.1, 1.1, 3.4]:
			var q := P[k] + nrm * off * spread
			box_spots.append(Vector3(q.x, road_y(k, off * spread), q.y))

# ------------------------------------------------------------------ wide sections
## Extra half-width per sample (0 on normal road). Everything beside the road
## (kerb, verge, fence, run-off) is measured from the widened edge.
var xw := PackedFloat32Array()
const BASE_XW := 1.5          # every road is this much wider each side than HALF
const WIDE_MAX := 2.6         # extra on the extra-wide stretches
const XW_MAX := BASE_XW + WIDE_MAX

func half_ex(idx: int) -> float:
	return xw[idx] if not xw.is_empty() else 0.0

## Lateral distance measured as if the road here were normal width.
func lat_n(idx: int, lat: float) -> float:
	return absf(lat) - half_ex(idx)

func _gen_widths() -> void:
	xw.resize(N)
	xw.fill(0.0)
	var r2 := RandomNumberGenerator.new()
	r2.seed = seed_v * 53 + 11
	# where another stretch of track runs close by, keep the road normal width
	var tight := PackedByteArray()
	tight.resize(N)
	for k in range(0, N, 2):
		var nrm := Vector2(-T[k].y, T[k].x)
		var bad := false
		for sd: float in [-1.0, 1.0]:
			for d: float in [8.0, 11.0, 14.0]:
				var ng := nearest_global(P[k] + nrm * sd * (d + BASE_XW), 6.0)
				if ng.x >= 0:
					var gap := absi(int(ng.x) - k)
					if mini(gap, N - gap) > 40:
						bad = true
		if bad:
			for q in range(-70, 71):
				tight[(k + q + N) % N] = 1
	var want := PackedFloat32Array()
	want.resize(N)
	want.fill(0.0)
	var k0 := 70
	var made := 0
	while k0 < N - 160:
		var ln := r2.randi_range(110, 190)
		if r2.randf() < 0.4 and made < 3:
			var w := r2.randf_range(1.8, WIDE_MAX)
			for k in range(k0, mini(k0 + ln, N - 90)):
				if tight[k] == 0:
					want[k] = w
			made += 1
			k0 += ln + r2.randi_range(120, 260)
		else:
			k0 += ln
	# smooth ramps in and out (about 25 m)
	for _p in 4:
		var o := PackedFloat32Array()
		o.resize(N)
		for k in N:
			var acc := 0.0
			for q in range(-14, 15):
				acc += want[(k + q + N) % N]
			o[k] = acc / 29.0
		want = o
	for k in N:
		xw[k] = want[k] if tight[k] == 0 else 0.0
	for k in range(-50, 51):
		xw[(k + N) % N] = 0.0          # start/finish: no extra-wide stretch
	for k in N:
		xw[k] += BASE_XW

# ------------------------------------------------------------------ banked turns
## Cross slope per sample: road height = TH + bank * lateral (clamped at the
## road edge, so the verge and grass stay level with the edge).
var bank := PackedFloat32Array()
var banked_corners := 0
const BANK_MAX := 0.19         # about 11 degrees

func _gen_banks() -> void:
	bank.resize(N)
	bank.fill(0.0)
	var r2 := RandomNumberGenerator.new()
	r2.seed = seed_v * 71 + 5
	var turn := PackedFloat32Array()
	turn.resize(N)
	for k in N:
		turn[k] = T[(k - 10 + N) % N].angle_to(T[(k + 10) % N])
	var want := PackedFloat32Array()
	want.resize(N)
	want.fill(0.0)
	# find each bend: a run of samples turning the same way
	var bt: float = theme.get("bank_turn", 0.3)      # how sharp a bend must be to get banked
	var k := 0
	while k < N:
		if absf(turn[k]) > bt:
			var sg := signf(turn[k])
			var e := k
			var peak := 0.0
			while e < N and absf(turn[e]) > bt * 0.73 and signf(turn[e]) == sg:
				peak = maxf(peak, absf(turn[e]))
				e += 1
			var near_start := mini(k, N - k) < 60 or mini(e, N - e) < 60
			var lake := false
			for q in range(k, e):
				# outside of the bend beside open water: leave it flat
				if open_side[q * 2 + (0 if sg > 0.0 else 1)] == 1:
					lake = true
					break
			if e - k >= 16 and not near_start and not lake and r2.randf() < 0.55:
				var amt := clampf(peak * 0.28 * (0.3 / bt), 0.09, BANK_MAX)
				for q in range(k - 10, e + 10):
					# positive turn bends towards +lat, so the outside is -lat:
					# raise it by sloping the road down towards +lat
					want[(q + N) % N] = -sg * amt
				banked_corners += 1
			k = e
		k += 1
	# ease in and out along the track
	var ease: int = theme.get("bank_ease", 12)
	for _p in 4:
		var o := PackedFloat32Array()
		o.resize(N)
		for q in N:
			var acc := 0.0
			for d in range(-ease, ease + 1):
				acc += want[(q + d + N) % N]
			o[q] = acc / float(2 * ease + 1)
		want = o
	for q in range(-50, 51):
		want[(q + N) % N] = 0.0
	bank = want

## Height added by the bank at this lateral offset (flat beyond the road edge).
func bank_off(idx: int, lat: float) -> float:
	if bank.is_empty():
		return 0.0
	var e := HALF + half_ex(idx)
	return bank[idx] * clampf(lat, -e, e)

## Road surface height at a sample and lateral offset.
func road_y(idx: int, lat: float) -> float:
	return TH[idx] + bank_off(idx, lat)

## Bank slope at a sample (for kart grip).
func bank_at(idx: int) -> float:
	return bank[idx] if not bank.is_empty() else 0.0

func base_h(x: float, z: float) -> float:
	if not f_road.is_empty():
		return _lay_h(x, z)
	return _noise_h(x, z)

## Raw rolling-hills noise (used for the road's own ups and downs).
func _noise_h(x: float, z: float) -> float:
	var v := noise.get_noise_2d(x, z) * 0.5 + 0.5
	return (v - float(theme.h_off)) * float(theme.h_scale)

static func _cr(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

func _smooth(arr: PackedFloat32Array, w: int, passes: int) -> PackedFloat32Array:
	for _p in passes:
		var o := PackedFloat32Array()
		o.resize(N)
		for k in N:
			var s := 0.0
			for q in range(-w, w + 1):
				s += arr[(k + q + N) % N]
			o[k] = s / float(2 * w + 1)
		arr = o
	return arr

func _gen_track() -> void:
	if not lay.is_empty():
		_gen_track_layout()
		return
	# Random circuit: a wobbly loop of control points, smoothed, then checked
	# so no corner is too tight for the road and no two parts of the track
	# run into each other. Same seed -> same track every time.
	var n_cp: int = theme.get("cps", 14)
	var size: float = theme.get("size", 108.0)
	var wob: float = theme.get("wobble", 0.35)
	var hairpins: float = theme.get("hairpins", 0.1)
	# corners no tighter than this, and no two stretches of road closer than min_gap
	# (the road is 7 m wide each side, plus kerb, verge and wall)
	var min_r: float = theme.get("min_r", 20.0)
	var min_gap: float = theme.get("min_gap", 36.0)
	var smooth_passes: int = theme.get("smooth", 3)
	var good := PackedVector2Array()
	var best_score := -INF
	if theme.has("path"):
		# a ready-made centre line (the random circuit below, with its corners opened out)
		var pcps: Array[Vector2] = []
		for v: Vector2 in theme.path:
			pcps.append(v)
		good = _smooth_loop(_spline_loop(pcps), 8, 2)
	for attempt in (0 if theme.has("path") else 60):
		var sx := rng.randf_range(0.8, 1.2)
		var sz := 2.0 - sx
		var cps: Array[Vector2] = []
		for i in n_cp:
			var ang := (float(i) + rng.randf_range(-0.3, 0.3)) / n_cp * TAU
			var r := size * rng.randf_range(1.0 - wob, 1.0 + wob * 0.5)
			if rng.randf() < hairpins:
				r *= 0.6          # occasional dent makes a proper hairpin
			cps.append(Vector2(cos(ang) * r * sx, sin(ang) * r * sz))
		var pts := _spline_loop(cps)
		pts = _smooth_loop(pts, 8, smooth_passes)
		var rmin := _min_radius(pts)
		var gap := _min_gap(pts)
		var length := pts.size() * SPACING
		var score := minf(rmin - min_r, (gap - min_gap) * 0.5) - absf(length - 780.0) * 0.01
		if score > best_score:
			best_score = score
			good = pts
		if rmin >= min_r and gap >= min_gap and length > 650.0 and length < 950.0:
			break
	# start/finish goes in the middle of the straightest stretch
	var n := good.size()
	var bend := PackedFloat32Array()
	bend.resize(n)
	for k in n:
		var t0 := (good[(k + 1) % n] - good[k]).normalized()
		var t1 := (good[(k + 2) % n] - good[(k + 1) % n]).normalized()
		bend[k] = absf(t0.angle_to(t1))
	var best_k := 0
	var best_b := INF
	for k in range(0, n, 4):
		var sum := 0.0
		for o in range(-50, 51, 2):
			sum += bend[(k + o + n) % n]
		if sum < best_b:
			best_b = sum
			best_k = k
	N = n
	P.resize(N); T.resize(N); TH.resize(N)
	for k in N:
		P[k] = good[(k + best_k) % n]
	for k in N:
		T[k] = (P[(k + 1) % N] - P[(k - 1 + N) % N]).normalized()
	var bx := 0.0
	var bz := 0.0
	for k in N:
		bx = maxf(bx, absf(P[k].x))
		bz = maxf(bz, absf(P[k].y))
	ext_x = ceilf(bx + 70.0)
	ext_z = ceilf(bz + 70.0)
	grid = 2.0
	var th := PackedFloat32Array()
	th.resize(N)
	for k in N:
		th[k] = _noise_h(P[k].x, P[k].y)
	var hills: float = theme.get("road_hills", 0.85)
	th = _smooth(th, 22, 5 if hills > 0.7 else 8)
	for k in N:
		th[k] = maxf(th[k] * hills, WATER + 1.0)
	th = _smooth(th, 10, 3)
	var top := 0.0
	for k in N:
		TH[k] = maxf(th[k], WATER + 0.9)
		top = maxf(top, TH[k])
	rock_h = top + 9.0
	snow_h = top + 22.0
	_finish_track()

## Closed Catmull-Rom loop through cps, resampled every SPACING metres.
func _spline_loop(cps: Array[Vector2]) -> PackedVector2Array:
	var n := cps.size()
	var dense: Array[Vector2] = []
	for i in n:
		var p0 := cps[(i + n - 1) % n]
		var p1 := cps[i]
		var p2 := cps[(i + 1) % n]
		var p3 := cps[(i + 2) % n]
		for st in 60:
			var t := st / 60.0
			dense.append(Vector2(_cr(p0.x, p1.x, p2.x, p3.x, t), _cr(p0.y, p1.y, p2.y, p3.y, t)))
	var cum := PackedFloat32Array([0.0])
	for i in range(1, dense.size() + 1):
		cum.append(cum[i - 1] + dense[i - 1].distance_to(dense[i % dense.size()]))
	var total := cum[cum.size() - 1]
	var m := int(total / SPACING)
	var out := PackedVector2Array()
	out.resize(m)
	var j := 0
	for k in m:
		var tg := k * total / m
		while cum[j + 1] < tg:
			j += 1
		var t := (tg - cum[j]) / maxf(0.0001, cum[j + 1] - cum[j])
		out[k] = dense[j].lerp(dense[(j + 1) % dense.size()], t)
	return out

func _smooth_loop(pts: PackedVector2Array, w: int, passes: int) -> PackedVector2Array:
	var n := pts.size()
	for _p in passes:
		var o := PackedVector2Array()
		o.resize(n)
		for k in n:
			var acc := Vector2.ZERO
			for q in range(-w, w + 1):
				acc += pts[(k + q + n) % n]
			o[k] = acc / float(2 * w + 1)
		pts = o
	return pts

## Tightest corner radius (metres), measured over 4 m chords.
func _min_radius(pts: PackedVector2Array) -> float:
	var n := pts.size()
	var rmin := INF
	for k in range(0, n, 2):
		var a := pts[k]
		var b := pts[(k + 8) % n]
		var c := pts[(k + 16) % n]
		var area := absf((b - a).cross(c - a)) * 0.5
		if area < 0.0001:
			continue
		var r := a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (4.0 * area)
		rmin = minf(rmin, r)
	return rmin

## Closest distance between two parts of the track that aren't neighbours.
func _min_gap(pts: PackedVector2Array) -> float:
	var n := pts.size()
	var best := INF
	for i in range(0, n, 6):
		for j in range(i + 90, n, 3):
			if n - (j - i) < 90:
				break
			best = minf(best, pts[i].distance_to(pts[j]))
	return best

func _finish_track() -> void:
	var mx := 0.0
	for k in N:
		mx = maxf(mx, maxf(absf(P[k].x), absf(P[k].y)))
	map_half = mx + 8.0
	# spatial buckets for nearest-sample queries
	for k in N:
		var key := Vector2i(floori(P[k].x / BK), floori(P[k].y / BK))
		if not buckets.has(key):
			buckets[key] = PackedInt32Array()
		buckets[key].append(k)

## Track from a hand-traced plan (image pixels) and a height profile along the lap.
func _gen_track_layout() -> void:
	var raw: Array = lay.points
	lay_s = float(lay.scale)
	var lo := Vector2(INF, INF)
	var hi := -lo
	for v: Vector2 in raw:
		lo = lo.min(v)
		hi = hi.max(v)
	lay_c = lay.get("center", (lo + hi) * 0.5)
	var cps: Array[Vector2] = []
	for v: Vector2 in raw:
		cps.append(_px(v))
	var n := cps.size()
	var dense: Array[Vector2] = []
	for i in n:
		var p0 := cps[(i + n - 1) % n]
		var p1 := cps[i]
		var p2 := cps[(i + 1) % n]
		var p3 := cps[(i + 2) % n]
		for st in 60:
			var t := st / 60.0
			dense.append(Vector2(_cr(p0.x, p1.x, p2.x, p3.x, t), _cr(p0.y, p1.y, p2.y, p3.y, t)))
	var cum := PackedFloat32Array([0.0])
	for i in range(1, dense.size() + 1):
		cum.append(cum[i - 1] + dense[i - 1].distance_to(dense[i % dense.size()]))
	var total := cum[cum.size() - 1]
	N = int(total / SPACING)
	P.resize(N); T.resize(N); TH.resize(N)
	var j := 0
	for k in N:
		var tg := k * total / N
		while cum[j + 1] < tg:
			j += 1
		var t := (tg - cum[j]) / maxf(0.0001, cum[j + 1] - cum[j])
		P[k] = dense[j].lerp(dense[(j + 1) % dense.size()], t)
	# light smoothing rounds off kinks between hand-placed points
	for _p in 3:
		var o := PackedVector2Array()
		o.resize(N)
		for k in N:
			var acc := Vector2.ZERO
			for q in range(-8, 9):
				acc += P[(k + q + N) % N]
			o[k] = acc / 17.0
		P = o
	for k in N:
		T[k] = (P[(k + 1) % N] - P[(k - 1 + N) % N]).normalized()
	# heights from the elevation profile (fraction of lap -> metres)
	var prof: Array = lay.profile
	var th := PackedFloat32Array()
	th.resize(N)
	var pi := 0
	for k in N:
		var f := float(k) / N
		while pi < prof.size() - 2 and prof[pi + 1].x < f:
			pi += 1
		var a: Vector2 = prof[pi]
		var b: Vector2 = prof[pi + 1]
		th[k] = lerpf(a.y, b.y, clampf((f - a.x) / maxf(0.0001, b.x - a.x), 0.0, 1.0))
	th = _smooth(th, 16, 4)
	var top := 0.0
	for k in N:
		TH[k] = maxf(th[k], WATER + 1.0)
		top = maxf(top, TH[k])
	rock_h = top + 9.0
	snow_h = top + 22.0
	forest = PackedVector2Array()
	for v: Vector2 in lay.forest:
		forest.append(_px(v))
	lake_c = _px(lay.lake[0])
	lake_r = lay.lake[1] * lay_s
	_finish_track()
	var bx := 0.0
	var bz := 0.0
	for k in N:
		bx = maxf(bx, absf(P[k].x))
		bz = maxf(bz, absf(P[k].y))
	ext_x = ceilf(bx + 80.0)
	ext_z = ceilf(bz + 80.0)
	grid = 2.5

## Coarse height field: road height spread smoothly across the land (inverse
## distance weighting), distance to the road, and distance outside the forest.
func _build_field() -> void:
	fnx = int(2.0 * ext_x / FCELL) + 2
	fnz = int(2.0 * ext_z / FCELL) + 2
	f_road.resize(fnx * fnz)
	f_dist.resize(fnx * fnz)
	f_out.resize(fnx * fnz)
	var sp := PackedVector2Array()
	var sh := PackedFloat32Array()
	for k in range(0, N, 6):
		sp.append(P[k])
		sh.append(TH[k])
	var m := sp.size()
	var fc := forest.size()
	for iz in fnz:
		for ix in fnx:
			var q := Vector2(-ext_x + ix * FCELL, -ext_z + iz * FCELL)
			var ws := 0.0
			var hs := 0.0
			var dmin := INF
			for k in m:
				var d2 := q.distance_squared_to(sp[k])
				dmin = minf(dmin, d2)
				var w := 1.0 / ((d2 + 64.0) * (d2 + 64.0))
				ws += w
				hs += w * sh[k]
			var id := iz * fnx + ix
			f_road[id] = hs / ws
			f_dist[id] = sqrt(dmin)
			# distance outside the forest outline (0 inside)
			if fc > 2 and not Geometry2D.is_point_in_polygon(q, forest):
				var e := INF
				for k in fc:
					var a := forest[k]
					var b := forest[(k + 1) % fc]
					e = minf(e, q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)))
				f_out[id] = e
			else:
				f_out[id] = 0.0
	# random circuits with a lake: put it in the most open spot inside the loop
	if lay.is_empty() and theme.get("lake", false):
		var poly := PackedVector2Array()
		for k in range(0, N, 4):
			poly.append(P[k])
		var best := 0.0
		for iz in fnz:
			for ix in fnx:
				var q := Vector2(-ext_x + ix * FCELL, -ext_z + iz * FCELL)
				var dd := f_dist[iz * fnx + ix]
				if dd > best and Geometry2D.is_point_in_polygon(q, poly):
					best = dd
					lake_c = q
		var r := minf(best * 0.62, 48.0)
		lake_r = Vector2(r, r * 0.8)
func _field(arr: PackedFloat32Array, x: float, z: float) -> float:
	var fx := (x + ext_x) / FCELL
	var fz := (z + ext_z) / FCELL
	var ix := clampi(floori(fx), 0, fnx - 2)
	var iz := clampi(floori(fz), 0, fnz - 2)
	var tx := clampf(fx - ix, 0.0, 1.0)
	var tz := clampf(fz - iz, 0.0, 1.0)
	return lerpf(lerpf(arr[iz * fnx + ix], arr[iz * fnx + ix + 1], tx),
		lerpf(arr[(iz + 1) * fnx + ix], arr[(iz + 1) * fnx + ix + 1], tx), tz)

func lake_e(x: float, z: float) -> float:
	return ((Vector2(x, z) - lake_c) / lake_r).length()

func _lay_h(x: float, z: float) -> float:
	if f_road.is_empty():
		return 8.0
	var road := _field(f_road, x, z)
	var d := _field(f_dist, x, z)
	var out := _field(f_out, x, z)
	var n := noise.get_noise_2d(x, z) * 0.5 + 0.5
	if lay.is_empty():
		# Random circuits: gentle hills and the odd pond near the road,
		# mountains rising once you're well away from it.
		var hr := road - 0.3 + (n - 0.42) * 9.0 * smoothstep(10.0, 40.0, d)
		hr += smoothstep(55.0, 115.0, d) * (20.0 + 22.0 * n)
		if lake_r.x > 2.0:
			var bowl2 := 1.0 - smoothstep(0.7, 1.5, lake_e(x, z))
			hr = lerpf(hr, WATER - 2.6, bowl2)
		return hr
	var h := road - 0.3 + (n - 0.3) * 7.0 * smoothstep(9.0, 45.0, d)
	# mountains rising past the edge of the forest
	h += smoothstep(0.0, 75.0, out) * (26.0 + 26.0 * n)
	h = maxf(h, WATER + 0.9)
	var bowl := 1.0 - smoothstep(0.75, 1.7, lake_e(x, z))
	return lerpf(h, WATER - 2.6, bowl)

func _gen_open_sides() -> void:
	# Leave the fence off only along long stretches beside big lakes.
	open_side.resize(N * 2)
	var cand := PackedByteArray()
	cand.resize(N * 2)
	for k in N:
		for sd in 2:
			var sg := 1.0 if sd == 1 else -1.0
			var nrm := Vector2(-T[k].y, T[k].x) * sg
			var w := 0
			for dd: float in [WALL_OUT + 0.5, WALL_OUT + 1.5, WALL_OUT + 3.0, WALL_OUT + 5.0, WALL_OUT + 7.5]:
				var q := P[k] + nrm * (dd + xw[k])
				if base_h(q.x, q.y) < WATER - 0.15:
					w += 1
			cand[k * 2 + sd] = 1 if w >= 4 else 0
	for k in N:
		for sd in 2:
			var c := 0
			for q in range(-6, 7):
				c += cand[((k + q + N) % N) * 2 + sd]
			open_side[k * 2 + sd] = 1 if c >= 8 else 0
	var run_len := PackedInt32Array()
	run_len.resize(N * 2)
	for sd in 2:
		for k in N:
			if open_side[k * 2 + sd] == 0 or run_len[k * 2 + sd] != 0:
				continue
			var a := k
			var b := k
			while open_side[((a - 1 + N) % N) * 2 + sd] == 1 and b - a < N:
				a -= 1
			while open_side[((b + 1) % N) * 2 + sd] == 1 and b - a < N:
				b += 1
			for q in range(a, b + 1):
				run_len[((q + N) % N) * 2 + sd] = b - a + 1
	for k in N:
		if open_side[k * 2] == 1 and open_side[k * 2 + 1] == 1:
			open_side[k * 2 + (1 if run_len[k * 2] >= run_len[k * 2 + 1] else 0)] = 0
	for k in N:
		for sd in 2:
			if open_side[k * 2 + sd] == 1 and run_len[k * 2 + sd] < 36:
				open_side[k * 2 + sd] = 0
	for k in 6:
		for sd in 2:
			open_side[k * 2 + sd] = 0
			open_side[(N - 1 - k) * 2 + sd] = 0

# ------------------------------------------------------------------ queries
## Returns Vector3(nearest index, signed lateral distance, t along segment)
func nearest_local(p: Vector2, hint: int, window := 30) -> Vector3:
	var best := hint
	var bd := INF
	for o in range(-window, window + 1):
		var i := (hint + o + N) % N
		var d := p.distance_squared_to(P[i])
		if d < bd:
			bd = d
			best = i
	return _refine(p, best)

func nearest_global(p: Vector2, radius := 16.0) -> Vector3:
	var best := -1
	var bd := radius * radius
	var cx := floori(p.x / BK)
	var cz := floori(p.y / BK)
	var rr := int(ceil(radius / BK))
	for dx in range(-rr, rr + 1):
		for dz in range(-rr, rr + 1):
			var key := Vector2i(cx + dx, cz + dz)
			if buckets.has(key):
				for i in buckets[key]:
					var d := p.distance_squared_to(P[i])
					if d < bd:
						bd = d
						best = i
	if best < 0:
		return Vector3(-1, INF, 0)
	return _refine(p, best)

## Nearest track sample that belongs to a different stretch of road than `idx`
## (more than 70 m away along the lap). Returns like nearest_global, x = -1 if none.
func nearest_other(p: Vector2, idx: int, radius := 24.0) -> Vector3:
	var best := -1
	var bd := radius * radius
	var cx := floori(p.x / BK)
	var cz := floori(p.y / BK)
	var rr := int(ceil(radius / BK))
	for dx in range(-rr, rr + 1):
		for dz in range(-rr, rr + 1):
			var key := Vector2i(cx + dx, cz + dz)
			if buckets.has(key):
				for i in buckets[key]:
					var gap := absi(i - idx)
					if mini(gap, N - gap) < 140:
						continue
					var d := p.distance_squared_to(P[i])
					if d < bd:
						bd = d
						best = i
	if best < 0:
		return Vector3(-1, INF, 0)
	return _refine(p, best)

func _refine(p: Vector2, i: int) -> Vector3:
	var a := P[i]
	var b := P[(i + 1) % N]
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
	var idx := i
	if t <= 0.0:
		var c := P[(i - 1 + N) % N]
		var ca := a - c
		var t2 := clampf((p - c).dot(ca) / maxf(0.0001, ca.length_squared()), 0.0, 1.0)
		idx = (i - 1 + N) % N
		t = t2
		a = c
		ab = ca
	var foot := a + ab * t
	var tg := ab.normalized()
	var lat := tg.x * (p - foot).y - tg.y * (p - foot).x
	return Vector3(idx, lat, t)

func road_h(idx: int, t: float) -> float:
	return lerpf(TH[idx], TH[(idx + 1) % N], t)

func is_open(idx: int, lat: float) -> bool:
	return open_side[idx * 2 + (1 if lat > 0.0 else 0)] == 1

func terrain_h(x: float, z: float) -> float:
	var fx := (x + ext_x) / grid
	var fz := (z + ext_z) / grid
	var ix := clampi(floori(fx), 0, gnx - 2)
	var iz := clampi(floori(fz), 0, gn - 2)
	var tx := clampf(fx - ix, 0.0, 1.0)
	var tz := clampf(fz - iz, 0.0, 1.0)
	var a := hgrid[iz * gnx + ix]
	var b := hgrid[iz * gnx + ix + 1]
	var c := hgrid[(iz + 1) * gnx + ix]
	var d := hgrid[(iz + 1) * gnx + ix + 1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)

## Ground under a point given its nearest-track info: Vector2(height, surface)
## surface: 0 grass, 1 road, 2 water, 3 kerb
func ground(p: Vector2, nr: Vector3) -> Vector2:
	var idx := int(nr.x)
	var lat := lat_n(idx, nr.y)
	if lat <= WALL_IN or (lat <= WALL_OUT and not is_open(idx, nr.y)):
		var h := road_h(idx, nr.z) + bank_off(idx, nr.y)
		if lat <= HALF - KERB:
			return Vector2(h, 1)
		if lat <= HALF:
			return Vector2(h + 0.06, 3)
		return Vector2(h, 0)
	var th := terrain_h(p.x, p.y)
	if th < WATER - 0.05:
		return Vector2(WATER, 2)
	return Vector2(th, 0)

# ------------------------------------------------------------------ terrain
func _terrain_vertex_h(x: float, z: float) -> float:
	var h := base_h(x, z)
	var nr := nearest_global(Vector2(x, z), RUNOFF_MAX + BLEND + XW_MAX)
	if nr.x < 0:
		return h
	var idx := int(nr.x)
	var lat := lat_n(idx, nr.y)
	var t0 := road_h(idx, nr.z) - 0.25 + bank_off(idx, nr.y)
	if lat <= WALL_IN:
		return t0
	if is_open(idx, nr.y):
		var t := smoothstep(0.0, 2.5, lat - WALL_IN)
		return lerpf(t0, minf(h, WATER - 1.4), t)
	if lat <= WALL_OUT + 0.4:
		return t0
	var fw := fence_at(idx, nr.y) - half_ex(idx)
	if fw > FENCE + 0.5:
		# run-off: gentle grass close to road level out to the fence, then the land
		var inner := lerpf(t0, h, 0.12 * smoothstep(WALL_OUT, fw, lat))
		return lerpf(inner, h, smoothstep(fw - 1.0, fw + BLEND, lat))
	return lerpf(t0, h, smoothstep(0.0, BLEND, lat - WALL_OUT - 0.4))

func _build_hgrid() -> void:
	gnx = int(2.0 * ext_x / grid) + 1
	gn = int(2.0 * ext_z / grid) + 1
	hgrid.resize(gnx * gn)
	for iz in gn:
		for ix in gnx:
			hgrid[iz * gnx + ix] = _terrain_vertex_h(-ext_x + ix * grid, -ext_z + iz * grid)

## Soft shade painted into the ground under trees (0 = none, 1 = full).
## Trees don't cast real-time shadows: thousands of them made big dark patches
## that popped in near the camera.
func _add_shade(c: Vector2, r: float) -> void:
	var key := Vector2i(floori(c.x / SHADE_CELL), floori(c.y / SHADE_CELL))
	if not shade_cells.has(key):
		shade_cells[key] = []
	shade_cells[key].append(Vector3(c.x, c.y, r))

func _tree_shade(x: float, z: float) -> float:
	var cx := floori(x / SHADE_CELL)
	var cz := floori(z / SHADE_CELL)
	var best := 0.0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if not shade_cells.has(key):
				continue
			for t: Vector3 in shade_cells[key]:
				var d := Vector2(x - t.x, z - t.y).length()
				best = maxf(best, 1.0 - smoothstep(t.z * 0.45, t.z, d))
	return best

## Direction shadows fall (horizontal) and how far per metre of height.
## The sun is 52 degrees up, so a 1 m wall throws about 0.78 m of shadow.
static func sun_fall() -> Vector2:
	var ld := Basis.from_euler(Vector3(deg_to_rad(-52.0), deg_to_rad(-35.0), 0.0)) * Vector3(0, 0, -1)
	return Vector2(ld.x, ld.z).normalized()
const SUN_RUN := 0.78          # horizontal shadow length per metre of height
const SUN_RISE := 1.28         # = tan(52 deg)

static var _shadow_mats := {}
## Shared cel shadow decal material (round blob or solid strip).
static func shadow_mat(round: bool, strength := 1.0) -> ShaderMaterial:
	var key := "%s_%s" % [round, strength]
	if not _shadow_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/baked_shadow.gdshader")
		m.set_shader_parameter("round", round)
		m.set_shader_parameter("strength", strength)
		m.render_priority = 2
		_shadow_mats[key] = m
	return _shadow_mats[key]

## Baked light on the ground, per coarse cell (every 2nd grid vertex):
## 0 = open and sunlit, 0.5 = a bit tucked in, 1 = deep dip or hill shadow.
var bake := PackedFloat32Array()
var bake_w := 0
var bake_h := 0

func _bake_ground() -> void:
	bake_w = (gnx + 1) / 2
	bake_h = (gn + 1) / 2
	bake.resize(bake_w * bake_h)
	var cell := grid * 2.0
	var fall := sun_fall()
	var to_sun := -fall
	var ao_r := 3                             # cells: about 9 m
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
	for bz in bake_h:
		for bx in bake_w:
			var ix := mini(bx * 2, gnx - 1)
			var iz := mini(bz * 2, gn - 1)
			var h := hgrid[iz * gnx + ix]
			# ambient occlusion: how far the ground around rises above this point
			var acc := 0.0
			for d: Vector2i in dirs:
				var sx := clampi(ix + d.x * ao_r * 2, 0, gnx - 1)
				var sz := clampi(iz + d.y * ao_r * 2, 0, gn - 1)
				acc += hgrid[sz * gnx + sx]
			var occ := clampf((acc / 8.0 - h - 0.5) / 2.5, 0.0, 1.0)
			var v := 0.0 if occ < 0.3 else (0.5 if occ < 0.75 else 1.0)
			# hill shadow: walk towards the sun; anything above the ray blocks it
			if v < 1.0:
				for n in range(1, 13):
					var px := ix + int(round(to_sun.x * cell * n / grid))
					var pz := iz + int(round(to_sun.y * cell * n / grid))
					if px < 0 or pz < 0 or px >= gnx or pz >= gn:
						break
					if hgrid[pz * gnx + px] > h + 0.4 + SUN_RISE * cell * n:
						v = 1.0
						break
			bake[bz * bake_w + bx] = v

func _bake_at(ix: int, iz: int) -> float:
	return bake[mini(iz / 2, bake_h - 1) * bake_w + mini(ix / 2, bake_w - 1)]

func _build_terrain() -> void:
	var shade_tint := Color(0.6, 0.58, 0.78)
	_bake_ground()
	var sts := {}
	var grass_a := _c("grass_a")
	var grass_b := _c("grass_b")
	var sand := _c("sand")
	var rock := _c("rock")
	var snow := _c("snow")
	for iz in gn - 1:
		for ix in gnx - 1:
			var x0 := -ext_x + ix * grid
			var z0 := -ext_z + iz * grid
			var st := _chunk_st(sts, _chunk_of(x0 + grid * 0.5, z0 + grid * 0.5))
			var v00 := Vector3(x0, hgrid[iz * gnx + ix], z0)
			var v10 := Vector3(x0 + grid, hgrid[iz * gnx + ix + 1], z0)
			var v01 := Vector3(x0, hgrid[(iz + 1) * gnx + ix], z0 + grid)
			var v11 := Vector3(x0 + grid, hgrid[(iz + 1) * gnx + ix + 1], z0 + grid)
			for tri in [[v00, v10, v11], [v00, v11, v01]]:
				var a: Vector3 = tri[0]
				var b: Vector3 = tri[1]
				var c: Vector3 = tri[2]
				var avg := (a.y + b.y + c.y) / 3.0
				var nrm := (b - a).cross(c - a).normalized()
				if nrm.y < 0.0:
					nrm = -nrm
				var cx := (a.x + b.x + c.x) / 3.0
				var cz := (a.z + b.z + c.z) / 3.0
				var col: Color
				if avg < WATER + 0.5:
					col = sand
				elif avg > snow_h:
					col = snow
				elif avg > rock_h or nrm.y < 0.66:
					col = rock.lerp(snow, clampf((avg - rock_h) / 10.0, 0.0, 0.5))
				else:
					col = grass_a if detail.get_noise_2d(cx, cz) < 0.1 else grass_b
				var sh := _tree_shade(cx, cz)
				# baked ambient occlusion / hill shadow, snapped to cel steps
				var bk := (_bake_at(ix, iz) + _bake_at(ix + 1, iz + 1) + _bake_at(ix + (1 if tri[1] == v10 else 0), iz + (0 if tri[1] == v10 else 1))) / 3.0
				bk = 0.0 if bk < 0.34 else (0.5 if bk < 0.8 else 1.0)
				sh = maxf(sh, bk * 0.85)
				if sh > 0.0:
					col = col.lerp(col * shade_tint, 0.6 * sh)
				_tri_up(st, a, b, c, col)
	var tm := toon(Color.WHITE, true)
	# No rim ink on the ground: from the low kart camera, dips behind the
	# fences are seen nearly edge-on and filled with dark ink. The depth-ink
	# pass already outlines hill silhouettes. Shadowed slopes are softer too.
	tm.set_shader_parameter("rim_ink", 0.0)
	tm.set_shader_parameter("shadow_band", 0.85)
	tm.set_shader_parameter("shadow_tint", Color(0.78, 0.74, 0.92))
	_add_chunks(sts, tm, "Terrain")
	# far ground so there's no void past the terrain edge
	var far := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1) * maxf(900.0, maxf(ext_x, ext_z) * 4.0)
	far.mesh = pm
	far.position.y = -2.0
	far.material_override = toon(_c("far"))
	add_child(far)

## Adds a triangle whose front face points up (Godot uses clockwise front faces).
func _tri_up(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).y > 0.0:
		var tmp := b
		b = c
		c = tmp
	var n := (b - a).cross(c - a).normalized() * -1.0
	for v in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)

func _quad_up(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri_up(st, a, b, c, col)
	_tri_up(st, a, c, d, col)

# ------------------------------------------------------------------ road
func _build_road() -> void:
	var sts := {}
	var asphalt := _c("asphalt")
	var asphalt2 := asphalt.lightened(0.06)
	var red := Color("eb4060")
	var white := Color("faf6ff")
	var verge := _c("verge")
	var ink := Color("2a1830")
	var yellow := Color("ffd640")
	var dark := Color("2e2638")
	# Candy Canyon: a chocolate road with icing lines, candy-stick kerbs and sprinkles
	var road_style: String = theme.get("road", "")
	var candy := road_style == "candy"
	var ice := road_style == "ice"
	var line_col := Color("fff8f0") if candy else (Color("f4faff") if ice else yellow)
	var kerb_cols := [white, red]
	if candy:
		kerb_cols = [Color("ff7fbf"), Color("fff8fc"), Color("8ff0c8"), Color("fff8fc")]
	elif ice:
		# Frosty Peaks: ice-blue and snow-white kerbs on a glacier-ice road
		kerb_cols = [Color("2f63c4"), Color("ffffff")]
	for i in N:
		var j := (i + 1) % N
		var st := _chunk_st(sts, int(i * SPACING / CHUNK))
		var na := Vector2(-T[i].y, T[i].x)
		var nb := Vector2(-T[j].y, T[j].x)
		for sd: float in [-1.0, 1.0]:
			var side := 1 if sd > 0.0 else 0
			var open := open_side[i * 2 + side] == 1
			# One continuous cross-section from the centre line outwards: the kerb
			# is a low ramp rising out of the road, its dark edges are its slopes,
			# so there are no floating strips or gaps to see through.
			var kc: Color = kerb_cols[(i >> 2) % kerb_cols.size()]
			var prof := [
				[0.0, 0.0, asphalt if (i >> 3) & 1 else asphalt2],
				[HALF - KERB - 0.04, 0.0, ink],
				[HALF - KERB + 0.08, 0.07, kc],
				[HALF - 0.07, 0.07, ink],
				[HALF + 0.05, 0.0, verge],
			]
			if open:
				prof.append([WALL_IN - 0.45, 0.0, yellow if (i >> 1) & 1 else dark])
				prof.append([WALL_IN, 0.0, null])
			else:
				prof.append([WALL_OUT + 0.4, 0.0, null])
			for k in prof.size() - 1:
				var o0: float = prof[k][0]
				var o1: float = prof[k + 1][0]
				var y0: float = prof[k][1]
				var y1: float = prof[k + 1][1]
				var c: Color = prof[k][2]
				var xi := xw[i]
				var xj := xw[j]
				var a := P[i] + na * (o0 + (xi if o0 > 0.0 else 0.0)) * sd
				var b := P[i] + na * (o1 + xi) * sd
				var cc := P[j] + nb * (o1 + xj) * sd
				var d := P[j] + nb * (o0 + (xj if o0 > 0.0 else 0.0)) * sd
				var l0i := (o0 + (xi if o0 > 0.0 else 0.0)) * sd
				var l1i := (o1 + xi) * sd
				var l0j := (o0 + (xj if o0 > 0.0 else 0.0)) * sd
				var l1j := (o1 + xj) * sd
				_quad_up(st, Vector3(a.x, road_y(i, l0i) + y0, a.y), Vector3(b.x, road_y(i, l1i) + y1, b.y),
					Vector3(cc.x, road_y(j, l1j) + y1, cc.y), Vector3(d.x, road_y(j, l0j) + y0, d.y), c)
		# chequered start/finish line: 2 rows x 10 squares across the road
		if i >= N - 2 or i < 2:
			var row := 0 if i >= N - 2 else 1
			var w := (HALF - KERB - 0.04 + xw[i]) * 2.0
			for col in 10:
				var l0 := -w * 0.5 + w * col / 10.0
				var l1 := -w * 0.5 + w * (col + 1) / 10.0
				var sq: Color = white if ((col + row) & 1) == 0 else Color("1e1828")
				var a3 := P[i] + na * l0
				var b3 := P[i] + na * l1
				var c3 := P[j] + nb * l1
				var d3 := P[j] + nb * l0
				_quad_up(st, Vector3(a3.x, TH[i] + 0.015, a3.y), Vector3(b3.x, TH[i] + 0.015, b3.y),
					Vector3(c3.x, TH[j] + 0.015, c3.y), Vector3(d3.x, TH[j] + 0.015, d3.y), sq)
		# centre dashes
		if (i >> 3) & 1 and i > 4 and i < N - 4:
			var a2 := P[i] + na * -0.12
			var b2 := P[i] + na * 0.12
			var c2 := P[j] + nb * 0.12
			var d2 := P[j] + nb * -0.12
			_quad_up(st, Vector3(a2.x, road_y(i, -0.12) + 0.02, a2.y), Vector3(b2.x, road_y(i, 0.12) + 0.02, b2.y),
				Vector3(c2.x, road_y(j, 0.12) + 0.02, c2.y), Vector3(d2.x, road_y(j, -0.12) + 0.02, d2.y), line_col)
	_add_chunks(sts, toon(Color.WHITE), "Road")
	if candy:
		_build_sprinkles()
	elif ice:
		_build_ice_detail()

var ice_cracks: Array[Transform3D] = []      # kept for the debug height check

## Frosty Peaks road detail: glittering frost flecks and thin cracks in the ice.
func _build_ice_detail() -> void:
	var r2 := RandomNumberGenerator.new()
	r2.seed = seed_v * 17 + 3
	var frost: Array[Transform3D] = []
	var glint: Array[Transform3D] = []
	var cracks: Array[Transform3D] = []
	for i in range(0, N, 2):
		if i >= N - 6 or i < 6:
			continue
		var nrm := Vector2(-T[i].y, T[i].x)
		var w := HALF - KERB - 0.35 + xw[i]
		for _n in 5:
			var lat := r2.randf_range(-w, w)
			if absf(lat) < 0.3:
				continue
			var q := P[i] + nrm * lat + T[i] * r2.randf_range(-0.5, 0.5)
			var yaw := Basis(Vector3.UP, r2.randf() * TAU)
			var sz := r2.randf_range(0.07, 0.16)
			# little diamonds of frost (a square turned 45 degrees)
			var x := Transform3D(yaw * Basis(Vector3.UP, PI / 4) * Basis.from_scale(Vector3(sz, 1, sz)), Vector3(q.x, road_y(i, lat) + 0.035, q.y))
			(glint if r2.randf() < 0.3 else frost).append(x)
		# now and then a crack: a few thin zig-zag pieces
		if r2.randf() < 0.16:
			var lat2 := r2.randf_range(-w + 0.5, w - 0.5)
			var q2 := P[i] + nrm * lat2
			var ang := r2.randf() * TAU
			for _seg in r2.randi_range(2, 4):
				var ln := r2.randf_range(0.6, 1.4)
				var dir := Vector2(cos(ang), sin(ang))
				var mid := q2 + dir * ln * 0.5
				var nr2 := nearest_local(mid, i, 20)
				if absf(nr2.y) > w:
					break
				# lay each piece on the real road surface: measure the height at both
				# ends and across it, so it follows hills and banked corners
				var e0 := q2
				var e1 := q2 + dir * ln
				var perp := Vector2(-dir.y, dir.x)
				var h0: float = ground(e0, nearest_local(e0, i, 20)).x
				var h1: float = ground(e1, nearest_local(e1, i, 20)).x
				var ha: float = ground(mid + perp * 0.3, nearest_local(mid + perp * 0.3, i, 20)).x
				var hb: float = ground(mid - perp * 0.3, nearest_local(mid - perp * 0.3, i, 20)).x
				var bx := Vector3(e1.x - e0.x, h1 - h0, e1.y - e0.y)
				var bz := Vector3(perp.x, (ha - hb) / 0.6, perp.y).normalized() * 0.07
				var by := bz.cross(bx).normalized()
				cracks.append(Transform3D(Basis(bx, by, bz), Vector3(mid.x, (h0 + h1) * 0.5 + 0.03, mid.y)))
				q2 += dir * ln
				ang += r2.randf_range(-0.9, 0.9)
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	ice_cracks = cracks
	var sets := [[frost, Color("e6f4ff"), "Frost"], [glint, Color("ffffff"), "FrostGlint"], [cracks, Color("3a5680"), "IceCracks"]]
	for e in sets:
		var mat := toon(e[1])
		mat.set_shader_parameter("shadow_band", 1.0)
		_multimesh(pm, e[0], mat, e[2], DETAIL_FAR)

## Rainbow sprinkles scattered over the chocolate road (flat, so they cost very little).
func _build_sprinkles() -> void:
	var r2 := RandomNumberGenerator.new()
	r2.seed = seed_v * 13 + 7
	var cols := [Color("ff5fa8"), Color("ffe24a"), Color("6fe0ff"), Color("8ef07a"), Color("ffffff"), Color("c08bff")]
	var sets: Array = []
	for c in cols:
		sets.append([] as Array[Transform3D])
	for i in range(0, N, 2):
		if i >= N - 6 or i < 6:
			continue                          # keep the chequered line clean
		var nrm := Vector2(-T[i].y, T[i].x)
		var w := HALF - KERB - 0.35 + xw[i]
		for _n in 6:
			var lat := r2.randf_range(-w, w)
			if absf(lat) < 0.3:
				continue                      # not on the icing line
			var along := r2.randf_range(-0.5, 0.5)
			var q := P[i] + nrm * lat + T[i] * along
			var yaw := Basis(Vector3.UP, r2.randf() * TAU)
			sets[r2.randi() % cols.size()].append(Transform3D(yaw * Basis.from_scale(Vector3(0.09, 1, 0.34)), Vector3(q.x, road_y(i, lat) + 0.035, q.y)))
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	for k in cols.size():
		var mat := toon(cols[k])
		mat.set_shader_parameter("shadow_band", 1.0)
		_multimesh(pm, sets[k], mat, "Sprinkles%d" % k, DETAIL_FAR)

# ------------------------------------------------------------------ fences
## The map is cut into square chunks (metres) so whole pieces behind the camera or
## off to the side can be skipped. Smaller = less wasted drawing, more draw calls.
static var CHUNK := 90.0
static var INK_FAR := 110.0      # outlines past this are thinner than a pixel, so they are not drawn
const DETAIL_FAR := 90.0        # sprinkles, frost flecks: gone in the fog past this
const SMALL_FAR := 170.0        # cones and bush-sized things

func _chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x + ext_x) / CHUNK), floori((z + ext_z) / CHUNK))

## Many copies of one mesh, one batch per map chunk. `far` > 0 hides chunks beyond
## that distance (measured to the chunk's middle, so half a chunk is added on).
func _multimesh(mesh: Mesh, xforms: Array[Transform3D], mat: Material, nm: String, far := 0.0, split := true) -> void:
	var cells := {}
	for xf in xforms:
		var key := _chunk_of(xf.origin.x, xf.origin.z) if split else Vector2i.ZERO
		if not cells.has(key):
			cells[key] = [] as Array[Transform3D]
		cells[key].append(xf)
	# the same material without its outline pass, for chunks far away
	var plain: Material = null
	if split and mat.next_pass != null:
		plain = mat.duplicate()
		plain.next_pass = null
	for key: Vector2i in cells:
		var list: Array[Transform3D] = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for k in list.size():
			mm.set_instance_transform(k, list[k])
		var end := far + CHUNK * 0.7 if far > 0.0 else 0.0
		if plain == null:
			_add_batch(mm, mat, "%s_%d_%d" % [nm, key.x, key.y], 0.0, end)
			continue
		var swap := INK_FAR + CHUNK * 0.5
		_add_batch(mm, mat, "%s_%d_%d" % [nm, key.x, key.y], 0.0, swap)
		_add_batch(mm, plain, "%sFar_%d_%d" % [nm, key.x, key.y], swap, end)

func _add_batch(mm: MultiMesh, mat: Material, nm: String, from: float, to: float) -> void:
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 0.5          # room for the ink outline shell
	mmi.visibility_range_begin = from
	mmi.visibility_range_end = to
	mmi.name = nm
	add_child(mmi)

## One MeshInstance3D per chunk from a set of SurfaceTools, all sharing a material.
func _add_chunks(sts: Dictionary, mat: Material, nm: String) -> void:
	for key in sts:
		var mi := MeshInstance3D.new()
		mi.mesh = (sts[key] as SurfaceTool).commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.name = "%s_%s" % [nm, str(key).validate_node_name()]
		add_child(mi)

func _chunk_st(sts: Dictionary, key: Variant) -> SurfaceTool:
	if not sts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts[key] = st
	return sts[key]

func _basis_along(t: Vector2) -> Basis:
	var x := Vector3(t.x, 0, t.y)
	return Basis(x, Vector3.UP, x.cross(Vector3.UP))

func _build_fences() -> void:
	var style: String = theme.get("wall", "picket")
	# for the non-picket walls: the fence line on each side, as [pos, basis] (null = gap)
	var path := [[], []]
	var pickets: Array[Transform3D] = []
	var tips: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var rails: Array[Transform3D] = []
	for i in N:
		var j := (i + 1) % N
		for sd: float in [-1.0, 1.0]:
			var side := 1 if sd > 0.0 else 0
			if open_side[i * 2 + side] == 1:
				path[side].append(null)
				continue
			var nrm := Vector2(-T[i].y, T[i].x) * sd
			var fw := fence_w[i * 2 + side]
			var q := P[i] + nrm * (fw + xw[i])
			if _in_other_road(q, i):
				path[side].append(null)
				continue
			var gy := _fence_ground(q, i, fw, sd)
			var fw2 := fence_w[j * 2 + side]
			var q2 := P[j] + Vector2(-T[j].y, T[j].x) * sd * (fw2 + xw[j])
			var seg_dir := (q2 - q).normalized() if q2.distance_to(q) > 0.01 else T[i]
			var bas := _basis_along(seg_dir)
			# fill wide gaps where the fence swings out round a corner
			var steps := maxi(1, int(q.distance_to(q2) / 0.5))
			for st in steps:
				var qq := q.lerp(q2, float(st) / steps)
				var gq := lerpf(gy, _fence_ground(q2, j, fw2, sd), float(st) / steps)
				path[side].append([Vector3(qq.x, gq, qq.y), bas])
				if style != "picket":
					continue
				var hh := 0.95 + rng.randf() * 0.08
				pickets.append(Transform3D(Basis(bas.x, bas.y * hh, bas.z), Vector3(qq.x, gq + hh * 0.5, qq.y)))
				tips.append(Transform3D(bas, Vector3(qq.x, gq + hh + 0.09, qq.y)))
			if style != "picket":
				continue
			if i % 12 == 0:
				posts.append(Transform3D(bas, Vector3(q.x, gy + 0.68, q.y)))
			if open_side[j * 2 + side] == 0 and not _in_other_road(q2, j):
				var mid := (q + q2) * 0.5 + nrm * 0.07
				var seg := q2 - q
				var sb := _basis_along(seg.normalized())
				var rb := Basis(sb.x * (seg.length() + 0.02), sb.y, sb.z)
				var gm := (gy + _fence_ground(q2, j, fw2)) * 0.5
				for ry: float in [0.28, 0.72]:
					rails.append(Transform3D(rb, Vector3(mid.x, gm + ry, mid.y)))
	_build_wall_shadows(path, {"picket": 1.0, "candy": 1.15, "snow": 0.85, "tyres": 0.8}.get(style, 1.0))
	if style != "picket":
		_build_wall(style, path)
		return
	var pm := BoxMesh.new()
	pm.size = Vector3(0.24, 1.0, 0.07)
	var tm := PrismMesh.new()
	tm.size = Vector3(0.24, 0.18, 0.07)
	var postm := BoxMesh.new()
	postm.size = Vector3(0.24, 1.36, 0.24)
	var railm := BoxMesh.new()
	railm.size = Vector3(1.0, 0.1, 0.05)
	_multimesh(pm, pickets, toon(_c("fence"), false, 0.02), "FencePickets")
	_multimesh(tm, tips, toon(_c("fence").lightened(0.12), false, 0.02), "FenceTips")
	_multimesh(postm, posts, toon(_c("post"), false, 0.025), "FencePosts")
	_multimesh(railm, rails, toon(_c("fence").lerp(_c("post"), 0.45)), "FenceRails")

## Crisp shadow strip along every wall, falling away from the sun (baked once).
func _build_wall_shadows(path: Array, height: float) -> void:
	# a little longer than the real sun angle would give: reads better from the kart
	var off := sun_fall() * 1.5 * height
	var sts := {}
	for side in 2:
		var prev = null
		for e in path[side]:
			if e == null:
				prev = null
				continue
			var b: Vector3 = e[0]
			if prev != null:
				var a: Vector3 = prev
				if a.distance_to(b) < 3.0:
					var st := _chunk_st(sts, _chunk_of(a.x, a.z))
					var pts := []
					for p3: Vector3 in [a, b]:
						var q := Vector2(p3.x, p3.z) + off
						var ng := nearest_global(q, RUNOFF_MAX + XW_MAX + BLEND)
						var gy: float = ground(q, ng).x if ng.x >= 0 else terrain_h(q.x, q.y)
						pts.append(Vector3(q.x, gy + 0.07, q.y))
					var a0 := a + Vector3(0, 0.07, 0)
					var b0 := b + Vector3(0, 0.07, 0)
					for v: Vector3 in [a0, b0, pts[1], a0, pts[1], pts[0]]:
						st.set_color(Color.WHITE)
						st.set_uv(Vector2(0.5, 0.5))
						st.add_vertex(v)
					# ambient occlusion: a lighter dark band at the foot of the wall, both sides
					var d := (b - a).normalized()
					var perp := Vector3(-d.z, 0, d.x) * 0.55
					for sgn: float in [1.0, -1.0]:
						var a1 := a0 + perp * sgn
						var b1 := b0 + perp * sgn
						for v: Vector3 in [a0, b0, b1, a0, b1, a1]:
							st.set_color(Color(1, 1, 1, 0.45))
							st.set_uv(Vector2(0.5, 0.5))
							st.add_vertex(v)
			prev = b
	_add_chunks(sts, shadow_mat(false, 0.9), "WallShadows")

## Themed barriers along the fence line (Meadow Loop keeps its picket fence).
func _build_wall(style: String, path: Array) -> void:
	var spacing: float = {"candy": 1.25, "snow": 0.92, "tyres": 0.9}[style]
	var units := []          # [pos, basis, index along the wall]
	var links := []          # consecutive fence points to join with rails: [a, b]
	for side in 2:
		var pts: Array = path[side]
		var acc := spacing
		var n := 0
		var prev = null
		for e in pts:
			if e == null:
				prev = null
				acc = spacing
				continue
			if prev != null:
				acc += (e[0] as Vector3).distance_to(prev[0])
				links.append([prev[0], e[0]])
			if acc >= spacing:
				acc = 0.0
				units.append([e[0], e[1], n])
				n += 1
			prev = e
	match style:
		"candy":
			# candy-cane poles: red/white bands, a gumdrop on top, frosting ropes between
			var red: Array[Transform3D] = []
			var white: Array[Transform3D] = []
			var drops := [[] as Array[Transform3D], [] as Array[Transform3D], [] as Array[Transform3D]]
			for u in units:
				var p0: Vector3 = u[0]
				white.append(Transform3D(Basis(), p0 + Vector3(0, 0.54, 0)))
				for b in 2:
					red.append(Transform3D(Basis(), p0 + Vector3(0, 0.3 + b * 0.5, 0)))
				drops[int(u[2]) % 3].append(Transform3D(Basis().scaled(Vector3(1, 0.8, 1)), p0 + Vector3(0, 1.18, 0)))
			var pole := CylinderMesh.new()
			pole.top_radius = 0.12
			pole.bottom_radius = 0.12
			pole.height = 1.08
			pole.radial_segments = 8
			pole.rings = 0
			pole.cap_bottom = false
			var band := CylinderMesh.new()
			band.top_radius = 0.13
			band.bottom_radius = 0.13
			band.height = 0.24
			band.radial_segments = 8
			band.rings = 0
			band.cap_top = false
			band.cap_bottom = false
			_multimesh(pole, white, toon(Color("fff6fa"), false, 0.02), "WallCaneWhite")
			_multimesh(band, red, toon(Color("ff3f6c")), "WallCaneRed")
			var gm := SphereMesh.new()
			gm.radius = 0.2
			gm.height = 0.34
			gm.radial_segments = 8
			gm.rings = 4
			for c in 3:
				_multimesh(gm, drops[c], toon([Color("7fe0b0"), Color("ffd23f"), Color("b48cff")][c], false, 0.02), "WallGumdrops%d" % c)
			var hi: Array[Transform3D] = []
			var lo: Array[Transform3D] = []
			for l in links:
				var a: Vector3 = l[0]
				var b: Vector3 = l[1]
				var d := b - a
				if d.length() < 0.01:
					continue
				var bx := d.normalized()
				var by := Vector3.UP.cross(bx).normalized() if absf(bx.y) < 0.99 else Vector3.FORWARD
				var bas := Basis(by, bx * (d.length() + 0.04), bx.cross(by).normalized())
				var mid := (a + b) * 0.5
				hi.append(Transform3D(bas, mid + Vector3(0, 0.92, 0)))
				lo.append(Transform3D(bas, mid + Vector3(0, 0.48, 0)))
			var rm := CylinderMesh.new()
			rm.top_radius = 0.085
			rm.bottom_radius = 0.085
			rm.height = 1.0
			rm.radial_segments = 5
			rm.rings = 0
			rm.cap_top = false
			rm.cap_bottom = false
			# no outline: on a rope this thin the ink would swallow the colour
			_multimesh(rm, hi, toon(Color("fffaf2")), "WallFrostingHi")
			_multimesh(rm, lo, toon(Color("ff8fc6")), "WallFrostingLo")
		"snow":
			# packed snow blocks and ice blocks, with a cap of fresh snow
			var snow: Array[Transform3D] = []
			var ice: Array[Transform3D] = []
			var caps: Array[Transform3D] = []
			for u in units:
				var p0: Vector3 = u[0]
				var bas: Basis = u[1]
				var h := 0.72 + rng.randf() * 0.16
				var yaw := Basis(Vector3.UP, rng.randf_range(-0.06, 0.06)) * bas
				var is_ice := (int(u[2]) * 7 + int(u[2]) / 3) % 5 == 0
				(ice if is_ice else snow).append(Transform3D(yaw.scaled(Vector3(1, h, 1)), p0 + Vector3(0, h * 0.5, 0)))
				caps.append(Transform3D(yaw, p0 + Vector3(0, h + 0.05, 0)))
			var bm := BoxMesh.new()
			bm.size = Vector3(0.9, 1.0, 0.72)
			var capm := BoxMesh.new()
			capm.size = Vector3(0.98, 0.13, 0.82)
			_multimesh(bm, snow, toon(Color("eef4ff"), false, 0.02), "WallSnow")
			_multimesh(bm, ice, toon(Color("9fd8f5"), false, 0.02), "WallIce")
			_multimesh(capm, caps, toon(Color("ffffff"), false, 0.015), "WallSnowCaps")
		"tyres":
			# trackside tyre stacks, red/white with the odd blue one
			var cols := [[] as Array[Transform3D], [] as Array[Transform3D], [] as Array[Transform3D]]
			var holes: Array[Transform3D] = []
			for u in units:
				var p0: Vector3 = u[0]
				var n := int(u[2])
				var c := 2 if n % 9 == 4 else n % 2
				for t in 3:
					var off := Vector3(rng.randf_range(-0.03, 0.03), 0.12 + t * 0.27, rng.randf_range(-0.03, 0.03))
					cols[c].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p0 + off))
					if t == 2:
						holes.append(Transform3D(Basis(), p0 + off + Vector3(0, 0.126, 0)))
			# a fat, short cylinder reads as a tyre once it has the ink outline
			var tm := CylinderMesh.new()
			tm.top_radius = 0.36
			tm.bottom_radius = 0.27
			tm.height = 0.25
			tm.radial_segments = 8
			tm.rings = 0
			tm.cap_bottom = false
			_multimesh(tm, cols[0], toon(Color("e8384f"), false, 0.02), "WallTyresRed")
			_multimesh(tm, cols[1], toon(Color("f4f1ea"), false, 0.02), "WallTyresWhite")
			_multimesh(tm, cols[2], toon(Color("3c8ce7"), false, 0.02), "WallTyresBlue")
			var hm := CylinderMesh.new()
			hm.top_radius = 0.17
			hm.bottom_radius = 0.17
			hm.height = 0.01
			hm.radial_segments = 8
			hm.rings = 0
			hm.cap_bottom = false
			_multimesh(hm, holes, toon(Color("26202a")), "WallTyreHoles")

## Ground height under a fence: road level for tight fences, terrain for wide ones.
func _fence_ground(q: Vector2, i: int, fw: float, sd := 0.0) -> float:
	return road_y(i, sd * 99.0) if fw <= FENCE + 0.5 else terrain_h(q.x, q.y)

# ------------------------------------------------------------------ run-off
## Per sample and side: how far out the fence is. Tight sections keep it at
## FENCE; open sections push it 14-22 m out so there's grass to run wide on.
var fence_w := PackedFloat32Array()
const RUNOFF_MAX := 22.0
## Solid things beside the road (tree trunks, rocks, signs): cell -> [Vector3(x, z, r)]
var obstacles := {}
const OB_CELL := 4.0
var runoff_rocks: Array[Transform3D] = []

## Absolute distance from the centre line to the fence (includes wide sections).
func fence_at(idx: int, lat: float) -> float:
	if fence_w.is_empty():
		return FENCE + half_ex(idx)
	return fence_w[idx * 2 + (1 if lat > 0.0 else 0)] + half_ex(idx)

## How far out a kart's centre can go before it hits the fence.
func klim_at(idx: int, lat: float) -> float:
	return fence_at(idx, lat) - (FENCE - KLIM)

func _add_obstacle(p: Vector2, r: float) -> void:
	var key := Vector2i(floori(p.x / OB_CELL), floori(p.y / OB_CELL))
	if not obstacles.has(key):
		obstacles[key] = []
	obstacles[key].append(Vector3(p.x, p.y, r))

## Trees/rocks with a gap narrower than a kart between them form a wedge a
## kart can get jammed in. Plug those gaps so the pair acts as one solid clump.
func _plug_obstacle_gaps() -> void:
	var all := []
	for key in obstacles:
		for o in obstacles[key]:
			all.append(o)
	var plugs := []
	for o: Vector3 in all:
		var c := Vector2(o.x, o.y)
		for o2: Vector3 in obstacles_near(c):
			if o2 == o or (o2.x < o.x) or (o2.x == o.x and o2.y <= o.y):
				continue                # each pair once
			var c2 := Vector2(o2.x, o2.y)
			var dist := c.distance_to(c2)
			var gap := dist - o.z - o2.z
			if gap > 0.0 and gap < 1.8:
				var dir := (c2 - c) / dist
				plugs.append(Vector3(0, 0, 0) + Vector3((c + dir * (o.z + gap * 0.5)).x, (c + dir * (o.z + gap * 0.5)).y, gap * 0.5 + 0.35))
	for pl: Vector3 in plugs:
		_add_obstacle(Vector2(pl.x, pl.y), pl.z)
	obstacle_plugs = plugs.size()

var obstacle_plugs := 0

## Obstacles within reach of p (for kart collisions).
func obstacles_near(p: Vector2) -> Array:
	var out := []
	var cx := floori(p.x / OB_CELL)
	var cz := floori(p.y / OB_CELL)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if obstacles.has(key):
				out.append_array(obstacles[key])
	return out

func _gen_runoff() -> void:
	fence_w.resize(N * 2)
	for k in N * 2:
		fence_w[k] = FENCE
	var r2 := RandomNumberGenerator.new()
	r2.seed = seed_v * 31 + 7
	var turn := PackedFloat32Array()
	turn.resize(N)
	for k in N:
		turn[k] = T[(k - 10 + N) % N].angle_to(T[(k + 10) % N])
	# 1) how far each side could open up before hitting water, another part of
	#    the track or crossing itself on the inside of a bend
	var room := PackedFloat32Array()
	room.resize(N * 2)
	for k in range(0, N, 2):
		var nrm := Vector2(-T[k].y, T[k].x)
		var rad := 10.0 / maxf(absf(turn[k]), 0.001)
		for side in 2:
			var sd := 1.0 if side == 1 else -1.0
			var mx := RUNOFF_MAX
			if open_side[k * 2 + side] == 1:
				mx = FENCE
			else:
				var d := 8.0
				while d <= RUNOFF_MAX + 1.0:
					var q := P[k] + nrm * sd * d
					var stop := false
					var ng := nearest_global(q, WALL_OUT + 3.0)
					if ng.x >= 0:
						var gap := absi(int(ng.x) - k)
						if mini(gap, N - gap) > 40:
							stop = true
					if base_h(q.x, q.y) < WATER + 0.4:
						stop = true
					if signf(turn[k]) == sd and d > rad * 0.6:
						stop = true            # inside of a bend
					if stop:
						mx = maxf(FENCE, d - 2.5 - xw[k])
						break
					d += 2.0
			room[k * 2 + side] = mx
			room[((k + 1) % N) * 2 + side] = mx
	# 2) pick open and tight sections, in chunks of 35-75 m
	var want := PackedFloat32Array()
	want.resize(N * 2)
	var k0 := 0
	while k0 < N:
		var ln := r2.randi_range(70, 150)
		var avg := 0.0
		for k in range(k0, mini(k0 + ln, N)):
			avg += turn[k]
		for side in 2:
			var sd := 1.0 if side == 1 else -1.0
			var chance := 0.15
			if absf(avg) > 0.6:
				chance = 0.5 if signf(avg) != sd else 0.04    # mostly the outside of corners
			var w := r2.randf_range(14.0, RUNOFF_MAX) if r2.randf() < chance else FENCE
			for k in range(k0, mini(k0 + ln, N)):
				want[k * 2 + side] = w
		k0 += ln
	# keep the start/finish straight tight
	for k in range(-45, 46):
		var kk := (k + N) % N
		want[kk * 2] = FENCE
		want[kk * 2 + 1] = FENCE
	# 3) taper the changes so the fence swings out smoothly, never past its room
	for side in 2:
		var w := PackedFloat32Array()
		w.resize(N)
		for k in N:
			w[k] = minf(want[k * 2 + side], room[k * 2 + side])
		for _p in 4:
			var o := PackedFloat32Array()
			o.resize(N)
			for k in N:
				var acc := 0.0
				for q in range(-12, 13):
					acc += w[(k + q + N) % N]
				o[k] = acc / 25.0
			w = o
		for k in N:
			fence_w[k * 2 + side] = clampf(minf(w[k], room[k * 2 + side]), FENCE, RUNOFF_MAX)

## A few rocks out on the run-off grass (solid, like the trees).
func _place_runoff_rocks() -> void:
	var r2 := RandomNumberGenerator.new()
	r2.seed = seed_v * 17 + 3
	for k in range(0, N, 30):
		for side in 2:
			var fw := fence_w[k * 2 + side]
			if fw < 13.0 or r2.randf() < 0.45:
				continue
			var sd := 1.0 if side == 1 else -1.0
			var nrm := Vector2(-T[k].y, T[k].x) * sd
			for _i in r2.randi_range(1, 3):
				var lat := r2.randf_range(10.0, fw - 1.5)
				var kk := (k + r2.randi_range(-8, 8) + N) % N
				var q := P[kk] + Vector2(-T[kk].y, T[kk].x) * sd * (lat + xw[kk])
				var r := r2.randf_range(0.55, 1.25)
				var h := terrain_h(q.x, q.y)
				var b := Basis(Vector3.UP, r2.randf() * TAU).scaled(Vector3(r * 1.15, r * 0.7, r))
				runoff_rocks.append(Transform3D(b, Vector3(q.x, h + r * 0.25, q.y)))
				_add_shade(q + sun_fall() * r * 0.5, r * 1.3)
				_add_obstacle(q, r * 0.95)

## True if a point sits on the verge of a different stretch of track (tight
## hairpins and close parallel sections), so no fence should go there.
func _in_other_road(q: Vector2, i: int) -> bool:
	var ng := nearest_global(q, WALL_IN + 0.3 + XW_MAX)
	if ng.x < 0:
		return false
	var gap := absi(int(ng.x) - i)
	gap = mini(gap, N - gap)
	return gap > 30 and lat_n(int(ng.x), ng.y) < WALL_IN + 0.2

# ------------------------------------------------------------------ water
func _build_water() -> void:
	var w := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(ext_x * 2.0 + 40.0, ext_z * 2.0 + 40.0)
	pm.subdivide_width = 0
	w.mesh = pm
	w.position.y = WATER
	var m := toon(_c("water"))
	m.set_shader_parameter("shadow_band", 0.9)
	w.material_override = m
	w.name = "Water"
	add_child(w)

# ------------------------------------------------------------------ trees
## Where the corner signs stand (trees and bushes keep clear of them).
var sign_spots: Array[Vector2] = []

func _compute_sign_spots() -> void:
	sign_spots.clear()
	for k in range(24, N - 24):
		if k % 12 != 0:
			continue
		var tk := T[(k - 10 + N) % N].angle_to(T[(k + 10) % N])
		if absf(tk) <= 0.3:
			continue
		var sd := -signf(tk)
		var side := 1 if sd > 0.0 else 0
		var nrm := Vector2(-T[k].y, T[k].x)
		sign_spots.append(P[k] + nrm * sd * (fence_w[k * 2 + side] + xw[k] + 1.1))

func _near_sign(p: Vector2, r: float) -> bool:
	for q in sign_spots:
		if q.distance_squared_to(p) < r * r:
			return true
	return false

## One thick "<" chevron, pointing towards -x, facing +z (both sides drawn).
func _chevron_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var to := Vector3(-0.22, 0, 0)     # tip, outer edge
	var ti := Vector3(0.0, 0, 0)       # tip, inner edge
	var uo := Vector3(0.1, 0.3, 0)
	var ui := Vector3(0.3, 0.3, 0)
	var lo := Vector3(0.1, -0.3, 0)
	var li := Vector3(0.3, -0.3, 0)
	for tri in [[to, uo, ui], [to, ui, ti], [to, ti, li], [to, li, lo]]:
		for face in [1.0, -1.0]:
			st.set_normal(Vector3(0, 0, face))
			var order: Array = tri if face > 0.0 else [tri[0], tri[2], tri[1]]
			for v: Vector3 in order:
				st.add_vertex(v + Vector3(0, 0, 0.004 * face))
	return st.commit()

## Roadside dressing that flicks past and sells the speed: chevron signs on
## the outside of corners, cones at the apex, banners along the straights.
func _build_roadside() -> void:
	var turn := PackedFloat32Array()
	turn.resize(N)
	for k in N:
		var t0 := T[(k - 10 + N) % N]
		var t1 := T[(k + 10) % N]
		turn[k] = t0.angle_to(t1)        # signed: + turns towards the +normal side
	var boards: Array[Transform3D] = []
	var bars: Array[Transform3D] = []
	var sposts: Array[Transform3D] = []
	var rings2: Array[Transform3D] = []
	var lolli: bool = theme.get("wall", "") == "candy"
	var cones: Array[Transform3D] = []
	var rings: Array[Transform3D] = []
	var banner_xf: Array[Transform3D] = []
	var bposts: Array[Transform3D] = []
	var apex_done := -999
	var last_banner := -999
	var banner_side := 1.0
	for k in N:
		if k < 24 or k > N - 24:
			continue                     # keep the start line clear
		var tk := turn[k]
		var nrm := Vector2(-T[k].y, T[k].x)
		var h := TH[k]
		if absf(tk) > 0.3 and k % 12 == 0:
			# chevron sign on the outside, facing the karts coming in
			var sd := -signf(tk)
			var side := 1 if sd > 0.0 else 0
			var fwk := fence_w[k * 2 + side]
			# always behind the wall, raised so it shows over the top of it
			var q := P[k] + nrm * sd * (fwk + xw[k] + 1.1)
			var hf := _fence_ground(q, k, fwk, sd)
			var hg := terrain_h(q.x, q.y)
			h = maxf(hf, hg)
			if open_side[k * 2 + side] == 0 and not _in_other_road(q, k):
				var x := Vector3(nrm.x, 0, nrm.y) * sd
				var zf := -Vector3(T[k].x, 0, T[k].y)
				var b := Basis(x, Vector3.UP, zf).orthonormalized()
				var top := h + (2.2 if lolli else 1.95)
				var c := Vector3(q.x, top, q.y)
				# post from the ground (which may be lower behind the wall) up to the sign
				var plen := top - hg
				sposts.append(Transform3D(b * Basis.from_scale(Vector3(0.12 if not lolli else 0.1, plen, 0.12 if not lolli else 0.1)), Vector3(q.x, hg + plen * 0.5, q.y)))
				if lolli:
					# a giant lollipop: pink disc, white middle, hot-pink arrows
					var disc := b * Basis(Vector3.RIGHT, PI / 2)
					# (sizes are in the sign's own axes: disc thickness is its local y)
					boards.append(Transform3D(disc * Basis.from_scale(Vector3(1.5, 0.12, 1.5)), c))
					rings2.append(Transform3D(disc * Basis.from_scale(Vector3(1.12, 0.14, 1.12)), c + b * Vector3(0, 0, 0.012)))
					for ox: float in [-0.2, 0.2]:
						bars.append(Transform3D(b * Basis.from_scale(Vector3(0.75, 0.75, 1.0)), c + b * Vector3(ox, 0, 0.09)))
				else:
					boards.append(Transform3D(b * Basis.from_scale(Vector3(1.9, 0.95, 0.07)), c))
					# three bold white chevrons pointing into the corner (-x of the board)
					for ox: float in [-0.55, 0.0, 0.55]:
						bars.append(Transform3D(b, c + b * Vector3(ox, 0, 0.045)))
		if absf(tk) > 0.5 and absf(tk) >= absf(turn[(k - 1 + N) % N]) and absf(tk) >= absf(turn[(k + 1) % N]) and k - apex_done > 40:
			# cones on the inside of the apex
			apex_done = k
			var sd2 := signf(tk)
			if open_side[k * 2 + (1 if sd2 > 0.0 else 0)] == 0:
				for o in [-4, 0, 4]:
					var kk: int = (k + o + N) % N
					var nn := Vector2(-T[kk].y, T[kk].x)
					var qc := P[kk] + nn * sd2 * (6.55 + xw[kk])
					if _in_other_road(qc, kk):
						continue
					var hc := road_y(kk, sd2 * 99.0)
					cones.append(Transform3D(Basis(), Vector3(qc.x, hc + 0.28, qc.y)))
					rings.append(Transform3D(Basis(), Vector3(qc.x, hc + 0.3, qc.y)))
		if absf(tk) < 0.08 and absf(turn[(k + 30) % N]) < 0.1 and absf(turn[(k - 30 + N) % N]) < 0.1 and k - last_banner > 150:
			# banner behind the fence on a straight
			var sd3 := banner_side
			var side3 := 1 if sd3 > 0.0 else 0
			var qb := P[k] + nrm * sd3 * (fence_w[k * 2 + side3] + 1.1 + xw[k])
			if open_side[k * 2 + side3] == 0 and not _in_other_road(qb, k):
				last_banner = k
				banner_side = -banner_side
				var tx := Vector3(T[k].x, 0, T[k].y)
				var face := -Vector3(nrm.x, 0, nrm.y) * sd3     # towards the road
				# text reads left-to-right for a racer looking at it from the road
				var bb := Basis((-face).cross(Vector3.UP), Vector3.UP, face).orthonormalized()
				var hb := road_y(k, sd3 * 99.0) if fence_w[k * 2 + side3] <= FENCE + 0.5 else terrain_h(qb.x, qb.y)
				var bc := Vector3(qb.x, hb + 1.55, qb.y)
				banner_xf.append(Transform3D(bb, bc))
				for e: float in [-2.3, 2.3]:
					var pp := bc + tx * e
					bposts.append(Transform3D(Basis().scaled(Vector3(0.12, 1.9, 0.12)), Vector3(pp.x, hb + 0.95, pp.z)))
	var cube := BoxMesh.new()
	var ink := Color("2a1830")
	if not boards.is_empty():
		var chev := _chevron_mesh()
		if lolli:
			var dm := CylinderMesh.new()
			dm.top_radius = 0.5
			dm.bottom_radius = 0.5
			dm.height = 1.0
			dm.radial_segments = 16
			dm.rings = 0
			var stick := CylinderMesh.new()
			stick.top_radius = 0.5
			stick.bottom_radius = 0.5
			stick.height = 1.0
			stick.radial_segments = 6
			stick.rings = 0
			_multimesh(dm, boards, toon(Color("ff4fa0"), false), "LollipopSigns")
			_multimesh(dm, rings2, toon(Color("fff7fb")), "LollipopCentres")
			_multimesh(chev, bars, toon(Color("ff2f7a")), "Chevrons")
			_multimesh(stick, sposts, toon(Color("fffaf4"), false, 0.02), "LollipopSticks")
		else:
			_multimesh(cube, boards, toon(Color("ff3355"), true), "ChevronBoards")
			_multimesh(chev, bars, toon(Color("fffdf5")), "Chevrons")
			_multimesh(cube, sposts, toon(Color("8a8496"), true, 0.02), "SignPosts")
	if not cones.is_empty():
		var cone := CylinderMesh.new()
		cone.top_radius = 0.04
		cone.bottom_radius = 0.24
		cone.height = 0.56
		cone.radial_segments = 8
		var ring := CylinderMesh.new()
		ring.top_radius = 0.135
		ring.bottom_radius = 0.16
		ring.height = 0.1
		ring.radial_segments = 8
		_multimesh(cone, cones, toon(Color("ff7a1a"), true, 0.03), "Cones", SMALL_FAR)
		_multimesh(ring, rings, toon(Color("fffdf5"), true, 0.0), "ConeStripes", SMALL_FAR)
	if not banner_xf.is_empty():
		var bm := BoxMesh.new()
		bm.size = Vector3(5.0, 0.95, 0.08)
		var accent := Color(theme.hills[0]) if theme.has("hills") else Color("ff4f8b")
		_multimesh(bm, banner_xf, toon(accent, true, 0.03), "Banners")
		_multimesh(cube, bposts, toon(_c("post"), true, 0.02), "BannerPosts")
		for xf in banner_xf:
			var lb := Label3D.new()
			lb.text = "CARNAGE KARTS"
			lb.font = load("res://assets/fonts/Fredoka-SemiBold.ttf")
			lb.font_size = 64
			lb.pixel_size = 0.0085
			lb.outline_size = 10
			lb.outline_modulate = ink
			lb.modulate = Color("fff3c4")
			lb.shaded = false
			lb.double_sided = false
			lb.transform = Transform3D(xf.basis, xf.origin + xf.basis.z * 0.05)
			add_child(lb)

## Dash panels: Vector3(first sample, last sample, lateral centre).
var pads: Array[Vector3] = []
const PAD_HALF_LEN := 6        # samples either side of the centre (0.5 m each)
const PAD_HALF_W := 2.7
var uphill_pads := 0

## Track samples where an uphill climb begins: the biggest few, spread out.
func _uphill_pad_spots(avoid: Array[int]) -> Array[int]:
	var look := 24                       # 12 m ahead
	var g := PackedFloat32Array()
	g.resize(N)
	for k in N:
		g[k] = (TH[(k + look) % N] - TH[k]) / (look * SPACING)
	var climbs := []                     # [score, start sample]
	var k := 0
	while k < N:
		if g[k] > 0.055 and g[(k - 1 + N) % N] <= 0.055:
			var e := k
			var rise := 0.0
			while e < k + N and g[e % N] > 0.035:
				e += 1
			rise = TH[(e + look / 2) % N] - TH[k]
			if e - k >= 24 and rise > 1.2:
				climbs.append([rise, k])
			k = e
		k += 1
	climbs.sort_custom(func(x, y): return x[0] > y[0])
	var out: Array[int] = []
	var limit := 3 if N * SPACING > 700.0 else 2
	for c in climbs:
		var at: int = (int(c[1]) + 10) % N  # just into the climb
		var ok := mini(at, N - at) > 70     # not on the start straight
		for o in avoid + out:
			var gap := absi(o - at)
			if mini(gap, N - gap) < 160:
				ok = false
		if ok:
			out.append(at)
		if out.size() >= limit:
			break
	return out

func _build_pads() -> void:
	var centres: Array[int] = []
	if not lay.is_empty() and lay.has("pads"):
		for v: Vector2 in lay.pads:
			var ng := nearest_global(_px(v), 30.0)
			if ng.x >= 0:
				centres.append(int(ng.x))
	var hill := _uphill_pad_spots(centres)
	uphill_pads = hill.size()
	centres.append_array(hill)
	if centres.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in centres:
		var k0 := (k - PAD_HALF_LEN + N) % N
		pads.append(Vector3(k0, (k + PAD_HALF_LEN) % N, 0.0))
		var steps := PAD_HALF_LEN * 2
		for i in steps:
			var a := (k0 + i) % N
			var b := (a + 1) % N
			var na := Vector2(-T[a].y, T[a].x)
			var nb := Vector2(-T[b].y, T[b].x)
			var v0 := float(i) / steps
			var v1 := float(i + 1) / steps
			var pa0 := P[a] - na * PAD_HALF_W
			var pa1 := P[a] + na * PAD_HALF_W
			var pb0 := P[b] - nb * PAD_HALF_W
			var pb1 := P[b] + nb * PAD_HALF_W
			var verts := [[Vector3(pa0.x, road_y(a, -PAD_HALF_W) + 0.03, pa0.y), Vector2(0, v0)], [Vector3(pa1.x, road_y(a, PAD_HALF_W) + 0.03, pa1.y), Vector2(1, v0)],
				[Vector3(pb1.x, road_y(b, PAD_HALF_W) + 0.03, pb1.y), Vector2(1, v1)], [Vector3(pb0.x, road_y(b, -PAD_HALF_W) + 0.03, pb0.y), Vector2(0, v1)]]
			for tri in [[0, 1, 2], [0, 2, 3]]:
				for t: int in tri:
					st.set_uv(verts[t][1])
					st.set_normal(Vector3.UP)
					st.add_vertex(verts[t][0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/boost_pad.gdshader")
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "DashPanels"
	add_child(mi)

## Index of the dash panel at this track sample and lateral offset, or -1.
func pad_at(k: int, lat: float) -> int:
	for i in pads.size():
		var pd := pads[i]
		var k0 := int(pd.x)
		var k1 := int(pd.y)
		var inside := (k >= k0 and k <= k1) if k0 <= k1 else (k >= k0 or k <= k1)
		if inside and absf(lat - pd.z) < PAD_HALF_W + 0.3:
			return i
	return -1

const SHADE_CELL := 4.0
var shade_cells := {}          # Vector2i -> Array of Vector3(x, z, radius)
var trunks: Array[Transform3D] = []
var pines: Array[Transform3D] = []
var rounds: Array[Transform3D] = []
var candy: Array[Transform3D] = []
var sticks: Array[Transform3D] = []
var bushes: Array[Transform3D] = []

func _place_trees() -> void:
	# shade sits a little away from the sun, like a real shadow would
	var ld := Basis.from_euler(Vector3(deg_to_rad(-52.0), deg_to_rad(-35.0), 0.0)) * Vector3(0, 0, -1)
	var sun_off := Vector2(ld.x, ld.z).normalized()
	var placed := 0
	var tries := 0
	var want := int(clampf(520.0 * (ext_x * ext_z) / (84.0 * 84.0), 520.0, 1000.0))
	var lo := Vector2(-ext_x + 3.0, -ext_z + 3.0)
	var hi := -lo
	if not lay.is_empty():
		want = int(lay.get("trees", 1500))
		lo = Vector2(INF, INF)
		hi = -lo
		for v in forest:
			lo = lo.min(v)
			hi = hi.max(v)
	while placed < want and tries < want * 14:
		tries += 1
		var x := rng.randf_range(lo.x, hi.x)
		var z := rng.randf_range(lo.y, hi.y)
		if not lay.is_empty():
			if not Geometry2D.is_point_in_polygon(Vector2(x, z), forest) or lake_e(x, z) < 1.35:
				continue
		var nr := nearest_global(Vector2(x, z), WALL_OUT + XW_MAX + (1.6 if not lay.is_empty() else 3.0))
		if nr.x >= 0 and lat_n(int(nr.x), nr.y) < WALL_OUT + (1.6 if not lay.is_empty() else 3.0):
			continue
		if _near_sign(Vector2(x, z), 3.2):
			continue
		var h := terrain_h(x, z)
		if h < WATER + 0.6 or h > rock_h + 4.0:
			continue
		placed += 1
		var s := rng.randf_range(0.8, 1.35)
		var sc := Vector2(x, z) + sun_off * 0.9 * s
		var key := Vector2i(floori(sc.x / SHADE_CELL), floori(sc.y / SHADE_CELL))
		if not shade_cells.has(key):
			shade_cells[key] = []
		shade_cells[key].append(Vector3(sc.x, sc.y, 2.1 * s))
		var yaw := Basis(Vector3.UP, rng.randf() * TAU)
		var kind := rng.randf()
		var tw: Dictionary = theme.trees
		var c1: float = tw.pine
		var c2: float = c1 + float(tw.round)
		var c3: float = c2 + float(tw.candy)
		if kind < c3:
			_add_obstacle(Vector2(x, z), 0.38 * s)
		if kind < c1:
			trunks.append(Transform3D(yaw.scaled(Vector3(s, s, s)), Vector3(x, h + 0.6 * s, z)))
			pines.append(Transform3D(yaw.scaled(Vector3(s, s, s)), Vector3(x, h + 2.2 * s, z)))
		elif kind < c2:
			trunks.append(Transform3D(yaw.scaled(Vector3(s, s, s)), Vector3(x, h + 0.6 * s, z)))
			rounds.append(Transform3D(yaw.scaled(Vector3(s, s * 0.9, s)), Vector3(x, h + 2.0 * s, z)))
		elif kind < c3:
			sticks.append(Transform3D(yaw.scaled(Vector3(s, s, s)), Vector3(x, h + 0.9 * s, z)))
			candy.append(Transform3D(yaw.scaled(Vector3(s, s, s)), Vector3(x, h + 2.1 * s, z)))
		else:
			bushes.append(Transform3D(yaw.scaled(Vector3(s * 1.3, s * 0.8, s * 1.3)), Vector3(x, h + 0.35 * s, z)))

func _build_trees() -> void:
	if not runoff_rocks.is_empty():
		var rock := SphereMesh.new()
		rock.radius = 1.0
		rock.height = 2.0
		rock.radial_segments = 7
		rock.rings = 3
		_multimesh(rock, runoff_rocks, toon(_c("rock"), true, 0.04), "Rocks")
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.16; trunk.bottom_radius = 0.22; trunk.height = 1.2; trunk.radial_segments = 6
	var pine := CylinderMesh.new()
	pine.top_radius = 0.0; pine.bottom_radius = 1.25; pine.height = 3.0; pine.radial_segments = 7; pine.rings = 1
	var ball := SphereMesh.new()
	ball.radius = 1.2; ball.height = 2.3; ball.radial_segments = 8; ball.rings = 5
	var cball := SphereMesh.new()
	cball.radius = 1.0; cball.height = 1.9; cball.radial_segments = 8; cball.rings = 5
	var stick := CylinderMesh.new()
	stick.top_radius = 0.1; stick.bottom_radius = 0.12; stick.height = 1.8; stick.radial_segments = 6
	var bush := SphereMesh.new()
	bush.radius = 0.8; bush.height = 1.4; bush.radial_segments = 7; bush.rings = 4
	_multimesh(trunk, trunks, toon(_c("trunk"), true, 0.03), "Trunks")
	_multimesh(pine, pines, toon(_c("pine_col"), true, 0.05), "Pines")
	_multimesh(ball, rounds, toon(_c("round_col"), true, 0.05), "RoundTrees")
	_multimesh(stick, sticks, toon(Color("fff4fa"), true, 0.03), "CandySticks")
	_multimesh(cball, candy, toon(_c("candy_col"), true, 0.05), "CandyTrees")
	_multimesh(bush, bushes, toon(_c("bush_col"), true, 0.04), "Bushes", SMALL_FAR)

# ------------------------------------------------------------------ distant scenery
func _build_scenery() -> void:
	var hills: Array[Transform3D] = []
	var hills2: Array[Transform3D] = []
	var clouds: Array[Transform3D] = []
	for i in 46:
		var a := float(i) / 46.0 * TAU + rng.randf() * 0.1
		var r0 := maxf(118.0, maxf(ext_x, ext_z) + 25.0)
		var r := rng.randf_range(r0, r0 + 57.0)
		var s := rng.randf_range(16.0, 34.0)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.6, 1.3), s)), Vector3(cos(a) * r, -4.0, sin(a) * r))
		if i % 3 == 0:
			hills2.append(xf)
		else:
			hills.append(xf)
	for i in 22:
		var a := rng.randf() * TAU
		var r := rng.randf_range(90.0, maxf(170.0, maxf(ext_x, ext_z) + 40.0))
		var y := rng.randf_range(32.0, 52.0)
		for b in 4:
			var s := rng.randf_range(4.0, 8.0)
			clouds.append(Transform3D(Basis().scaled(Vector3(s, s * 0.7, s)), Vector3(cos(a) * r + (b - 1.5) * 6.0, y + sin(b * 1.7) * 1.5, sin(a) * r + rng.randf_range(-3, 3))))
	var hm := SphereMesh.new()
	hm.radius = 1.0; hm.height = 2.0; hm.radial_segments = 9; hm.rings = 5
	var fh := toon(Color(String(theme.hills[0])), true)
	fh.set_shader_parameter("rim_ink", 0.2)
	_multimesh(hm, hills, fh, "FarHills", 0.0, false)
	_multimesh(hm, hills2, toon(Color(String(theme.hills[1])), true), "FarHills2", 0.0, false)
	var cm := SphereMesh.new()
	cm.radius = 1.0; cm.height = 2.0; cm.radial_segments = 8; cm.rings = 5
	var cmat := toon(Color("ffffff"), true)
	cmat.set_shader_parameter("shadow_band", 0.92)
	cmat.set_shader_parameter("shadow_tint", Color("e8dcff"))
	_multimesh(cm, clouds, cmat, "Clouds", 0.0, false)

## Track shape only (no meshes), for menu previews.
static func preview(th: Dictionary) -> PackedVector2Array:
	var w := WorldGen.new()
	w._setup_noise(th)
	w._gen_track()
	var pts := w.P.duplicate()
	w.free()
	return pts
