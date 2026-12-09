class_name Gore
extends Node3D
## Particles and decals: blood droplets, fur chunks, eyeballs, sparks,
## confetti, fire, water splashes, and blood pools / tyre tracks that stay
## on the ground for the rest of the race. Everything is drawn with a few
## MultiMeshes so it stays cheap on phones.

const MAX_P := 900
const MAX_D := 1400
const BLOOD := [Color("be0a18"), Color("96061a"), Color("dc1e28"), Color("78040e")]
const CONF := [Color("ff6fa8"), Color("ffe36e"), Color("6edcff"), Color("a0ff8c"), Color("c896ff")]

var race: Node
var world: WorldGen
var level := 1
# particle state (struct of arrays)
var p_pos := PackedVector3Array()
var p_vel := PackedVector3Array()
var p_life := PackedFloat32Array()
var p_size := PackedFloat32Array()
var p_type := PackedByteArray()   # 0 blood, 1 fur chunk, 2 eye, 3 spark, 4 confetti, 5 fire, 6 splash, 7 puff, 8 smoke (rises), 9 meat chunk, 10 bone
var p_col := PackedColorArray()
var p_ang := PackedFloat32Array()   # tumble angle (chunks, bones, eyes)
var p_seed := PackedFloat32Array()  # picks each one's tumble axis and speed
var mm_blood: MultiMesh
var mm_lump: MultiMesh
var mm_bone: MultiMesh
const MAX_BLOOD := 520
const MAX_GIB := 96
const MEAT := [Color("d8283c"), Color("b01428"), Color("f0647a"), Color("8c1020")]
var count := 0
var mm_cube: MultiMesh
var mm_ball: MultiMesh
var mm_dec: MultiMesh
var mm_skid: MultiMesh
var skid_n := 0
const MAX_SKID := 420
var mm_puff: MultiMesh
var mm_flame: MultiMesh           # fire puffs (inky = 0) use the flame drawing instead of the cloud
var mm_glow: MultiMesh            # additive light halos
const MAX_GLOW := 420
var halos: Array = []             # one-frame halos asked for by other code: [pos, colour, size]
const MAX_PUFF := 260
# anime impact sprites: 0 = hit star, 1 = electric burst, 2 = ground shockwave ring
var mm_fx: Array[MultiMesh] = []
const MAX_FX := 28
var fx: Array = []                # [kind, pos, size0, size1, life, max_life, colour, roll]
const INKC := Color("2a1830")
var dec_n := 0
var dec_cells := {}

func setup(r: Node, w: WorldGen) -> void:
	race = r
	world = w
	p_pos.resize(MAX_P); p_vel.resize(MAX_P); p_life.resize(MAX_P); p_size.resize(MAX_P); p_type.resize(MAX_P); p_col.resize(MAX_P); p_ang.resize(MAX_P); p_seed.resize(MAX_P)
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	var ball := SphereMesh.new()
	ball.radius = 0.5; ball.height = 1.0; ball.radial_segments = 8; ball.rings = 4
	mm_cube = _mm(cube, MAX_P, true)
	mm_ball = _mm_shader(ball, 64, preload("res://shaders/fx_eye.gdshader"), {})
	var gib := preload("res://shaders/fx_gib.gdshader")
	var drop := SphereMesh.new()
	drop.radius = 0.5; drop.height = 1.0; drop.radial_segments = 10; drop.rings = 5
	mm_blood = _mm_shader(drop, MAX_BLOOD, gib, {"ink": Color("7a0a18"), "rim": 0.16})
	mm_lump = _mm_shader(_lump_mesh(), MAX_GIB, gib, {})
	mm_bone = _mm_shader(_bone_mesh(), MAX_GIB, gib, {})
	var pb := SphereMesh.new()
	pb.radius = 0.5; pb.height = 1.0; pb.radial_segments = 10; pb.rings = 5
	# puffs are drawn with a hand-drawn cloud sprite (made with SpriteCook), facing the camera
	var pq := QuadMesh.new()
	pq.size = Vector2(1.25, 1.25)
	mm_puff = _mm_shader(pq, MAX_PUFF, preload("res://shaders/fx_sprite.gdshader"), {"tex": preload("res://assets/fx/smoke_puff.png")})
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	mm_flame = _mm_shader(pq, MAX_PUFF, preload("res://shaders/fx_sprite.gdshader"), {"tex": preload("res://assets/fx/flame.png")})
	mm_glow = _mm_shader(quad, MAX_GLOW, preload("res://shaders/fx_glow.gdshader"), {})
	(mm_puff_node(mm_puff)).material_override.render_priority = 3
	(mm_puff_node(mm_flame)).material_override.render_priority = 4
	(mm_puff_node(mm_glow)).material_override.render_priority = 5
	mm_fx = [
		_mm_shader(quad, MAX_FX, preload("res://shaders/fx_star_sprite.gdshader"), {"tex": preload("res://assets/fx/hit_star.png")}),
		_mm_shader(quad, MAX_FX, preload("res://shaders/fx_star.gdshader"), {"spikes": 14.0, "sharp": 9.0, "inner": 0.16}),
		_mm_shader(plane, MAX_FX, preload("res://shaders/fx_ring.gdshader"), {}),
	]
	# Splats don't write depth and are drawn after all solid geometry, in a fixed
	# order on top of the ground, so overlapping ones never flicker.
	var flat := PlaneMesh.new()
	flat.size = Vector2(2, 2)
	mm_dec = _mm_shader(flat, MAX_D, preload("res://shaders/fx_splat.gdshader"), {})
	mm_skid = _mm_shader(flat, MAX_SKID, preload("res://shaders/fx_splat.gdshader"), {"boxy": true})

func _mm(mesh: Mesh, n: int, lit: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	if not lit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.roughness = 1.0
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 500.0
	add_child(mi)
	return mm

func _mm_shader(mesh: Mesh, n: int, shader: Shader, params: Dictionary) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for k in params:
		mat.set_shader_parameter(k, params[k])
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 500.0
	add_child(mi)
	return mm

## A lumpy low-poly chunk (a ball with its points pushed in and out).
func _lump_mesh() -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = 0.5; sm.height = 1.0; sm.radial_segments = 7; sm.rings = 4
	var arr := sm.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in vs.size():
		var v := vs[i]
		# hash of the position, so shared points move together and no cracks open
		var h := fposmod(sin(v.x * 12.9898 + v.y * 78.233 + v.z * 37.719) * 43758.5453, 1.0)
		vs[i] = v * (0.72 + 0.5 * h) * Vector3(1.15, 0.8, 0.95)
	arr[Mesh.ARRAY_VERTEX] = vs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## A cartoon bone: a shaft with two knobs on each end (length 1 along Y).
func _bone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.09; shaft.bottom_radius = 0.09; shaft.height = 0.8; shaft.radial_segments = 6; shaft.rings = 0
	st.append_from(shaft, 0, Transform3D.IDENTITY)
	var knob := SphereMesh.new()
	knob.radius = 0.15; knob.height = 0.3; knob.radial_segments = 6; knob.rings = 3
	for y: float in [-0.42, 0.42]:
		for x: float in [-0.1, 0.1]:
			st.append_from(knob, 0, Transform3D(Basis(), Vector3(x, y, 0)))
	return st.commit()

func mm_puff_node(mm: MultiMesh) -> MultiMeshInstance3D:
	for ch in get_children():
		if ch is MultiMeshInstance3D and ch.multimesh == mm:
			return ch
	return null

## A soft glow for this frame only (call every frame while something is alight).
func halo(p: Vector3, col: Color, size: float, strength := 0.5) -> void:
	col.a = strength
	halos.append([p, col, size])

func reset() -> void:
	_clear_bodies()
	fx.clear()
	skid_n = 0
	mm_skid.visible_instance_count = 0
	count = 0
	dec_n = 0
	dec_cells.clear()
	mm_dec.visible_instance_count = 0

# ---- Physics test: chunks, bones and eyeballs are real rigid bodies (Jolt)
var phys_on: bool = str(ProjectSettings.get_setting("physics/3d/physics_engine", "")) == "Jolt Physics"
var bodies: Array = []            # [RigidBody3D, type, colour, size, seconds left, was falling, drip timer]
const MAX_BODIES := 40
var kart_bodies := {}             # kart -> AnimatableBody3D, so karts knock the pieces about
var gib_mat: PhysicsMaterial

func _spawn_body(p: Vector3, v: Vector3, type: int, col: Color, size: float, life: float) -> void:
	if bodies.size() >= MAX_BODIES:
		bodies[0][0].queue_free()
		bodies.remove_at(0)
	if gib_mat == null:
		gib_mat = PhysicsMaterial.new()
		gib_mat.bounce = 0.35
		gib_mat.friction = 0.8
	var rb := RigidBody3D.new()
	rb.collision_layer = 2
	rb.collision_mask = 3
	rb.mass = 0.6 if type == 10 else 1.0
	rb.physics_material_override = gib_mat
	rb.linear_damp = 0.05
	rb.angular_damp = 0.4
	rb.continuous_cd = true
	var cs := CollisionShape3D.new()
	if type == 10:
		var cap := CapsuleShape3D.new()
		cap.radius = 0.13 * size
		cap.height = 1.0 * size
		cs.shape = cap
	else:
		var sph := SphereShape3D.new()
		sph.radius = (0.5 if type == 2 else 0.38) * size
		cs.shape = sph
	rb.add_child(cs)
	add_child(rb)
	rb.global_position = p + Vector3(randf_range(-0.3, 0.3), randf_range(0.0, 0.4), randf_range(-0.3, 0.3))
	rb.linear_velocity = v * 0.55
	rb.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
	bodies.append([rb, type, col, size, minf(life, 9.0) + 5.0, false, 0.0])

func _clear_bodies() -> void:
	for b in bodies:
		b[0].queue_free()
	bodies.clear()

## Karts get a solid box that follows them, so driving through a pile scatters it.
func _physics_process(_dt: float) -> void:
	if not phys_on or race == null:
		return
	for k in race.racers:
		if not kart_bodies.has(k) or not is_instance_valid(kart_bodies[k]):
			var ab := AnimatableBody3D.new()
			ab.collision_layer = 1
			ab.collision_mask = 0
			ab.sync_to_physics = false
			var bs := BoxShape3D.new()
			bs.size = Vector3(1.5, 1.0, 2.3)
			var c := CollisionShape3D.new()
			c.shape = bs
			c.position = Vector3(0, 0.55, 0)
			ab.add_child(c)
			add_child(ab)
			kart_bodies[k] = ab
		var ab2: AnimatableBody3D = kart_bodies[k]
		if is_instance_valid(k) and k.ko <= 0.0:
			ab2.global_transform = Transform3D(Basis(Vector3.UP, atan2(-cos(k.a), -sin(k.a))), Vector3(k.pos.x, k.z, k.pos.y))
		else:
			ab2.global_position = Vector3(0, -200, 0)
	for k in kart_bodies.keys():
		if not is_instance_valid(k) or not race.racers.has(k):
			if is_instance_valid(kart_bodies[k]):
				kart_bodies[k].queue_free()
			kart_bodies.erase(k)

func _add(p: Vector3, v: Vector3, type: int, col: Color, size: float, life: float) -> void:
	if phys_on and (type == 1 or type == 9 or type == 10 or type == 2) and level > 0:
		_spawn_body(p, v, type, col, size, life)
		return
	if count >= MAX_P:
		return
	if type == 3:
		size *= randf_range(0.6, 1.6)          # no two sparks the same
	p_pos[count] = p; p_vel[count] = v; p_type[count] = type; p_col[count] = col; p_size[count] = size; p_life[count] = life
	p_ang[count] = randf() * TAU; p_seed[count] = randf()
	count += 1

func spark(p: Vector3, col: Color) -> void:
	_add(p, Vector3(randf_range(-2, 2), randf_range(0, 2.5), randf_range(-2, 2)), 3, col, 0.1, 0.3)

func sparkle(p: Vector3, n: int, cols: Array = CONF) -> void:
	for i in n:
		var a := randf() * TAU
		var s := randf_range(2.5, 7.5)
		_add(p, Vector3(cos(a) * s, randf_range(-3, 7), sin(a) * s), 3, cols[i % cols.size()], 0.14, randf_range(0.4, 0.7))

## A cel smoke/fire ball. inky: 0 = glowing (fire), 1 = dark-rimmed (smoke). rises: drifts upward.
func puff(p: Vector3, v: Vector3, col: Color, size: float, life: float, inky := 0.0, rises := false) -> void:
	col.a = inky
	if count >= MAX_P:
		return
	_add(p, v, 8 if rises else 7, col, size * randf_range(0.7, 1.4), life)
	p_ang[count - 1] = life               # full lifetime, so it can grow and fade by age

func _sprite(kind: int, p: Vector3, s0: float, s1: float, life: float, col: Color) -> void:
	if fx.size() >= MAX_FX * 2:
		return
	fx.append([kind, p, s0, s1, life, life, col, randf() * TAU])

## Anime hit spark: a spiky star that snaps out and hollows away.
func impact(p: Vector3, col: Color, size := 2.4) -> void:
	size *= randf_range(0.8, 1.3)
	_sprite(0, p, size * 0.35, size, randf_range(0.2, 0.28), col)

## Electric burst: lots of thin needles.
func zap(p: Vector3, col: Color, size := 3.2) -> void:
	_sprite(1, p, size * 0.5, size, 0.2, col)

## Shockwave ring spreading over the ground.
func ring(p: Vector3, col: Color, size := 4.0, life := 0.35) -> void:
	_sprite(2, p + Vector3(0, 0.08, 0), size * 0.2, size, life, col)

## Layered cel explosion: flash star, shockwave, white-hot core, fire, then smoke.
func explosion(p: Vector3, n := 26) -> void:
	var k := clampf(n / 26.0, 0.45, 1.2)
	impact(p, Color("ffd23f"), 4.2 * k)
	ring(p - Vector3(0, 0.25, 0), Color("ffb347"), 6.0 * k)
	puff(p, Vector3.ZERO, Color.WHITE, 1.5 * k, 0.16)
	for i in int(7 * k):
		var a := randf() * TAU
		var s := randf_range(1.5, 5.0) * k
		puff(p, Vector3(cos(a) * s, randf_range(1.0, 4.5), sin(a) * s), [Color("ffe65a"), Color("ff9a3c"), Color("ff5a3c")][i % 3], randf_range(0.7, 1.15) * k, randf_range(0.28, 0.45))
	for i in int(6 * k):
		var a := randf() * TAU
		var s := randf_range(2.0, 4.5) * k
		puff(p + Vector3(0, 0.3, 0), Vector3(cos(a) * s, randf_range(1.5, 3.5), sin(a) * s), Color("5a5470") if i % 2 == 0 else Color("7d7694"), randf_range(0.7, 1.2) * k, randf_range(0.6, 0.95), 1.0, true)
	for i in int(n * 0.6):
		var a := randf() * TAU
		var s := randf_range(8.0, 17.0)
		_add(p, Vector3(cos(a) * s, randf_range(1.0, 9.0), sin(a) * s), 3, Color("ffe65a") if i % 2 == 0 else Color.WHITE, 0.12, randf_range(0.25, 0.45))

## Gooey splat (slime puddle hit).
func goo(p: Vector3) -> void:
	impact(p, Color("86e65f"), 3.0)
	ring(p - Vector3(0, 0.3, 0), Color("86e65f"), 4.0)
	for i in 9:
		var a := randf() * TAU
		var s := randf_range(2.0, 6.0)
		puff(p, Vector3(cos(a) * s, randf_range(3.0, 7.0), sin(a) * s), Color("86e65f") if i % 3 else Color("c4f89a"), randf_range(0.25, 0.5), randf_range(0.35, 0.6), 0.6)

## Small pop used for pickups, blocks and the like: star + ring + streaks.
func pop(p: Vector3, col: Color, size := 2.6) -> void:
	impact(p, col, size)
	ring(p - Vector3(0, 0.6, 0), col, size * 1.3, 0.3)

func splash(p: Vector3) -> void:
	for i in 30:
		var a := randf() * TAU
		var s := randf() * 7.0
		_add(p + Vector3(0, 0.3, 0), Vector3(cos(a) * s, randf_range(10, 25), sin(a) * s), 6, Color("c8ebff"), 0.22, 1.5)

## The big one: a racer gets splattered.
func splat(p: Vector3, sp: Dictionary, dir_a: float) -> void:
	if level == 0:
		for i in 60:
			var a := randf() * TAU
			var s := randf_range(2.5, 14.0)
			_add(p, Vector3(cos(a) * s, randf_range(8, 28), sin(a) * s), 4, CONF[i % CONF.size()], 0.2, 2.4)
		return
	var m := 2.2 if level == 2 else 1.0
	var d := Vector3(cos(dir_a), 0, sin(dir_a))
	# a burst of blood in every direction...
	for i in int(70 * m):
		var a := randf() * TAU
		var s := randf() * 14.0
		_add(p, Vector3(cos(a) * s, randf_range(5, 28), sin(a) * s) + d * 6.0, 0, BLOOD[randi() % 4], randf_range(0.14, 0.32), 4.0)
	# ...a fast spray along the direction of the hit...
	for i in int(34 * m):
		var a := dir_a + randf_range(-0.45, 0.45)
		var s := randf_range(12, 32)
		_add(p, Vector3(cos(a) * s, randf_range(2, 10), sin(a) * s), 0, BLOOD[randi() % 4], randf_range(0.12, 0.22), 4.0)
	# ...and a slow fountain that rains down a moment later
	for i in int(14 * m):
		var a := randf() * TAU
		_add(p, Vector3(cos(a) * 2.5, randf_range(28, 40), sin(a) * 2.5), 0, BLOOD[randi() % 4], randf_range(0.16, 0.26), 5.0)
	# fur chunks in the racer's colours
	for i in int(6 * m):
		var a := randf() * TAU
		var s := randf_range(4, 15)
		var col: Color = [sp.fur2, sp.fur, sp.kart][i % 3]
		_add(p, Vector3(cos(a) * s, randf_range(12, 35), sin(a) * s), 1, col, randf_range(0.35, 0.6), 9.0)
	# meat chunks
	for i in int(6 * m):
		var a := randf() * TAU
		var s := randf_range(4, 16)
		_add(p, Vector3(cos(a) * s, randf_range(10, 32), sin(a) * s) + d * 4.0, 9, MEAT[i % 4], randf_range(0.3, 0.62), 9.0)
	# bones
	for i in int(4 * m):
		var a := randf() * TAU
		var s := randf_range(5, 14)
		_add(p, Vector3(cos(a) * s, randf_range(14, 34), sin(a) * s), 10, Color("fff7e8") if i % 3 else Color("f0dcc0"), randf_range(0.7, 1.15), 9.0)
	for i in (4 if level == 2 else 2):
		var a := randf() * TAU
		_add(p, Vector3(cos(a) * 6.0, randf_range(18, 30), sin(a) * 6.0), 2, Color.WHITE, 0.3, 9.0)
	stain(Vector2(p.x, p.z), p.y, 1.25 * sqrt(m), 1.0)
	for i in int(5 * m):
		stain(Vector2(p.x + randf_range(-2.5, 2.5), p.z + randf_range(-2.5, 2.5)), p.y, randf_range(0.45, 0.9), 0.9)
	# a long smear along the direction of the hit
	for i in 3:
		var off := 1.6 + i * 1.5
		stain(Vector2(p.x + d.x * off, p.z + d.z * off), p.y, 0.9 - i * 0.18, 0.9, dir_a, 2.0)

## dir/stretch: pull the splat out along a direction (blood that landed while flying sideways).
func stain(xz: Vector2, y: float, r: float, strength: float, dir := INF, stretch := 1.0) -> void:
	if level == 0:
		return
	var nr := world.nearest_global(xz, 10.0)
	if nr.x >= 0:
		# keep splats off the fence: shrink ones that would spill past it
		var lat := absf(nr.y)
		var fw: float = world.fence_at(int(nr.x), nr.y)
		if lat < fw and not world.is_open(int(nr.x), nr.y):
			r = minf(r, maxf(0.15, (fw - 0.25 - lat) / 1.25))
	var gy := _gnd(xz, nr)
	# tilt the splat to the ground under it
	var gx := _gnd(xz + Vector2(0.5, 0), nr) - _gnd(xz - Vector2(0.5, 0), nr)
	var gz := _gnd(xz + Vector2(0, 0.5), nr) - _gnd(xz - Vector2(0, 0.5), nr)
	var n := Vector3(-gx, 1.0, -gz).normalized()
	var k := dec_n % MAX_D
	var col: Color = BLOOD[randi() % 4].darkened(randf() * 0.2)
	# the splat shape fills about half of its quad, so the quad is drawn bigger
	var q := r * 1.7
	var b := Basis(Vector3.UP, randf() * TAU) * Basis.from_scale(Vector3(q * randf_range(0.85, 1.2), 1, q * randf_range(0.75, 1.0)))
	if dir != INF:
		b = Basis(Vector3.UP, -dir) * Basis.from_scale(Vector3(q * stretch, 1, q * 0.8))
	if n.y < 0.9999:
		b = Basis(Quaternion(Vector3.UP, n)) * b
	mm_dec.set_instance_transform(k, Transform3D(b, Vector3(xz.x, gy + 0.04, xz.y)))
	col = col.lerp(Color("5a0610"), 1.0 - strength)
	col.a = randf() * 0.98                      # the shader uses this as the splat's shape seed
	mm_dec.set_instance_color(k, col)
	dec_n += 1
	mm_dec.visible_instance_count = mini(dec_n, MAX_D)
	if strength > 0.5:
		dec_cells[Vector2i(floori(xz.x), floori(xz.y))] = true

func track(xz: Vector2, y: float, a: float, s: float) -> void:
	if level == 0:
		return
	var k := dec_n % MAX_D
	var b := Basis(Vector3.UP, -a) * Basis.from_scale(Vector3(0.22, 1, 0.12))
	mm_dec.set_instance_transform(k, Transform3D(b, Vector3(xz.x, y + 0.035, xz.y)))
	var tc := Color("8a0a14").lerp(Color("5a1018"), 1.0 - s)
	tc.a = 1.0                                   # plain oval
	mm_dec.set_instance_color(k, tc)
	dec_n += 1
	mm_dec.visible_instance_count = mini(dec_n, MAX_D)

## Tyre line: a dark strip on the road from where a sliding wheel was to where it is now.
func skid(p0: Vector3, p1: Vector3) -> void:
	var d := p1 - p0
	var ln := d.length()
	if ln < 0.02:
		return
	var x := d / ln
	var zv := x.cross(Vector3.UP)
	if zv.length_squared() < 0.001:
		return
	zv = zv.normalized()
	var k := skid_n % MAX_SKID
	mm_skid.set_instance_transform(k, Transform3D(Basis(x * (ln * 0.5 + 0.04), zv.cross(x), zv * 0.075), (p0 + p1) * 0.5 + Vector3(0, 0.03, 0)))
	mm_skid.set_instance_color(k, Color(0.15, 0.11, 0.18, 1.0))
	skid_n += 1
	mm_skid.visible_instance_count = mini(skid_n, MAX_SKID)

func _gnd(xz: Vector2, nr: Vector3) -> float:
	if nr.x >= 0:
		return world.ground(xz, world.nearest_local(xz, int(nr.x), 4)).x
	return world.terrain_h(xz.x, xz.y)

func blood_near(xz: Vector2) -> bool:
	return dec_cells.has(Vector2i(floori(xz.x), floori(xz.y)))

func _process(dt: float) -> void:
	if race == null or race.paused:
		return
	dt = minf(dt, 0.05)
	var i := count - 1
	while i >= 0:
		p_life[i] -= dt
		if p_life[i] <= 0.0:
			_kill(i)
			i -= 1
			continue
		var t := p_type[i]
		var pp := p_pos[i]
		var vv := p_vel[i]
		if t == 3 or t == 5 or t == 7 or t == 8:
			pp += vv * dt
			vv *= 1.0 - (4.5 if t >= 7 else 2.5) * dt
			if t == 5:
				vv.y += 10.0 * dt
			elif t == 8:
				vv.y += 6.0 * dt
			p_pos[i] = pp
			p_vel[i] = vv
			i -= 1
			continue
		vv.y -= 57.5 * dt
		pp += vv * dt
		var gy := maxf(world.terrain_h(pp.x, pp.z), WorldGen.WATER)
		if pp.y < gy + 1.2:
			# close to the ground: check for road (which sits above the terrain under it)
			var nr := world.nearest_global(Vector2(pp.x, pp.z), WorldGen.WALL_OUT + 1.0 + WorldGen.XW_MAX)
			if nr.x >= 0:
				gy = maxf(world.ground(Vector2(pp.x, pp.z), nr).x, WorldGen.WATER)
		var chunk := t == 1 or t == 9 or t == 10
		if chunk or t == 2:
			# tumble while it is moving
			p_ang[i] += (4.0 + p_seed[i] * 9.0) * dt * clampf(vv.length() / 6.0, 0.0, 1.0)
		if chunk and pp.y > gy + 0.2 and level > 0 and randf() < dt * (26.0 if t == 9 else 14.0):
			# drips: a drop left behind in the air, falling almost straight down
			_add(pp, Vector3(vv.x * 0.15, minf(vv.y * 0.2, 0.0), vv.z * 0.15), 0, BLOOD[randi() % 4], randf_range(0.09, 0.15), 3.0)
		if pp.y <= gy:
			if t == 0:
				# flying sideways when it lands? leave a streak pointing that way
				var hs := Vector2(vv.x, vv.z).length()
				if hs > 5.0:
					stain(Vector2(pp.x, pp.z), gy, p_size[i] * 1.1 + 0.06, 0.8, atan2(vv.z, vv.x), clampf(hs / 7.0, 1.3, 2.0))
				else:
					stain(Vector2(pp.x, pp.z), gy, p_size[i] * 1.3 + 0.06, 0.8)
				_kill(i)
				i -= 1
				continue
			if t == 6:
				_kill(i)
				i -= 1
				continue
			pp.y = gy
			if vv.y < -6.0:
				vv.y *= -0.35
				vv.x *= 0.6
				vv.z *= 0.6
				if chunk or t == 2:
					stain(Vector2(pp.x, pp.z), gy, 0.3 + p_size[i] * 0.4, 0.9)
			else:
				vv = Vector3(vv.x * 0.85, 0.0, vv.z * 0.85)
		p_pos[i] = pp
		p_vel[i] = vv
		i -= 1
	# upload
	var nc := 0
	var nb := 0
	var np := 0
	var nf := 0
	var ng := 0
	var puffs: Array = []
	var cam_b: Basis = race.cam.global_basis if race.cam else Basis()
	var nbl := 0
	var nl := 0
	var nbo := 0
	for j in count:
		var s := p_size[j]
		var t := p_type[j]
		if t == 3 or t == 4 or t == 5:
			s *= clampf(p_life[j] * 3.0, 0.2, 1.0)
		var xf := Transform3D(Basis().scaled(Vector3(s, s, s)), p_pos[j])
		if t == 7 or t == 8:
			puffs.append(j)
			continue
		if (t == 3 or t == 5) and ng < MAX_GLOW:
			# every spark and ember carries a little light
			var gs := (0.55 + p_size[j] * 3.0) * clampf(p_life[j] * 5.0, 0.0, 1.0)
			var gc := p_col[j]
			gc.a = 0.38
			mm_glow.set_instance_transform(ng, Transform3D(cam_b * Basis.from_scale(Vector3(gs, gs, 1)), p_pos[j]))
			mm_glow.set_instance_color(ng, gc)
			ng += 1
		if t == 3:
			# sparks stretch into streaks along the way they fly
			var v := p_vel[j]
			var sp := v.length()
			if sp > 1.0:
				var d := v / sp
				var side := d.cross(Vector3.UP)
				side = side.normalized() if side.length_squared() > 0.001 else Vector3.RIGHT
				xf = Transform3D(Basis(side * s * 0.6, side.cross(d) * s * 0.6, d * s * clampf(sp * 0.35, 1.0, 6.0)), p_pos[j])
		if t == 0:
			# blood drops: teardrops stretched along the way they fall
			if nbl < MAX_BLOOD:
				var bv := p_vel[j]
				var bs := bv.length()
				if bs > 1.0:
					var bd := bv / bs
					var bside := bd.cross(Vector3.UP)
					bside = bside.normalized() if bside.length_squared() > 0.001 else Vector3.RIGHT
					xf = Transform3D(Basis(bside * s, bside.cross(bd) * s, bd * s * clampf(bs * 0.08, 1.0, 1.7)), p_pos[j])
				mm_blood.set_instance_transform(nbl, xf)
				mm_blood.set_instance_color(nbl, p_col[j])
				nbl += 1
			continue
		if t == 1 or t == 9 or t == 10 or t == 2:
			var sd := p_seed[j]
			var rot := Basis(Vector3(sin(sd * 12.9), cos(sd * 7.3), sin(sd * 3.1 + 1.0)).normalized(), p_ang[j])
			xf = Transform3D(rot * Basis.from_scale(Vector3(s, s, s)), p_pos[j] + Vector3(0, s * (0.16 if t == 10 else 0.42), 0))
			if t == 2:
				if nb < 64:
					mm_ball.set_instance_transform(nb, xf)
					mm_ball.set_instance_color(nb, Color.WHITE)
					nb += 1
			elif t == 10:
				if nbo < MAX_GIB:
					mm_bone.set_instance_transform(nbo, xf)
					mm_bone.set_instance_color(nbo, p_col[j])
					nbo += 1
			elif nl < MAX_GIB:
				mm_lump.set_instance_transform(nl, xf)
				mm_lump.set_instance_color(nl, p_col[j])
				nl += 1
			continue
		if false:
			pass
		else:
			mm_cube.set_instance_transform(nc, xf)
			mm_cube.set_instance_color(nc, p_col[j])
			nc += 1
	# rigid-body gibs: drawn with the same chunk, bone and eyeball models
	var bi := bodies.size() - 1
	while bi >= 0:
		var bd: Array = bodies[bi]
		var rb: RigidBody3D = bd[0]
		bd[4] -= dt
		if bd[4] <= 0.0 or rb.global_position.y < -50.0:
			rb.queue_free()
			bodies.remove_at(bi)
			bi -= 1
			continue
		var bv := rb.linear_velocity
		var bp := rb.global_position
		# a splat where it first lands, and at each hard bounce after
		if bd[5] and bv.y > -0.5:
			stain(Vector2(bp.x, bp.z), bp.y - 0.3 * float(bd[3]), 0.3 + float(bd[3]) * 0.4, 0.9)
		bd[5] = bv.y < -3.0
		# drips while it flies
		if bv.length() > 3.0 and bd[1] != 2:
			bd[6] += dt
			if bd[6] > (0.04 if bd[1] == 9 else 0.07):
				bd[6] = 0.0
				_add(bp, Vector3(bv.x * 0.15, minf(bv.y * 0.2, 0.0), bv.z * 0.15), 0, BLOOD[randi() % 4], randf_range(0.09, 0.15), 3.0)
		var shrink := clampf(float(bd[4]) * 2.0, 0.0, 1.0)
		var sz: float = float(bd[3]) * shrink
		var bx := Transform3D(rb.global_basis * Basis.from_scale(Vector3(sz, sz, sz)), bp)
		if bd[1] == 2:
			if nb < 64:
				mm_ball.set_instance_transform(nb, bx)
				mm_ball.set_instance_color(nb, Color.WHITE)
				nb += 1
		elif bd[1] == 10:
			if nbo < MAX_GIB:
				mm_bone.set_instance_transform(nbo, bx)
				mm_bone.set_instance_color(nbo, bd[2])
				nbo += 1
		elif nl < MAX_GIB:
			mm_lump.set_instance_transform(nl, bx)
			mm_lump.set_instance_color(nl, bd[2])
			nl += 1
		bi -= 1
	mm_lump.visible_instance_count = nl
	mm_bone.visible_instance_count = nbo
	mm_cube.visible_instance_count = nc
	mm_ball.visible_instance_count = nb
	# puffs: far ones first so they layer properly, each fading and changing size with age
	var cam_p: Vector3 = race.cam.global_position if race.cam else Vector3.ZERO
	if puffs.size() > 1:
		puffs.sort_custom(func(x, y): return p_pos[x].distance_squared_to(cam_p) > p_pos[y].distance_squared_to(cam_p))
	for j in puffs:
		if np + nf >= MAX_PUFF:
			break
		var pc := p_col[j]
		var fire := pc.a < 0.05
		var age := clampf(1.0 - p_life[j] / maxf(p_ang[j], 0.01), 0.0, 1.0)
		var fade_in := clampf(age * 12.0, 0.0, 1.0)
		if fire:
			# fire burns down: shrinks, darkens towards red and fades over its last half
			var fs := p_size[j] * 1.25 * (1.0 - 0.45 * age)
			pc = pc.lerp(Color(pc.r * 0.9, pc.g * 0.45, pc.b * 0.35), age)
			pc.a = fade_in * (1.0 - smoothstep(0.5, 1.0, age))
			var wob := sin(p_life[j] * 40.0 + p_seed[j] * 9.0) * 0.25 + (p_seed[j] - 0.5) * 0.5
			mm_flame.set_instance_transform(nf, Transform3D(cam_b * Basis(Vector3(0, 0, 1), wob) * Basis.from_scale(Vector3(fs * (1.0 if p_seed[j] > 0.5 else -1.0), fs, 1)), p_pos[j]))
			mm_flame.set_instance_color(nf, pc)
			nf += 1
			if ng < MAX_GLOW:
				var gc2 := p_col[j]
				gc2.a = 0.2 * (1.0 - age)
				mm_glow.set_instance_transform(ng, Transform3D(cam_b * Basis.from_scale(Vector3(fs * 2.6, fs * 2.6, 1)), p_pos[j]))
				mm_glow.set_instance_color(ng, gc2)
				ng += 1
		else:
			# smoke and dust billow: grow as they thin out
			var ps := p_size[j] * (0.75 + 0.7 * age)
			pc.a = fade_in * (1.0 - smoothstep(0.45, 1.0, age)) * 0.95
			var roll := p_seed[j] * TAU + p_life[j] * (1.5 if p_seed[j] > 0.5 else -1.5)
			mm_puff.set_instance_transform(np, Transform3D(cam_b * Basis(Vector3(0, 0, 1), roll) * Basis.from_scale(Vector3(ps, ps, 1)), p_pos[j]))
			mm_puff.set_instance_color(np, pc)
			np += 1
	mm_puff.visible_instance_count = np
	mm_flame.visible_instance_count = nf
	mm_blood.visible_instance_count = nbl
	mm_lump.visible_instance_count = nl
	mm_bone.visible_instance_count = nbo
	# impact sprites: stars face the camera, rings lie on the ground
	var cb: Basis = race.cam.global_basis if race.cam else Basis()
	var ns := [0, 0, 0]
	var e := fx.size() - 1
	while e >= 0:
		fx[e][4] -= dt
		if fx[e][4] <= 0.0:
			fx.remove_at(e)
		e -= 1
	for f in fx:
		var kind: int = f[0]
		if ns[kind] >= MAX_FX:
			continue
		var tt: float = 1.0 - f[4] / f[5]
		var ease := 1.0 - pow(1.0 - tt, 3.0)
		var sz: float = lerpf(f[2], f[3], ease)
		if kind == 0:
			sz *= 1.0 - smoothstep(0.55, 1.0, tt)        # the drawn star snaps out, then shrinks to nothing
		var b := Basis(Vector3.UP, f[7]) * Basis.from_scale(Vector3(sz, 1, sz)) if kind == 2 else cb * Basis(Vector3(0, 0, 1), f[7]) * Basis.from_scale(Vector3(sz, sz, 1))
		var col: Color = f[6]
		col.a = tt
		if kind != 2 and ng < MAX_GLOW:
			var hc: Color = f[6]
			hc.a = 0.28 * (1.0 - tt)
			var hs: float = f[3] * 1.5
			mm_glow.set_instance_transform(ng, Transform3D(cb * Basis.from_scale(Vector3(hs, hs, 1)), f[1]))
			mm_glow.set_instance_color(ng, hc)
			ng += 1
		mm_fx[kind].set_instance_transform(ns[kind], Transform3D(b, f[1]))
		mm_fx[kind].set_instance_color(ns[kind], col)
		ns[kind] += 1
	for kk in 3:
		mm_fx[kk].visible_instance_count = ns[kk]
	for h in halos:
		if ng >= MAX_GLOW:
			break
		mm_glow.set_instance_transform(ng, Transform3D(cb * Basis.from_scale(Vector3(h[2], h[2], 1)), h[0]))
		mm_glow.set_instance_color(ng, h[1])
		ng += 1
	halos.clear()
	mm_glow.visible_instance_count = ng

func _kill(i: int) -> void:
	count -= 1
	if i != count:
		p_pos[i] = p_pos[count]; p_vel[i] = p_vel[count]; p_life[i] = p_life[count]
		p_size[i] = p_size[count]; p_type[i] = p_type[count]; p_col[i] = p_col[count]
		p_ang[i] = p_ang[count]; p_seed[i] = p_seed[count]
