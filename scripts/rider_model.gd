extends Node3D
## Cyborg-Werwolf Kalle: eigenes Design aus einfachen Formen. Posen werden ueber Zielpunkte + 2-Knochen-IK berechnet.
## Lokale Achsen: -Z = Nose des Boards, +X = Zehenkante (Blickrichtung des Oberkoerpers).

const BLUE := Color(0.02, 0.22, 0.68)
const WHITE := Color(0.96, 0.97, 1.0)
const FUR := Color(0.74, 0.66, 0.54)
const CREAM := Color(0.95, 0.9, 0.8)
const STEEL := Color(0.62, 0.67, 0.74)
const DARK_STEEL := Color(0.2, 0.23, 0.28)
const LED := Color(0.1, 0.85, 1.0)
const PANTS := Color(0.13, 0.15, 0.2)

var parts := {}
var pose := {}
var target := {}
var t := 0.0
var board: Node3D
var head: Node3D
var torso: Node3D
var tail: Node3D

func _mat(c: Color, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _add(parent: Node3D, mesh: Mesh, c: Color, pos := Vector3.ZERO, sc := Vector3.ONE, rot := Vector3.ZERO, rough := 0.8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c, rough)
	mi.position = pos
	mi.scale = sc
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _metal(mi: MeshInstance3D) -> MeshInstance3D:
	mi.material_override.metallic = 0.45
	mi.material_override.roughness = 0.3
	return mi

func _led(mi: MeshInstance3D) -> MeshInstance3D:
	mi.material_override.emission_enabled = true
	mi.material_override.emission = LED
	mi.material_override.emission_energy_multiplier = 1.8
	return mi

func _sphere(r := 1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.radial_segments = 14
	s.rings = 8
	return s

func _half_plate() -> ArrayMesh:
	## Schale ueber der linken Kopfhaelfte (x < 0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		for j in 8:
			var q := []
			for e in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
				var a: float = PI * 0.5 + 0.18 + (PI - 0.7) * e[0] / 8.0
				var b: float = -0.7 + 1.75 * e[1] / 8.0
				q.append(Vector3(cos(a) * cos(b), sin(b), -sin(a) * cos(b)) * 0.196)
			for v in [q[0], q[1], q[2], q[0], q[2], q[3]]:
				st.set_normal(v.normalized())
				st.add_vertex(v)
	return st.commit()

func _box(v: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = v
	return b

func _cone(r0: float, r1: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = h
	c.radial_segments = 10
	c.rings = 1
	return c

func _ready() -> void:
	board = Node3D.new()
	add_child(board)
	_add(board, _box(Vector3(0.29, 0.035, 1.15)), Color(0.98, 0.55, 0.1), Vector3(0, 0.05, 0), Vector3.ONE, Vector3.ZERO, 0.35)
	_add(board, _box(Vector3(0.1, 0.037, 1.15)), BLUE, Vector3(0, 0.0505, 0), Vector3.ONE, Vector3.ZERO, 0.35)
	for e in [-1.0, 1.0]:
		var tip := _add(board, _cone(0.145, 0.145, 0.035), Color(0.98, 0.55, 0.1), Vector3(0, 0.085, e * 0.64), Vector3(1, 1, 1.25), Vector3(-e * 0.32, 0, 0), 0.35)
		tip.mesh.radial_segments = 18
		_add(board, _box(Vector3(0.3, 0.1, 0.13)), Color(0.08, 0.08, 0.1), Vector3(0, 0.11, e * 0.27))
		_add(board, _box(Vector3(0.32, 0.13, 0.14)), WHITE, Vector3(0.02, 0.15, e * 0.27))
	for l in ["leg_f1", "leg_f2", "leg_b1", "leg_b2"]:
		parts[l] = _add(self, _cone(0.105, 0.125, 1.0), PANTS)
	for l in ["arm_f1", "arm_b1"]:
		parts[l] = _add(self, _cone(0.075, 0.095, 1.0), BLUE)
	for l in ["arm_f2", "arm_b2"]:
		parts[l] = _add(self, _cone(0.06, 0.07, 1.0), WHITE)
	for l in ["hand_f", "hand_b"]:
		parts[l] = _add(self, _sphere(0.09), Color(0.1, 0.12, 0.2))
	# Vorderer Arm und vorderes Bein sind Prothesen aus Stahl mit Kolben und Leuchtring
	for l in [["arm_f1", 0.085, 0.075], ["arm_f2", 0.075, 0.055], ["leg_f2", 0.09, 0.075]]:
		_metal(parts[l[0]]).material_override.albedo_color = STEEL
		var piston := _metal(_add(parts[l[0]], _cone(0.025, 0.025, 0.95), DARK_STEEL, Vector3(l[1], 0, 0)))
		piston.name = "Kolben"
		_led(_add(parts[l[0]], _cone(l[1] + 0.022, l[1] + 0.022, 0.07), LED, Vector3(0, 0.12, 0)))
		_metal(_add(parts[l[0]], _cone(l[1] + 0.03, l[1] + 0.03, 0.14), DARK_STEEL, Vector3(0, 0.38, 0)))
	parts["arm_b2"].material_override.albedo_color = FUR
	parts["hand_f"].material_override.albedo_color = DARK_STEEL
	parts["hand_b"].material_override.albedo_color = FUR.darkened(0.25)
	for h in ["hand_f", "hand_b"]:
		for c in 3:
			var claw := _add(parts[h], _cone(0.022, 0.002, 0.12), STEEL if h == "hand_f" else Color(0.12, 0.1, 0.1), Vector3(0.09, -0.02, (c - 1) * 0.05), Vector3.ONE, Vector3(0, 0, -PI / 2 - 0.3))
			if h == "hand_f":
				_metal(claw)
	parts["hip"] = _add(self, _sphere(0.19), PANTS)
	# Oberkoerper im koenigsblau-weissen Trikot
	torso = Node3D.new()
	add_child(torso)
	_add(torso, _cone(0.2, 0.29, 0.52), BLUE, Vector3(0, 0.26, 0), Vector3(0.82, 1, 1.0))
	_add(torso, _cone(0.196, 0.2, 0.06), WHITE, Vector3(0, 0.04, 0), Vector3(0.83, 1, 1.0))
	_add(torso, _sphere(0.27), BLUE, Vector3(-0.02, 0.5, 0), Vector3(0.9, 0.6, 1.16))
	_add(torso, _cone(0.15, 0.12, 0.09), WHITE, Vector3(0, 0.62, 0))
	for f in [[1.0, 64, 0.0022], [-1.0, 130, 0.0021]]:
		var l := Label3D.new()
		l.text = "04"
		l.font_size = f[1]
		l.pixel_size = f[2]
		l.outline_size = 0
		l.modulate = WHITE
		l.position = Vector3(f[0] * 0.25, 0.36, 0)
		l.rotation.y = f[0] * PI / 2
		torso.add_child(l)
	# Nackenmaehne, Schulterplatte und leuchtende Wirbel
	for i in 7:
		var a := (i - 3) * 0.42
		_add(torso, _cone(0.07, 0.004, 0.22), FUR.darkened(0.18 if i % 2 else 0.05), Vector3(-0.1 - cos(a) * 0.05, 0.64, sin(a) * 0.17), Vector3.ONE, Vector3(sin(a) * 0.7, 0, 0.85))
	_metal(_add(torso, _sphere(0.135), STEEL, Vector3(0, 0.56, -0.27), Vector3(1.05, 0.75, 0.9)))
	_led(_add(torso, _sphere(0.035), LED, Vector3(-0.1, 0.6, -0.33)))
	for i in 3:
		_metal(_add(torso, _box(Vector3(0.05, 0.05, 0.1)), DARK_STEEL, Vector3(-0.23 - i * 0.004, 0.17 - i * 0.065, 0)))
		_led(_add(torso, _box(Vector3(0.056, 0.018, 0.05)), LED, Vector3(-0.232 - i * 0.004, 0.17 - i * 0.065, 0)))
	# Kopf (blickt nach -Z)
	head = Node3D.new()
	add_child(head)
	_add(head, _sphere(0.19), FUR, Vector3.ZERO, Vector3(1, 0.95, 1.02))
	_add(head, _cone(0.115, 0.06, 0.24), CREAM, Vector3(0, -0.05, -0.23), Vector3.ONE, Vector3(-PI / 2, 0, 0))
	_add(head, _sphere(0.042), Color(0.06, 0.06, 0.07), Vector3(0, -0.03, -0.355), Vector3.ONE, Vector3.ZERO, 0.3)
	for e in [-1.0, 1.0]:
		_add(head, _cone(0.075, 0.005, 0.2), FUR, Vector3(e * 0.12, 0.21, 0.03), Vector3(1, 1, 0.55), Vector3(0, 0, -e * 0.25))
		_add(head, _cone(0.045, 0.004, 0.14), CREAM, Vector3(e * 0.12, 0.2, 0.0), Vector3(1, 1, 0.4), Vector3(0, 0, -e * 0.25))
		_add(head, _cone(0.09, 0.01, 0.17), CREAM, Vector3(e * 0.17, -0.07, 0.0), Vector3(0.6, 1, 1), Vector3(0, 0, -e * 2.2))
	# Rechtes Auge wild, linkes Auge Kamera-Linse in einer Stahlplatte
	_metal(_add(head, _sphere(0.196), STEEL, Vector3(-0.012, 0.005, -0.004), Vector3(0.98, 0.94, 1.03))).mesh = _half_plate()
	_metal(_add(head, _cone(0.062, 0.062, 0.07), DARK_STEEL, Vector3(-0.085, 0.055, -0.17), Vector3.ONE, Vector3(-PI / 2, 0, 0)))
	_led(_add(head, _sphere(0.045), LED, Vector3(-0.085, 0.055, -0.2), Vector3(1, 1, 0.6)))
	_add(head, _sphere(0.036), Color(1.0, 0.6, 0.05), Vector3(0.085, 0.055, -0.168), Vector3(1.1, 0.7, 0.6), Vector3.ZERO, 0.2)
	_add(head, _box(Vector3(0.11, 0.03, 0.05)), FUR.darkened(0.45), Vector3(0.085, 0.095, -0.165), Vector3.ONE, Vector3(0, 0, 0.35))
	# Stahlkiefer mit Reisszaehnen
	_metal(_add(head, _box(Vector3(0.13, 0.045, 0.2)), DARK_STEEL, Vector3(0, -0.125, -0.2), Vector3.ONE, Vector3(0.12, 0, 0)))
	for e in [-1.0, 1.0]:
		_metal(_add(head, _cone(0.018, 0.002, 0.085), STEEL, Vector3(e * 0.055, -0.085, -0.29)))
		_add(head, _cone(0.002, 0.016, 0.07), WHITE, Vector3(e * 0.04, -0.115, -0.325))
		_metal(_add(head, _sphere(0.04), STEEL, Vector3(e * 0.14, -0.1, -0.09)))
	# Mechanischer Schweif: Stahlglieder, Leuchtringe, Fellspitze
	tail = Node3D.new()
	add_child(tail)
	for i in 5:
		_metal(_add(tail, _cone(0.062 - i * 0.004, 0.05 - i * 0.004, 0.075), STEEL if i % 2 == 0 else DARK_STEEL, Vector3(0, 0.05 + i * 0.075, 0)))
	_led(_add(tail, _cone(0.058, 0.058, 0.02), LED, Vector3(0, 0.42, 0)))
	_add(tail, _cone(0.055, 0.1, 0.12), FUR, Vector3(0, 0.48, 0))
	_add(tail, _cone(0.1, 0.005, 0.24), CREAM, Vector3(0, 0.66, 0))
	target = make_pose("ride", 0.3, 0.0)
	pose = target.duplicate()
	_apply()

func make_pose(kind: String, crouch: float, lean: float) -> Dictionary:
	var hip := 0.86 - crouch * 0.32
	var p := {
		"hip": Vector3(-0.10 - crouch * 0.08 + lean * 0.25, hip, 0.02),
		"chest": Vector3(0.05 + crouch * 0.13 + lean * 0.4, hip + 0.28, -0.03),
		"hand_f": Vector3(0.12, hip + 0.18, -0.62),
		"hand_b": Vector3(0.18, hip + 0.16, 0.55),
	}
	match kind:
		"indy":
			p = {"hip": Vector3(-0.17, 0.5, 0.0), "chest": Vector3(0.05, 0.74, 0.02), "hand_b": Vector3(0.17, 0.08, 0.04), "hand_f": Vector3(-0.1, 1.25, -0.65)}
		"melon":
			p = {"hip": Vector3(-0.12, 0.5, 0.05), "chest": Vector3(-0.02, 0.72, -0.05), "hand_f": Vector3(-0.17, 0.08, -0.02), "hand_b": Vector3(0.1, 1.2, 0.68)}
		"nose":
			p = {"hip": Vector3(-0.14, 0.52, -0.05), "chest": Vector3(0.05, 0.7, -0.22), "hand_f": Vector3(0.05, 0.12, -0.72), "hand_b": Vector3(-0.05, 1.2, 0.6)}
		"tail":
			p = {"hip": Vector3(-0.14, 0.52, 0.05), "chest": Vector3(0.05, 0.7, 0.22), "hand_b": Vector3(0.05, 0.12, 0.72), "hand_f": Vector3(-0.05, 1.2, -0.6)}
		"howl":
			p = {"hip": Vector3(-0.08, 0.62, 0), "chest": Vector3(-0.02, 0.92, 0), "hand_f": Vector3(0.1, 1.55, -0.5), "hand_b": Vector3(0.1, 1.55, 0.5)}
		"grind":
			p = {"hip": Vector3(-0.12 + lean * 0.2, 0.62, 0), "chest": Vector3(0.05 + lean * 0.4, 0.9, 0), "hand_f": Vector3(0.05, 1.05 + lean * 0.3, -0.7), "hand_b": Vector3(0.05, 1.05 - lean * 0.3, 0.7)}
		"bail":
			p = {"hip": Vector3(-0.1, 0.45, 0.1), "chest": Vector3(0.12, 0.6, -0.1), "hand_f": Vector3(0.4, 0.95 + sin(t * 17) * 0.2, -0.45), "hand_b": Vector3(-0.3, 0.9 + cos(t * 15) * 0.2, 0.45)}
	return p

func update_pose(kind: String, crouch: float, lean: float, dt: float) -> void:
	t += dt
	target = make_pose(kind, crouch, lean)
	var k := 1.0 - exp(-11.0 * dt)
	for key in target:
		pose[key] = pose[key].lerp(target[key], k)
	head.rotation.x = lerpf(head.rotation.x, 0.75 if kind == "howl" else -0.05, k)
	_apply()

func _bone(node: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	# Kegel hat die dicke Seite unten in "a" -> Y-Achse von a nach b
	var d := b - a
	var l := maxf(d.length(), 0.01)
	var y := d / l
	var x := y.cross(Vector3(0.31, 0.17, 0.93)).normalized()
	node.transform = Transform3D(Basis(x, y * l, x.cross(y)), (a + b) * 0.5)

func _ik(a: Vector3, b: Vector3, seg: float, pole: Vector3) -> Vector3:
	var d := b - a
	var l := minf(d.length(), seg * 1.98)
	var dir := d.normalized()
	var side := (pole - dir * pole.dot(dir)).normalized()
	return a + dir * l * 0.5 + side * sqrt(maxf(seg * seg - l * l * 0.25, 0.0))

func _apply() -> void:
	var hip: Vector3 = pose.hip
	var up: Vector3 = (pose.chest - hip).normalized()
	parts.hip.position = hip
	var z := Vector3.BACK
	var x := up.cross(z).normalized()
	torso.transform = Transform3D(Basis(x, up, x.cross(up)), hip + up * 0.02)
	head.position = hip + up * 0.83 + Vector3(0.03, 0, -0.03)
	for e in [["f", -1.0], ["b", 1.0]]:
		var s: float = e[1]
		var foot := Vector3(0, 0.2, s * 0.27)
		var h := hip + Vector3(0, -0.03, s * 0.1)
		var knee := _ik(h, foot, 0.36, Vector3(1, 0.1, s * 0.35))
		_bone(parts["leg_%s1" % e[0]], knee, h)
		_bone(parts["leg_%s2" % e[0]], foot, knee)
		var sh := hip + up * 0.5 + Vector3(0, 0, s * 0.24)
		var hand: Vector3 = pose["hand_" + e[0]]
		if hand.distance_to(sh) > 0.62:
			hand = sh + (hand - sh).normalized() * 0.62
		var elbow := _ik(sh, hand, 0.33, Vector3(-0.5, -0.6, s * 0.3))
		_bone(parts["arm_%s1" % e[0]], elbow, sh)
		_bone(parts["arm_%s2" % e[0]], hand, elbow)
		parts["hand_" + e[0]].position = hand
	tail.position = hip + Vector3(-0.15, 0.03, 0.05)
	tail.rotation = Vector3(0.7 + sin(t * 7.0) * 0.25, 0, 1.1 + sin(t * 5.0) * 0.12)
