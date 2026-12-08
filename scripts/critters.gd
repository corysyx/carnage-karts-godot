class_name Critters
extends RefCounted
## The six racers and their low-poly 3D models, built from simple shapes.
## Kart forward is -Z. Named child nodes are animated by Kart:
##   Body (roll/squash) > WheelFL/WheelFR (steer pivots), Wheels/*, Driver (lean)

const SPECIES := [
	{"id": "bunny", "spd": 0.97, "acc": 1.08, "hdl": 1.05, "blurb": "Quick off the line and nimble in the bends.", "name": "Bun-Bun", "fur": Color("f7f2ee"), "fur2": Color("ffb3cf"), "kart": Color("ff6fa8"), "kart2": Color("c94681")},
	{"id": "panda", "spd": 1.04, "acc": 0.93, "hdl": 0.97, "blurb": "Heavy and hard to stop once rolling.", "name": "Pandy", "fur": Color("ffffff"), "fur2": Color("2b2633"), "kart": Color("4fd1a5"), "kart2": Color("2a8f6e")},
	{"id": "fox", "spd": 1.01, "acc": 1.01, "hdl": 1.01, "blurb": "An all-rounder with a sly grin.", "name": "Foxy", "fur": Color("ff8a3d"), "fur2": Color("fff3e6"), "kart": Color("ffd23f"), "kart2": Color("c99a12")},
	{"id": "frog", "spd": 0.98, "acc": 1.03, "hdl": 1.07, "blurb": "Hops round corners like they are nothing.", "name": "Hopper", "fur": Color("7bd65b"), "fur2": Color("e9ffd9"), "kart": Color("5aa7ff"), "kart2": Color("2f6fc4")},
	{"id": "pig", "spd": 1.05, "acc": 0.94, "hdl": 0.95, "blurb": "Top speed king. Corners? Optional.", "name": "Oinkers", "fur": Color("ffb8c9"), "fur2": Color("ff8fab"), "kart": Color("a17cff"), "kart2": Color("6e4ed1")},
	{"id": "kitty", "spd": 1.0, "acc": 1.03, "hdl": 1.03, "blurb": "Light paws, sharp turns, nine lives.", "name": "Mochi", "fur": Color("bdb6cf"), "fur2": Color("ffffff"), "kart": Color("ff5a5a"), "kart2": Color("b83232")},
]
const INK := Color("2a1830")

static func _mi(parent: Node3D, mesh: Mesh, col: Color, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE, outline := 0.022, flat := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = WorldGen.toon(col, flat, outline)
	m.position = pos
	m.rotation = rot
	m.scale = scl
	parent.add_child(m)
	return m

static func _sphere(r: float, seg := 12) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = maxi(4, seg / 2)
	return s

static func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b

static func _cyl(rt: float, rb: float, h: float, seg := 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

static func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 3
	return c

## Points a cone/capsule (whose own axis is +Y) along a direction.
static func _aim(mi: MeshInstance3D, dir: Vector3, scl := Vector3.ONE) -> MeshInstance3D:
	mi.basis = Basis(Quaternion(Vector3.UP, dir.normalized())) * Basis.from_scale(scl)
	return mi

static func _lights(body: Node3D, x: float, y := 0.38, z := -0.98) -> void:
	for sx: float in [-1.0, 1.0]:
		_mi(body, _sphere(0.075, 8), Color("fff7b8"), Vector3(sx * x, y, z), Vector3.ZERO, Vector3.ONE, 0.012)
		_mi(body, _box(0.14, 0.06, 0.03), Color("ff4466"), Vector3(sx * 0.4, 0.42, 0.84), Vector3.ZERO, Vector3.ONE, 0.0)

static func _pipes(body: Node3D) -> void:
	for x: float in [-0.28, 0.28]:
		_mi(body, _cyl(0.07, 0.07, 0.22, 8), Color("9890aa"), Vector3(x, 0.36, 0.9), Vector3(PI / 2, 0, 0), Vector3.ONE, 0.015)

## A proper bucket seat: padded cushion, tilted back with a pad and headrest,
## side bolsters, and a dark footwell for the driver's legs.
static func _build_seat(body: Node3D, kc: Color, k2: Color) -> void:
	var pad := kc.lightened(0.45)
	_mi(body, _box(0.66, 0.02, 0.62), Color("3a2f48"), Vector3(0, 0.495, -0.18), Vector3.ZERO, Vector3.ONE, 0.0)     # footwell
	_mi(body, _box(0.64, 0.1, 0.5), pad, Vector3(0, 0.54, 0.3), Vector3.ZERO, Vector3.ONE, 0.016)                      # cushion
	_mi(body, _box(0.72, 0.6, 0.13), k2, Vector3(0, 0.82, 0.63), Vector3(0.2, 0, 0))                                   # shell
	_mi(body, _box(0.52, 0.42, 0.05), pad, Vector3(0, 0.8, 0.555), Vector3(0.2, 0, 0), Vector3.ONE, 0.0)               # back pad
	_mi(body, _box(0.06, 0.42, 0.055), k2, Vector3(0, 0.8, 0.552), Vector3(0.2, 0, 0), Vector3.ONE, 0.0)               # centre stripe
	_mi(body, _box(0.36, 0.2, 0.13), k2, Vector3(0, 1.17, 0.71), Vector3(0.2, 0, 0), Vector3.ONE, 0.018)               # headrest
	_mi(body, _box(0.26, 0.12, 0.04), pad, Vector3(0, 1.17, 0.64), Vector3(0.2, 0, 0), Vector3.ONE, 0.0)
	for x: float in [-1.0, 1.0]:
		_mi(body, _box(0.11, 0.24, 0.56), k2, Vector3(x * 0.38, 0.62, 0.32), Vector3(0, 0, -x * 0.12), Vector3.ONE, 0.018)  # bolsters
		_mi(body, _box(0.1, 0.34, 0.12), k2, Vector3(x * 0.37, 0.86, 0.58), Vector3(0.2, 0, -x * 0.1), Vector3.ONE, 0.016)  # wings

## One wheel (its axle runs along X): a tyre with rounded shoulders and chunky
## tread blocks, a pale sidewall ring, and a five-spoke rim in the kart's colours
## with a lip and a centre nut on both faces.
static func _build_wheel(spin: Node3D, big: float, kc: Color, k2: Color) -> void:
	var R := 0.24 * big
	var rubber := Color("2d2438")
	_mi(spin, _cyl(R, R, 0.17, 14), rubber, Vector3.ZERO, Vector3(0, 0, PI / 2), Vector3.ONE, 0.02)
	for sx: float in [-1.0, 1.0]:
		# rounded shoulder, sidewall ring, rim lip, dished face, nut
		_mi(spin, _cyl(R * 0.84, R, 0.05, 14), rubber, Vector3(sx * 0.108, 0, 0), Vector3(0, 0, -sx * PI / 2), Vector3.ONE, 0.02)
		_mi(spin, _cyl(R * 0.8, R * 0.8, 0.012, 14), Color("5a4f6c"), Vector3(sx * 0.13, 0, 0), Vector3(0, 0, PI / 2), Vector3.ONE, 0.0)
		_mi(spin, _cyl(R * 0.66, R * 0.66, 0.02, 14), Color("efeaf8"), Vector3(sx * 0.134, 0, 0), Vector3(0, 0, PI / 2), Vector3.ONE, 0.0)
		_mi(spin, _cyl(R * 0.56, R * 0.56, 0.022, 14), k2.darkened(0.25), Vector3(sx * 0.136, 0, 0), Vector3(0, 0, PI / 2), Vector3.ONE, 0.0)
		for i in 5:
			var a := i * TAU / 5.0
			_mi(spin, _box(0.022, R * 0.6, 0.055 * big), kc.lightened(0.25), Vector3(sx * 0.142, cos(a) * R * 0.3, sin(a) * R * 0.3), Vector3(a, 0, 0), Vector3.ONE, 0.0)
		_mi(spin, _sphere(0.055 * big, 8), Color("efeaf8"), Vector3(sx * 0.145, 0, 0), Vector3.ZERO, Vector3(0.5, 1, 1), 0.0)
	# tread: blocks round the rim, staggered left and right
	for i in 12:
		var a := i * TAU / 12.0
		var off := 0.045 if i % 2 == 0 else -0.045
		_mi(spin, _box(0.1, 0.035, 0.075 * big), Color("3d3350"), Vector3(off, cos(a) * (R + 0.008), sin(a) * (R + 0.008)), Vector3(a, 0, 0), Vector3.ONE, 0.0)

## A bendy tube through a list of points (tails): rounded pieces end to end,
## tapering from r0 to r1. cols gives the colour of each piece in turn.
static func _tube(parent: Node3D, pts: Array, r0: float, r1: float, cols: Array, outline := 0.016) -> void:
	var n := pts.size() - 1
	for i in n:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var r := lerpf(r0, r1, float(i) / maxf(1.0, n - 1.0))
		var seg := _mi(parent, _capsule(r, (b - a).length() + r * 2.0), cols[mini(i, cols.size() - 1)], (a + b) * 0.5, Vector3.ZERO, Vector3.ONE, outline)
		_aim(seg, b - a)

## Each racer's kart is built around its animal. Front is -Z, back is +Z.
static func _theme_kart(body: Node3D, sp: Dictionary) -> void:
	var kc: Color = sp.kart
	var k2: Color = sp.kart2
	var fur: Color = sp.fur
	var white := Color("fff8fc")
	_pipes(body)
	match String(sp.id):
		"bunny":
			# Carrot Cruiser: a carrot for a nose, leafy top for a spoiler, cotton tail
			var orange := Color("ff8a2a")
			_mi(body, _cyl(0.05, 0.42, 1.25, 10), orange, Vector3(0, 0.42, -1.08), Vector3(-PI / 2, 0, 0), Vector3(1, 1, 0.66), 0.025)
			for z: float in [-0.72, -1.0, -1.26, -1.48]:
				var rr := 0.05 + (1.0 - (-0.455 - z) / 1.25) * 0.37 + 0.012
				_mi(body, _cyl(rr * 0.94, rr, 0.03, 10), Color("d9581a"), Vector3(0, 0.42, z), Vector3(-PI / 2, 0, 0), Vector3(1, 1, 0.66), 0.0)
			_mi(body, _sphere(1.0, 8), Color.WHITE, Vector3(-0.14, 0.63, -0.9), Vector3(0, 0, 0), Vector3(0.03, 0.012, 0.2), 0.0)
			for i in 5:
				var a := (float(i) - 2.0) * 0.42
				var leaf := _mi(body, _cyl(0.0, 0.12, 0.62, 4), Color("4fc25a") if i % 2 == 0 else Color("3aa84c"), Vector3(sin(a) * 0.34, 0.98 + cos(a) * 0.1, 0.84), Vector3.ZERO, Vector3.ONE, 0.018)
				_aim(leaf, Vector3(sin(a) * 0.8, 1.0, 0.35), Vector3(1, 1, 0.35))
			_mi(body, _sphere(0.2, 10), white, Vector3(0, 0.5, 0.92), Vector3.ZERO, Vector3.ONE, 0.02)
			_lights(body, 0.44, 0.4, -0.7)
		"panda":
			# Bamboo Buggy: panda-face bonnet, bamboo bull bar, rails and spoiler
			var bam := Color("8fd45a")
			var node := Color("5fa03a")
			var black := Color("2b2633")
			_mi(body, _box(0.94, 0.24, 0.5), Color.WHITE, Vector3(0, 0.42, -0.86), Vector3(-0.18, 0, 0))
			for x: float in [-1.0, 1.0]:
				_mi(body, _sphere(0.16, 10), black, Vector3(x * 0.36, 0.6, -0.72), Vector3.ZERO, Vector3(1, 1, 0.6), 0.018)      # ears
				_mi(body, _sphere(0.12, 8), black, Vector3(x * 0.22, 0.47, -1.1), Vector3(0, 0, x * 0.5), Vector3(1, 1.3, 0.35), 0.0)  # eye patches
				_mi(body, _sphere(0.045, 6), Color("fff7b8"), Vector3(x * 0.22, 0.48, -1.14), Vector3.ZERO, Vector3.ONE, 0.0)
				# side rails
				_mi(body, _cyl(0.06, 0.06, 1.5, 8), bam, Vector3(x * 0.58, 0.54, 0.0), Vector3(PI / 2, 0, 0), Vector3.ONE, 0.016)
				for z: float in [-0.5, 0.0, 0.5]:
					_mi(body, _cyl(0.072, 0.072, 0.05, 8), node, Vector3(x * 0.58, 0.54, z), Vector3(PI / 2, 0, 0), Vector3.ONE, 0.0)
				_mi(body, _cyl(0.05, 0.05, 0.42, 8), bam, Vector3(x * 0.36, 0.72, 0.82), Vector3.ZERO, Vector3.ONE, 0.014)
				var lf := _mi(body, _cyl(0.0, 0.16, 0.8, 4), Color("4fc25a"), Vector3(x * 0.34, 0.95, 0.84), Vector3.ZERO, Vector3.ONE, 0.018)
				_aim(lf, Vector3(x, 0.12, 0.25), Vector3(1, 1, 0.3))
			_mi(body, _sphere(0.06, 8), black, Vector3(0, 0.4, -1.13), Vector3.ZERO, Vector3(1.3, 0.8, 0.6), 0.0)
			_mi(body, _cyl(0.07, 0.07, 1.24, 8), bam, Vector3(0, 0.27, -1.16), Vector3(0, 0, PI / 2), Vector3.ONE, 0.016)
			for x: float in [-0.4, 0.0, 0.4]:
				_mi(body, _cyl(0.082, 0.082, 0.05, 8), node, Vector3(x, 0.27, -1.16), Vector3(0, 0, PI / 2), Vector3.ONE, 0.0)
		"fox":
			# Fox Racer: pointed snout nose, ear fins and a big bushy tail
			_mi(body, _cyl(0.05, 0.46, 0.95, 4), fur, Vector3(0, 0.42, -1.0), Vector3(-PI / 2, PI / 4, 0), Vector3(1.25, 1, 0.5), 0.025)
			_mi(body, _cyl(0.05, 0.24, 0.5, 4), sp.fur2, Vector3(0, 0.36, -1.2), Vector3(-PI / 2, PI / 4, 0), Vector3(1.25, 1, 0.42), 0.0)
			_mi(body, _sphere(0.08, 8), INK, Vector3(0, 0.44, -1.47), Vector3.ZERO, Vector3.ONE, 0.0)
			for x: float in [-1.0, 1.0]:
				var ear := _mi(body, _cyl(0.0, 0.2, 0.5, 4), fur, Vector3(x * 0.5, 0.95, 0.6), Vector3.ZERO, Vector3.ONE, 0.02)
				_aim(ear, Vector3(x * 0.3, 1, 0.15), Vector3(1, 1, 0.45))
				var tip := _mi(body, _cyl(0.0, 0.085, 0.2, 4), Color("3a2230"), Vector3(x * 0.545, 1.1, 0.622), Vector3.ZERO, Vector3.ONE, 0.0)
				_aim(tip, Vector3(x * 0.3, 1, 0.15), Vector3(1.05, 1.05, 0.5))
			var tail := _mi(body, _sphere(0.3, 10), fur, Vector3(0, 0.8, 1.12), Vector3.ZERO, Vector3.ONE, 0.025)
			_aim(tail, Vector3(0, 0.75, 1), Vector3(0.85, 1.9, 0.85))
			var tt := _mi(body, _sphere(0.22, 10), sp.fur2, Vector3(0, 1.16, 1.6), Vector3.ZERO, Vector3.ONE, 0.022)
			_aim(tt, Vector3(0, 0.75, 1), Vector3(0.8, 1.3, 0.8))
			_lights(body, 0.42, 0.44, -0.72)
		"frog":
			# Lily Hopper: frog-face bonnet with bulging eye lamps and a lily-pad spoiler
			var green: Color = fur
			_mi(body, _sphere(0.56, 12), green, Vector3(0, 0.4, -0.78), Vector3.ZERO, Vector3(1.0, 0.5, 0.85), 0.025)
			_mi(body, _sphere(0.4, 10), sp.fur2, Vector3(0, 0.3, -0.98), Vector3.ZERO, Vector3(1.0, 0.4, 0.6), 0.0)
			_mi(body, _capsule(0.02, 0.6), INK, Vector3(0, 0.42, -1.25), Vector3(0, 0, PI / 2), Vector3.ONE, 0.0)
			for x: float in [-1.0, 1.0]:
				_mi(body, _sphere(0.17, 10), green, Vector3(x * 0.3, 0.66, -0.82), Vector3.ZERO, Vector3.ONE, 0.02)
				_mi(body, _sphere(0.125, 10), Color("fff7b8"), Vector3(x * 0.3, 0.68, -0.9), Vector3.ZERO, Vector3.ONE, 0.0)
				_mi(body, _sphere(0.06, 8), INK, Vector3(x * 0.3, 0.68, -1.0), Vector3.ZERO, Vector3(1, 1.2, 0.5), 0.0)
				_mi(body, _cyl(0.04, 0.04, 0.34, 6), Color("3aa84c"), Vector3(x * 0.3, 0.72, 0.82), Vector3.ZERO, Vector3.ONE, 0.012)
				_mi(body, _box(0.14, 0.06, 0.03), Color("ff4466"), Vector3(x * 0.4, 0.42, 0.84), Vector3.ZERO, Vector3.ONE, 0.0)
			_mi(body, _cyl(0.62, 0.62, 0.06, 14), Color("4fc25a"), Vector3(0, 0.9, 0.84), Vector3.ZERO, Vector3(1, 1, 0.62), 0.02)
			_mi(body, _cyl(0.0, 0.2, 0.5, 3), Color("2f8f44"), Vector3(0, 0.935, 1.0), Vector3(PI / 2, 0, 0), Vector3(1, 1, 0.02), 0.0)
			for i in 5:
				var a := i * TAU / 5.0
				var petal := _mi(body, _sphere(0.1, 6), Color("ff8fc6"), Vector3(-0.3 + cos(a) * 0.09, 0.98, 0.8 + sin(a) * 0.09), Vector3.ZERO, Vector3(1, 0.6, 1), 0.012)
				petal.rotation.y = -a
			_mi(body, _sphere(0.07, 6), Color("ffd23f"), Vector3(-0.3, 1.02, 0.8), Vector3.ZERO, Vector3.ONE, 0.0)
		"pig":
			# Hog Rod: snout grille, floppy ear fenders, chrome side pipes, curly tail
			var pink: Color = fur
			_mi(body, _box(0.94, 0.3, 0.5), kc.lightened(0.12), Vector3(0, 0.42, -0.84), Vector3(-0.12, 0, 0))
			_mi(body, _cyl(0.33, 0.36, 0.26, 12), pink, Vector3(0, 0.42, -1.14), Vector3(PI / 2, 0, 0), Vector3(1.15, 1, 0.8), 0.025)
			for x: float in [-1.0, 1.0]:
				_mi(body, _sphere(0.08, 8), Color("b34d6b"), Vector3(x * 0.14, 0.43, -1.27), Vector3.ZERO, Vector3(0.8, 1.2, 0.4), 0.0)
				var ear := _mi(body, _cyl(0.0, 0.24, 0.46, 4), sp.fur2, Vector3(x * 0.52, 0.66, -0.66), Vector3.ZERO, Vector3.ONE, 0.02)
				_aim(ear, Vector3(x * 0.9, 0.35, -0.5), Vector3(1, 1, 0.4))
				_mi(body, _cyl(0.06, 0.06, 1.25, 8), Color("d8d0e6"), Vector3(x * 0.6, 0.3, 0.1), Vector3(PI / 2, 0, 0), Vector3.ONE, 0.014)
				_mi(body, _cyl(0.085, 0.06, 0.2, 8), Color("d8d0e6"), Vector3(x * 0.6, 0.3, 0.8), Vector3(PI / 2, 0, 0), Vector3.ONE, 0.014)
				_mi(body, _box(0.14, 0.06, 0.03), Color("ff4466"), Vector3(x * 0.4, 0.42, 0.84), Vector3.ZERO, Vector3.ONE, 0.0)
				_mi(body, _sphere(0.06, 8), Color("fff7b8"), Vector3(x * 0.4, 0.62, -1.02), Vector3.ZERO, Vector3.ONE, 0.01)
			# a proper pig's tail: a short stalk out of the back of the kart, one tight
			# curl (seen from the side), and a little tip flicking up at the end
			var ppts: Array = [Vector3(0, 0.5, 0.76), Vector3(0, 0.52, 0.93)]
			var cc := Vector3(0, 0.64, 1.0)
			for i in 15:
				var ta := -PI / 2 + float(i) / 14.0 * TAU * 1.3
				ppts.append(cc + Vector3(float(i) * 0.011 - 0.02, sin(ta) * 0.115, cos(ta) * 0.115))
			ppts.append(ppts[ppts.size() - 1] + Vector3(0.03, 0.09, 0.05))
			_tube(body, ppts, 0.058, 0.03, [pink], 0.013)
			_mi(body, _sphere(0.085, 8), sp.fur2, Vector3(0, 0.5, 0.83), Vector3.ZERO, Vector3(1.2, 1.2, 0.5), 0.014)      # where it joins
			_mi(body, _box(1.16, 0.08, 0.26), k2, Vector3(0, 0.86, 0.8))
			_mi(body, _box(0.08, 0.3, 0.08), k2, Vector3(-0.4, 0.68, 0.8))
			_mi(body, _box(0.08, 0.3, 0.08), k2, Vector3(0.4, 0.68, 0.8))
		_:
			# Cat-illac: cat-face bonnet with ears and whiskers, paw print, tail up at the back
			_mi(body, _sphere(0.52, 12), kc.lightened(0.12), Vector3(0, 0.42, -0.82), Vector3.ZERO, Vector3(1.0, 0.5, 0.8), 0.025)
			_mi(body, _cyl(0.0, 0.06, 0.1, 3), Color("ff7fa8"), Vector3(0, 0.44, -1.23), Vector3(PI, 0, 0), Vector3(1, 1, 0.5), 0.0)
			for x: float in [-1.0, 1.0]:
				var ear := _mi(body, _cyl(0.0, 0.17, 0.34, 4), kc, Vector3(x * 0.33, 0.72, -0.7), Vector3.ZERO, Vector3.ONE, 0.02)
				_aim(ear, Vector3(x * 0.25, 1, 0), Vector3(1, 1, 0.5))
				var inner := _mi(body, _cyl(0.0, 0.1, 0.22, 4), Color("ffb3cf"), Vector3(x * 0.33, 0.7, -0.745), Vector3.ZERO, Vector3.ONE, 0.0)
				_aim(inner, Vector3(x * 0.25, 1, 0), Vector3(1, 1, 0.3))
				_mi(body, _sphere(0.075, 8), Color("fff7b8"), Vector3(x * 0.26, 0.5, -1.16), Vector3.ZERO, Vector3(1, 1.2, 0.6), 0.012)
				_mi(body, _sphere(0.03, 6), INK, Vector3(x * 0.26, 0.5, -1.21), Vector3.ZERO, Vector3(0.6, 1.6, 0.5), 0.0)
				for yy: float in [-0.05, 0.0, 0.05]:
					_mi(body, _box(0.36, 0.014, 0.014), white, Vector3(x * 0.56, 0.4 + yy, -1.08), Vector3(0, x * 0.5, x * yy * 5.0), Vector3.ONE, 0.0)
				_mi(body, _box(0.14, 0.06, 0.03), Color("ff4466"), Vector3(x * 0.4, 0.42, 0.84), Vector3.ZERO, Vector3.ONE, 0.0)
			# paw print on the bonnet
			_mi(body, _sphere(0.09, 8), Color("ffb3cf"), Vector3(0, 0.665, -0.72), Vector3.ZERO, Vector3(1.2, 0.2, 1), 0.0)
			for x: float in [-0.11, 0.0, 0.11]:
				_mi(body, _sphere(0.045, 6), Color("ffb3cf"), Vector3(x, 0.655, -0.86 - (0.03 if x == 0.0 else 0.0)), Vector3.ZERO, Vector3(1, 0.2, 1), 0.0)
			# a cat's tail: thick and fluffy where it leaves the kart, tabby rings all
			# the way up, a question-mark hook at the top and a white tip
			var cpts: Array = [Vector3(0, 0.5, 0.74), Vector3(0, 0.56, 0.92), Vector3(0, 0.7, 1.07), Vector3(0, 0.88, 1.16), Vector3(0.01, 1.06, 1.2),
				Vector3(0.03, 1.23, 1.18), Vector3(0.06, 1.37, 1.1), Vector3(0.09, 1.44, 0.98), Vector3(0.11, 1.42, 0.86), Vector3(0.12, 1.34, 0.8)]
			var stripe: Color = fur.darkened(0.3)
			var tcols: Array = []
			for k in cpts.size() - 1:
				tcols.append(white if k >= cpts.size() - 3 else (stripe if k % 2 == 1 else fur))
			_tube(body, cpts, 0.085, 0.055, tcols, 0.017)
			_mi(body, _sphere(0.11, 8), fur, Vector3(0, 0.5, 0.82), Vector3.ZERO, Vector3(1.1, 1.1, 0.6), 0.016)           # fluffy base

static var _baked_outline: ShaderMaterial

## Welds every mesh under `root` (except the named child nodes, which move on their
## own) into one mesh: colours go into the vertices and each part's ink outline is
## baked in, so a whole kart body draws in one go instead of sixty.
static func _merge(root: Node3D, skip: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var found: Array = []
	_collect(root, Transform3D.IDENTITY, skip, st, found)
	if found.is_empty():
		return
	for m in found:
		if is_instance_valid(m) and m.get_parent():
			m.get_parent().remove_child(m)
			m.free()
	if _baked_outline == null:
		_baked_outline = ShaderMaterial.new()
		_baked_outline.shader = preload("res://shaders/outline_baked.gdshader")
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := WorldGen.toon(Color.WHITE)
	mat.next_pass = _baked_outline
	mi.material_override = mat
	mi.name = "Merged"
	root.add_child(mi)
	root.move_child(mi, 0)

static func _collect(node: Node, xf: Transform3D, skip: Array, st: SurfaceTool, found: Array) -> void:
	for ch in node.get_children():
		if String(ch.name) in skip or not (ch is Node3D):
			continue
		var cx: Transform3D = xf * (ch as Node3D).transform
		if ch is MeshInstance3D and ch.mesh != null and ch.material_override is ShaderMaterial:
			var mat: ShaderMaterial = ch.material_override
			var col: Color = mat.get_shader_parameter("albedo")
			var width := 0.0
			if mat.next_pass is ShaderMaterial:
				width = float((mat.next_pass as ShaderMaterial).get_shader_parameter("width"))
			var arr: Array = ch.mesh.surface_get_arrays(0)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var ix = arr[Mesh.ARRAY_INDEX]
			var nb := cx.basis.inverse().transposed()
			var count: int = ix.size() if ix != null and ix.size() > 0 else vs.size()
			for k in count:
				var i: int = ix[k] if ix != null and ix.size() > 0 else k
				var v := vs[i]
				var n := ns[i]
				var dir := v.normalized() if v.length() > 0.0001 else n
				var off := cx.basis * (n.lerp(dir, 0.5).normalized() * width)
				st.set_color(col)
				st.set_normal((nb * n).normalized())
				st.set_uv(Vector2(off.x, off.y))
				st.set_uv2(Vector2(off.z, 0.0))
				st.add_vertex(cx * v)
			found.append(ch)
		_collect(ch, cx, skip, st, found)

## Builds a racer: kart + critter driver.
static func build(sp: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var kc: Color = sp.kart
	var k2: Color = sp.kart2
	# chassis
	_mi(body, _box(1.06, 0.26, 1.62), kc, Vector3(0, 0.36, 0.02))
	_mi(body, _box(0.18, 0.03, 1.5), Color("fff8fc"), Vector3(0, 0.5, 0.0), Vector3.ZERO, Vector3.ONE, 0.0)
	_build_seat(body, kc, k2)
	_theme_kart(body, sp)
	# steering wheel
	var tw := TorusMesh.new()
	tw.inner_radius = 0.1
	tw.outer_radius = 0.15
	tw.rings = 12
	tw.ring_segments = 6
	_mi(body, tw, Color("3a2f48"), Vector3(0, 0.74, -0.32), Vector3(-1.1, 0, 0), Vector3.ONE, 0.0)
	_mi(body, _cyl(0.025, 0.025, 0.32, 6), Color("3a2f48"), Vector3(0, 0.62, -0.42), Vector3(-1.1, 0, 0), Vector3.ONE, 0.0)
	# wheels
	var wheels := Node3D.new()
	wheels.name = "Wheels"
	root.add_child(wheels)
	for w in [["WheelFL", Vector3(-0.62, 0.24, -0.58)], ["WheelFR", Vector3(0.62, 0.24, -0.58)], ["WheelRL", Vector3(-0.64, 0.26, 0.6)], ["WheelRR", Vector3(0.64, 0.26, 0.6)]]:
		var piv := Node3D.new()
		piv.name = w[0]
		piv.position = w[1]
		wheels.add_child(piv)
		var spin := Node3D.new()
		spin.name = "Spin"
		piv.add_child(spin)
		_build_wheel(spin, 1.1 if String(w[0]).begins_with("WheelR") else 1.0, kc, k2)
	# driver
	var drv := Node3D.new()
	drv.name = "Driver"
	drv.position = Vector3(0, 0.5, 0.25)
	body.add_child(drv)
	# sat back into the seat: torso leaning on the backrest, knees up, feet on the
	# pedals, elbows bent and both paws on the wheel
	_mi(drv, _sphere(0.26, 10), sp.fur, Vector3(0, 0.26, 0.06), Vector3(0.2, 0, 0), Vector3(1, 1.2, 0.9))
	_mi(drv, _sphere(0.17, 8), sp.fur2, Vector3(0, 0.24, -0.1), Vector3(0.2, 0, 0), Vector3(1, 1.25, 0.5), 0.0)          # tummy
	for x: float in [-1.0, 1.0]:
		var hip := Vector3(x * 0.13, 0.1, -0.02)
		var knee := Vector3(x * 0.17, 0.27, -0.34)
		var foot := Vector3(x * 0.16, 0.08, -0.62)
		_aim(_mi(drv, _capsule(0.085, (knee - hip).length() + 0.17), sp.fur, (hip + knee) * 0.5, Vector3.ZERO, Vector3.ONE, 0.015), knee - hip)
		_aim(_mi(drv, _capsule(0.07, (foot - knee).length() + 0.14), sp.fur, (knee + foot) * 0.5, Vector3.ZERO, Vector3.ONE, 0.015), foot - knee)
		_mi(drv, _sphere(0.1, 8), sp.fur2, foot + Vector3(0, 0.03, -0.05), Vector3(-0.5, 0, 0), Vector3(0.9, 0.7, 1.4), 0.015)
		var sh := Vector3(x * 0.25, 0.42, 0.0)
		var elbow := Vector3(x * 0.33, 0.24, -0.26)
		var hand := Vector3(x * 0.15, 0.27, -0.53)
		_aim(_mi(drv, _capsule(0.06, (elbow - sh).length() + 0.12), sp.fur, (sh + elbow) * 0.5, Vector3.ZERO, Vector3.ONE, 0.015), elbow - sh)
		_aim(_mi(drv, _capsule(0.055, (hand - elbow).length() + 0.11), sp.fur, (elbow + hand) * 0.5, Vector3.ZERO, Vector3.ONE, 0.015), hand - elbow)
		_mi(drv, _sphere(0.085, 8), sp.fur2, hand, Vector3.ZERO, Vector3.ONE, 0.015)
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 0.7, 0.05)
	drv.add_child(head)
	_build_head(head, sp)
	# weld the fixed parts together (the driver, head and wheels still move on their own)
	_merge(body, ["Driver"])
	_merge(drv, ["Head"])
	_merge(head, [])
	for w in wheels.get_children():
		_merge(w.get_node("Spin"), [])
	return root

static func _build_head(h: Node3D, sp: Dictionary) -> void:
	var id: String = sp.id
	var fur: Color = sp.fur
	var f2: Color = sp.fur2
	var r := 0.36
	var hs := Vector3(1.12, 1.0, 1.0) if id == "frog" else Vector3.ONE
	_mi(h, _sphere(r, 14), fur, Vector3.ZERO, Vector3.ZERO, hs, 0.025)
	var eye_y := 0.03
	var eye_x := 0.13
	var eye_z := -r * 0.9
	match id:
		"bunny":
			for x in [-0.13, 0.13]:
				var ear := _mi(h, _capsule(0.085, 0.62), fur, Vector3(x, r + 0.24, 0.02), Vector3(0, 0, -x * 1.1), Vector3.ONE, 0.02)
				_mi(ear, _capsule(0.045, 0.44), f2, Vector3(0, 0.02, -0.05), Vector3.ZERO, Vector3(1, 1, 0.5), 0.0)
			_mi(h, _sphere(0.04, 8), Color("ff7fa8"), Vector3(0, -0.04, -r * 0.99), Vector3.ZERO, Vector3.ONE, 0.0)
		"panda":
			for x in [-0.25, 0.25]:
				_mi(h, _sphere(0.1, 8), f2, Vector3(x, r * 0.78, 0.0), Vector3.ZERO, Vector3(1, 1, 0.7), 0.015)
				_mi(h, _sphere(0.085, 8), f2, Vector3(x * 0.55, eye_y, -r * 0.86), Vector3(0, 0, x * 2.0), Vector3(1, 1.3, 0.5), 0.0)
			_mi(h, _sphere(0.045, 8), Color("2b2633"), Vector3(0, -0.06, -r * 0.99), Vector3.ZERO, Vector3(1.2, 0.8, 1), 0.0)
		"fox", "kitty":
			var ec := fur
			var ic := Color("3a2230") if id == "fox" else Color("ffb3cf")
			for x in [-0.2, 0.2]:
				var ear := _mi(h, _cyl(0.0, 0.13, 0.3, 4), ec, Vector3(x, r * 0.85, 0.0), Vector3(0, PI / 4, -x * 1.4), Vector3(1, 1, 0.55), 0.018)
				_mi(ear, _cyl(0.0, 0.08, 0.2, 4), ic, Vector3(0, -0.02, -0.035), Vector3.ZERO, Vector3(1, 1, 0.5), 0.0)
			var snout := _mi(h, _sphere(0.17, 10), f2, Vector3(0, -0.1, -r * 0.78), Vector3.ZERO, Vector3(1.15 if id == "fox" else 1.0, 0.75, 0.9 if id == "fox" else 0.6), 0.015)
			snout.name = "Snout"
			_mi(h, _sphere(0.045, 8), INK if id == "fox" else Color("ff7fa8"), Vector3(0, -0.04, -r - (0.1 if id == "fox" else 0.0)), Vector3.ZERO, Vector3.ONE, 0.0)
			if id == "kitty":
				for x in [-1.0, 1.0]:
					for yy in [-0.07, -0.12]:
						_mi(h, _box(0.22, 0.008, 0.008), INK, Vector3(x * 0.2, yy, -r * 0.85), Vector3(0, 0, x * (yy + 0.1) * 2.0), Vector3.ONE, 0.0)
		"frog":
			eye_x = 0.17
			eye_y = r * 0.78
			eye_z = -r * 0.45
			for x in [-0.17, 0.17]:
				_mi(h, _sphere(0.13, 10), fur, Vector3(x, r * 0.72, -0.08), Vector3.ZERO, Vector3.ONE, 0.018)
				_mi(h, _sphere(0.095, 10), Color.WHITE, Vector3(x, r * 0.76, -0.16), Vector3.ZERO, Vector3.ONE, 0.0)
			_mi(h, _capsule(0.018, 0.34), INK, Vector3(0, -0.08, -r * 0.93), Vector3(0, 0, PI / 2), Vector3.ONE, 0.0)
		"pig":
			for x in [-0.2, 0.2]:
				_mi(h, _cyl(0.0, 0.12, 0.24, 4), f2, Vector3(x, r * 0.8, 0.02), Vector3(0.5, PI / 4, -x * 2.2), Vector3(1, 1, 0.5), 0.018)
			_mi(h, _cyl(0.12, 0.12, 0.12, 10), f2, Vector3(0, -0.06, -r * 0.95), Vector3(PI / 2, 0, 0), Vector3(1, 1, 0.8), 0.015)
			for x in [-0.045, 0.045]:
				_mi(h, _sphere(0.025, 6), Color("b34d6b"), Vector3(x, -0.06, -r * 0.95 - 0.06), Vector3.ZERO, Vector3.ONE, 0.0)
	# eyes, glints and blush
	for x in [-eye_x, eye_x]:
		var e := _mi(h, _sphere(0.055 if id != "panda" else 0.04, 8), INK, Vector3(x, eye_y, eye_z - (0.05 if id == "frog" else 0.0)), Vector3.ZERO, Vector3(1, 1.15, 0.6), 0.0)
		_mi(e, _sphere(0.018, 6), Color.WHITE, Vector3(-0.015, 0.02, -0.035), Vector3.ZERO, Vector3.ONE, 0.0)
		if id != "frog":
			_mi(h, _sphere(0.06, 8), Color("ff8fb3"), Vector3(x * 1.75, -0.06, -r * 0.8), Vector3(0, -x * 3.0, 0), Vector3(1, 0.6, 0.3), 0.0)

## Charred wreck pieces + bone, shown while a racer is knocked out.
static func build_bone() -> Node3D:
	var b := Node3D.new()
	_mi(b, _capsule(0.05, 0.5), Color("fff7e8"), Vector3.ZERO, Vector3(0, 0, PI / 2), Vector3.ONE, 0.015)
	for x in [-0.25, 0.25]:
		for z in [-0.05, 0.05]:
			_mi(b, _sphere(0.065, 8), Color("fff7e8"), Vector3(x, 0, z), Vector3.ZERO, Vector3.ONE, 0.012)
	return b

static func build_ghost() -> Node3D:
	var g := Node3D.new()
	_mi(g, _capsule(0.3, 0.9), Color("f6f2ff"), Vector3(0, 0.45, 0), Vector3.ZERO, Vector3.ONE, 0.02)
	var halo := TorusMesh.new()
	halo.inner_radius = 0.18
	halo.outer_radius = 0.24
	_mi(g, halo, Color("ffd84a"), Vector3(0, 1.05, 0), Vector3.ZERO, Vector3.ONE, 0.0)
	for x in [-0.1, 0.1]:
		_mi(g, _box(0.1, 0.02, 0.02), INK, Vector3(x, 0.62, -0.29), Vector3(0, 0, 0.785), Vector3.ONE, 0.0)
		_mi(g, _box(0.1, 0.02, 0.02), INK, Vector3(x, 0.62, -0.29), Vector3(0, 0, -0.785), Vector3.ONE, 0.0)
	return g
