class_name ItemModels
extends RefCounted
## Low-poly models for items in the world. Forward is -Z.

static var _marks_mat: StandardMaterial3D
static var _marks := {}

## Six little pictures of "?" (or the Zap Box's upside-down one) just off the faces
## of an item-box cube, as one mesh. They turn with the box.
static func box_marks(text: String, half := 0.46, size := 0.77) -> Mesh:
	if _marks.has(text):
		return _marks[text]
	var u0 := 0.5 if text == "¿" else 0.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN]:
		var up := Vector3.UP if absf(d.y) < 0.5 else Vector3(0, 0, -d.y)
		var rt := up.cross(d)
		var c := d * half
		var h := size * 0.5
		var v := [c - rt * h + up * h, c + rt * h + up * h, c + rt * h - up * h, c - rt * h - up * h]
		var t := [Vector2(u0, 0), Vector2(u0 + 0.5, 0), Vector2(u0 + 0.5, 1), Vector2(u0, 1)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(d)
			st.set_uv(t[i])
			st.add_vertex(v[i])
	_marks[text] = st.commit()
	return _marks[text]

static func marks_mat() -> Material:
	if _marks_mat == null:
		_marks_mat = StandardMaterial3D.new()
		_marks_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_marks_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_marks_mat.albedo_texture = preload("res://assets/fx/box_marks.png")
	return _marks_mat

static func box_faces(mi: MeshInstance3D, text: String) -> void:
	var q := MeshInstance3D.new()
	q.mesh = box_marks(text)
	q.material_override = marks_mat()
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(q)

## No shading bands: for flames, lights and highlight chips.
static func _glow(mi: MeshInstance3D) -> MeshInstance3D:
	(mi.material_override as ShaderMaterial).set_shader_parameter("shadow_band", 1.0)
	(mi.material_override as ShaderMaterial).set_shader_parameter("shadow_tint", Color.WHITE)
	return mi

## A white anime highlight chip (stretched blob) on a surface.
static func _shine(parent: Node3D, pos: Vector3, scl: Vector3, rot := Vector3.ZERO) -> void:
	_glow(Critters._mi(parent, Critters._sphere(1.0, 8), Color.WHITE, pos, rot, scl, 0.0))

## Angry cartoon eyes looking along dir_z (-1 = forward): whites, pupils, slanted brows.
static func _angry_eyes(parent: Node3D, c: Vector3, dx: float, r: float, dir_z: float) -> void:
	for sx: float in [-1.0, 1.0]:
		var e := c + Vector3(sx * dx, 0, 0)
		Critters._mi(parent, Critters._sphere(r, 8), Color.WHITE, e, Vector3.ZERO, Vector3(1, 1.1, 0.6), 0.012)
		Critters._mi(parent, Critters._sphere(r * 0.5, 6), Critters.INK, e + Vector3(-sx * r * 0.15, -r * 0.1, dir_z * r * 0.5), Vector3.ZERO, Vector3.ONE, 0.0)
		Critters._mi(parent, Critters._box(r * 2.3, r * 0.45, r * 0.5), Critters.INK, e + Vector3(0, r * 1.0, dir_z * r * 0.45), Vector3(0, 0, sx * 0.5), Vector3.ONE, 0.0)

## Circular saw blade with hooked teeth, lying flat (axis = Y).
static func _saw_blade(teeth: int, r_out: float, r_in: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := PackedVector2Array()
	for i in teeth:
		var a0 := float(i) / teeth * TAU
		var a1 := (float(i) + 0.78) / teeth * TAU
		ring.append(Vector2(cos(a0), sin(a0)) * r_in)       # root
		ring.append(Vector2(cos(a1), sin(a1)) * r_out)      # tip, leaning into the spin
	var n := ring.size()
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		for y: float in [h * 0.5, -h * 0.5]:
			st.set_normal(Vector3(0, signf(y), 0))
			var tri := [Vector3(0, y, 0), Vector3(b.x, y, b.y), Vector3(a.x, y, a.y)]
			if y > 0.0:
				tri = [tri[0], tri[2], tri[1]]
			for v: Vector3 in tri:
				st.add_vertex(v)
		var en := Vector3((a + b).x, 0, (a + b).y).normalized()
		st.set_normal(en)
		for v: Vector3 in [Vector3(a.x, h * 0.5, a.y), Vector3(b.x, -h * 0.5, b.y), Vector3(b.x, h * 0.5, b.y),
				Vector3(a.x, h * 0.5, a.y), Vector3(a.x, -h * 0.5, a.y), Vector3(b.x, -h * 0.5, b.y)]:
			st.add_vertex(v)
	return st.commit()

static func build(type: String) -> Node3D:
	var root := Node3D.new()
	var part := Node3D.new()
	root.add_child(part)
	match type:
		"rocket":
			# a fat, furious carrot with leaf fins and a jet flame
			var orange := Color("ff8a2a")
			Critters._mi(part, Critters._cyl(0.03, 0.27, 0.95, 10), orange, Vector3(0, 0, -0.05), Vector3(-PI / 2, 0, 0), Vector3.ONE, 0.028)
			Critters._mi(part, Critters._sphere(0.27, 10), Color("f07418"), Vector3(0, 0, 0.42), Vector3.ZERO, Vector3(1, 1, 0.55), 0.028)
			for z: float in [0.26, 0.04, -0.18]:
				var rr := 0.03 + (z + 0.525) / 0.95 * 0.24
				Critters._mi(part, Critters._cyl(rr + 0.002, rr + 0.012, 0.035, 10), Color("d9581a"), Vector3(0, 0, z), Vector3(-PI / 2, 0, 0), Vector3.ONE, 0.0)
			_shine(part, Vector3(-0.1, 0.16, 0.12), Vector3(0.03, 0.018, 0.16), Vector3(0.24, 0, 0))
			_shine(part, Vector3(-0.07, 0.1, -0.2), Vector3(0.02, 0.014, 0.06), Vector3(0.24, 0, 0))
			_angry_eyes(part, Vector3(0, 0.15, -0.02), 0.085, 0.07, -1.0)
			for i in 3:
				var a := PI / 2 + i * TAU / 3.0
				var d := Vector3(cos(a), sin(a), 0)
				var leaf := Critters._mi(part, Critters._cyl(0.0, 0.1, 0.46, 4), Color("4fc25a") if i == 0 else Color("3aa84c"), d * 0.17 + Vector3(0, 0, 0.62), Vector3.ZERO, Vector3.ONE, 0.018)
				leaf.basis = Basis(Quaternion(Vector3.UP, (d * 0.55 + Vector3(0, 0, 1)).normalized())) * Basis.from_scale(Vector3(1, 1, 0.4))
			var flame := Node3D.new()
			flame.name = "Flame"
			flame.position = Vector3(0, 0, 0.58)
			part.add_child(flame)
			_glow(Critters._mi(flame, Critters._cyl(0.0, 0.17, 0.6, 7), Color("ff5a2a"), Vector3(0, 0, 0.3), Vector3(PI / 2, 0, 0), Vector3.ONE, 0.0))
			_glow(Critters._mi(flame, Critters._cyl(0.0, 0.11, 0.42, 7), Color("ffd23f"), Vector3(0, 0, 0.24), Vector3(PI / 2, 0, 0), Vector3.ONE, 0.0))
			_glow(Critters._mi(flame, Critters._cyl(0.0, 0.06, 0.24, 6), Color.WHITE, Vector3(0, 0, 0.17), Vector3(PI / 2, 0, 0), Vector3.ONE, 0.0))
		"saw":
			# toothed steel blade, red hub, white glints that shimmer as it spins
			var blade := MeshInstance3D.new()
			blade.mesh = _saw_blade(12, 0.62, 0.45, 0.07)
			blade.material_override = WorldGen.toon(Color("eeeaf6"), true, 0.022)
			part.add_child(blade)
			Critters._mi(part, Critters._cyl(0.34, 0.34, 0.1, 14), Color("b6afc9"), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 0.0)
			Critters._mi(part, Critters._cyl(0.15, 0.17, 0.17, 10), Color("ff3355"), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 0.014)
			_glow(Critters._mi(part, Critters._cyl(0.05, 0.05, 0.19, 6), Color.WHITE, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 0.0))
			for a: float in [0.4, 0.4 + PI]:
				_shine(part, Vector3(cos(a), 0, sin(a)) * 0.4 + Vector3(0, 0.04, 0), Vector3(0.035, 0.006, 0.13), Vector3(0, -a + 0.5, 0))
		"mine":
			# sea-mine with steel spikes, a scowl on both sides and a blinking light
			var c := Vector3(0, 0.38, 0)
			Critters._mi(part, Critters._sphere(0.35, 12), Color("3d3758"), c, Vector3.ZERO, Vector3.ONE, 0.03)
			Critters._mi(part, Critters._cyl(0.355, 0.355, 0.09, 14), Color("ff3355"), c - Vector3(0, 0.1, 0), Vector3.ZERO, Vector3.ONE, 0.0)
			_shine(part, c + Vector3(-0.17, 0.2, -0.2), Vector3(0.06, 0.035, 0.03), Vector3(0.6, 0.7, 0.4))
			for i in 8:
				var a := i / 8.0 * TAU + 0.39
				var d := Vector3(cos(a), 0.55 if i % 2 else 0.0, sin(a)).normalized()
				var spike := Critters._mi(part, Critters._cyl(0.0, 0.085, 0.3, 6), Color("e8e4f2"), c + d * 0.42, Vector3.ZERO, Vector3.ONE, 0.016)
				spike.basis = Basis(Quaternion(Vector3.UP, d))
			Critters._mi(part, Critters._cyl(0.05, 0.07, 0.12, 6), Color("8a84a0"), c + Vector3(0, 0.38, 0), Vector3.ZERO, Vector3.ONE, 0.012)
			var light := _glow(Critters._mi(part, Critters._sphere(0.1, 8), Color("ff3355"), c + Vector3(0, 0.48, 0), Vector3.ZERO, Vector3.ONE, 0.014))
			light.name = "Light"
			for dz: float in [-1.0, 1.0]:
				_angry_eyes(part, c + Vector3(0, 0.07, dz * 0.315), 0.125, 0.085, dz)
		"fakebox":
			var bm := BoxMesh.new()
			bm.size = Vector3(0.9, 0.9, 0.9)
			var mi := MeshInstance3D.new()
			mi.mesh = bm
			mi.material_override = WorldGen.toon(Color.WHITE, false, 0.04)
			mi.position = Vector3(0, 1.0, 0)
			mi.name = "Box"
			part.add_child(mi)
			box_faces(mi, "¿")      # the tell: the question marks are upside down
		"slime":
			# a gooey puddle with a little slime head poking out
			var g := Color("7be04f")
			Critters._mi(part, Critters._sphere(0.78, 14), g, Vector3(0, 0.06, 0), Vector3.ZERO, Vector3(1, 0.24, 1), 0.03)
			for i in 5:
				var a := i * TAU / 5.0 + 0.5
				var rr: float = [0.34, 0.26, 0.38, 0.24, 0.3][i]
				Critters._mi(part, Critters._sphere(rr, 10), g, Vector3(cos(a) * 0.66, 0.04, sin(a) * 0.66), Vector3.ZERO, Vector3(1, 0.3, 1), 0.03)
			var head := Node3D.new()
			head.name = "Head"
			part.add_child(head)
			Critters._mi(head, Critters._sphere(0.4, 12), Color("96ee62"), Vector3(0, 0.2, 0), Vector3.ZERO, Vector3(1, 0.78, 1), 0.028)
			_shine(head, Vector3(-0.16, 0.4, -0.12), Vector3(0.09, 0.035, 0.05), Vector3(0.3, 0.6, 0.5))
			_shine(head, Vector3(-0.27, 0.3, -0.05), Vector3(0.03, 0.02, 0.025))
			for dz: float in [-1.0, 1.0]:
				for x: float in [-0.14, 0.14]:
					Critters._mi(head, Critters._sphere(0.085, 8), Color.WHITE, Vector3(x, 0.27, dz * 0.31), Vector3.ZERO, Vector3(1, 1.15, 0.6), 0.01)
					Critters._mi(head, Critters._sphere(0.045, 6), Critters.INK, Vector3(x, 0.26, dz * 0.36), Vector3.ZERO, Vector3.ONE, 0.0)
				Critters._mi(head, Critters._sphere(0.06, 6), Critters.INK, Vector3(0, 0.14, dz * 0.37), Vector3.ZERO, Vector3(1.3, 0.7, 0.5), 0.0)
			for i in 3:
				var a := i * TAU / 3.0 + 1.3
				_shine(part, Vector3(cos(a) * 0.5, 0.2, sin(a) * 0.5), Vector3(0.07, 0.012, 0.04), Vector3(0, -a, 0))
	return root
