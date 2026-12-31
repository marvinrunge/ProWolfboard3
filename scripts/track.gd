extends Node3D
## Baut eine Strecke aus Daten: Hoehenfunktion (auch fuer die Physik), Meshes, Hindernisse.

const PRE := 40       # Meter Terrain vor dem Start
const POST := 160     # Meter Auslauf
const COLS := [-95.0, -75.0, -60.0, -48.0, -38.0, -31.0, -26.0, -22.0, -19.0, -17.0, -15.0, -13.5, -12.0, -11.0, -10.3, -9.8, -9.3, -8.6, -7.7, -6.5, -5.0, -3.4, -1.7, 0.0, 1.7, 3.4, 5.0, 6.5, 7.7, 8.6, 9.3, 9.8, 10.3, 11.0, 12.0, 13.5, 15.0, 17.0, 19.0, 22.0, 26.0, 31.0, 38.0, 48.0, 60.0, 75.0, 95.0]
const PIPE_FLAT := 4.5
const PIPE_WALL := 5.5
const PIPE_H := 6.0

var data: Dictionary
var length := 0.0
var n := 0
var a_base := PackedFloat32Array()
var a_cx := PackedFloat32Array()
var a_w := PackedFloat32Array()
var a_pipe := PackedFloat32Array()
var a_rough := PackedFloat32Array()
var a_canyon := PackedFloat32Array()
var a_trees := PackedFloat32Array()
var section_marks: Array = []   # [s, name]
var kickers: Array = []         # {s,d,h,w,len}
var kick_buckets := {}
var rails: Array = []           # {pts, s0, s1}
var bones: Array = []           # {pos, node, got}
var obstacles := {}             # Vector2i -> Array[Vector3(x,z,r)]
var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()

func _smooth(src: PackedFloat32Array, r: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(src.size())
	var sum := 0.0
	for i in range(-r, r + 1):
		sum += src[clampi(i, 0, src.size() - 1)]
	for i in src.size():
		out[i] = sum / (2 * r + 1)
		sum += src[mini(i + r + 1, src.size() - 1)] - src[maxi(i - r, 0)]
	return out

func build(d: Dictionary) -> void:
	data = d
	rng.seed = d.seed
	noise.seed = d.seed
	noise.frequency = 0.055
	var slope := PackedFloat32Array()
	var curve := PackedFloat32Array()
	var cliffs := []
	for i in PRE:
		slope.append(tan(deg_to_rad(6.0)))
		_push(0.0, 13.0, 0.0, 0.0, 0.0, 0.0, curve)
	var s := 0
	for sec in d.sections:
		var o: Dictionary = sec[5]
		section_marks.append([float(s), sec[0]])
		if o.has("cliff"):
			cliffs.append([s + 6 + (s % 2), o.cliff])
		for k in o.get("k", []):
			kickers.append({"s": float(s + k[0]), "d": float(k[1]), "h": float(k[2]), "w": float(k[3]), "len": float(k[4])})
		for r in o.get("r", []):
			rails.append({"s0": float(s + r[0]), "s1": float(s + r[0] + r[1]), "d": float(r[2]), "type": r[3]})
		for i in int(sec[1]):
			slope.append(tan(deg_to_rad(sec[2])))
			_push(sec[3], sec[4], o.get("pipe", 0.0), o.get("rough", 0.15), o.get("canyon", 0.0), o.get("trees", 0.0), curve)
		s += int(sec[1])
	length = s
	for i in POST:
		slope.append(tan(deg_to_rad(9.0 if i < 60 else 2.0)))
		_push(0.0, 17.0, 0.0, 0.0, 0.0, 0.0, curve)
	n = slope.size()
	slope = _smooth(slope, 12)
	curve = _smooth(_smooth(curve, 18), 12)
	a_w = _smooth(a_w, 12)
	a_pipe = _smooth(a_pipe, 10)
	a_rough = _smooth(a_rough, 10)
	a_canyon = _smooth(a_canyon, 12)
	var drops := PackedFloat32Array()
	drops.resize(n)
	for c in cliffs:
		drops[c[0] + PRE] = c[1] * 0.5
		drops[c[0] + PRE + 1] = c[1] * 0.5
	var y := 0.0
	var x := 0.0
	for i in n:
		a_base.append(y)
		a_cx.append(x)
		y -= slope[i] + drops[i]
		x += curve[i]
	for k in kickers:
		for b in range(int((k.s - k.len) / 20.0), int(k.s / 20.0) + 1):
			if not kick_buckets.has(b):
				kick_buckets[b] = []
			kick_buckets[b].append(k)
	_build_terrain()
	_build_kickers()
	_build_rails()
	_build_bones()
	_build_scenery()
	_build_gates()

func _push(c: float, w: float, p: float, r: float, cn: float, t: float, curve: PackedFloat32Array) -> void:
	curve.append(c)
	a_w.append(w)
	a_pipe.append(p)
	a_rough.append(r)
	a_canyon.append(cn)
	a_trees.append(t)

func samp(a: PackedFloat32Array, s: float) -> float:
	var f := clampf(s + PRE, 0.0, n - 1.001)
	var i := int(f)
	return lerpf(a[i], a[i + 1], f - i)

func center(s: float) -> float:
	return samp(a_cx, s)

func lateral(p: Vector3) -> float:
	return p.x - center(-p.z)

func ground(x: float, z: float) -> float:
	## Schneeoberflaeche ohne Kicker
	var f := clampf(-z + PRE, 0.0, n - 1.001)
	var i := int(f)
	f -= i
	var d := absf(x - lerpf(a_cx[i], a_cx[i + 1], f))
	var h := lerpf(a_base[i], a_base[i + 1], f)
	var w := lerpf(a_w[i], a_w[i + 1], f)
	var canyon := a_canyon[i]
	var out := maxf(0.0, d - w)
	h += out * (0.32 + canyon * 1.3) + minf(out * out * 0.008, 14.0)
	h += noise.get_noise_2d(x, z) * (a_rough[i] * 1.5 + minf(out * 0.35, 9.0))
	var pipe := lerpf(a_pipe[i], a_pipe[i + 1], f)
	if pipe > 0.001 and d > PIPE_FLAT:
		var t := minf((d - PIPE_FLAT) / PIPE_WALL, 1.0)
		h += pipe * PIPE_H * (1.0 - sqrt(1.0 - t * t * 0.985)) / 0.8775
	return h

func height(x: float, z: float) -> float:
	var h := ground(x, z)
	var b := int(-z / 20.0)
	if kick_buckets.has(b):
		var d := x - center(-z)
		for k in kick_buckets[b]:
			var t: float = (-z - (k.s - k.len)) / k.len
			if t >= 0.0 and t <= 1.0 and absf(d - k.d) < k.w * 0.5:
				h += k.h * pow(t, 1.7)
	return h

func normal(x: float, z: float) -> Vector3:
	var e := 0.3
	# Rueckwaerts-Differenz in Fahrtrichtung, damit Kanten nicht vorab "abknicken"
	var h := height(x, z)
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, 2.0 * (h - height(x, z + e))).normalized()

func snow_material(tint: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform vec3 tint : source_color;
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
float hash(vec2 p){ p=fract(p*vec2(123.34,456.21)); p+=dot(p,p+45.32); return fract(p.x*p.y); }
float vn(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y); }
void fragment(){
 float dist = length(VERTEX);
 float nearf = clamp(1.0-dist/45.0,0.0,1.0);
 float groom = sin(wp.x*14.0)*0.025*COLOR.a*nearf;
 float soft = (vn(wp.xz*0.35)-0.5)*0.10 + (vn(wp.xz*2.3)-0.5)*0.07*nearf;
 vec3 c = COLOR.rgb*tint*(0.95+groom+soft);
 float sp = step(0.992,hash(floor(wp.xz*45.0)))*nearf*COLOR.a;
 float rocky = clamp(1.0-COLOR.a*3.4,0.0,1.0);
 float strata = vn(vec2(wp.y*0.9+vn(wp.xz*0.25)*3.0, (wp.x+wp.z)*0.12));
 float grain = vn(vec2(wp.z*1.1,wp.y*1.6));
 c *= mix(1.0, 0.5+0.55*strata+0.35*grain, rocky);
 c = mix(c, vec3(0.82,0.87,0.95), rocky*smoothstep(0.55,0.95,vn(vec2(wp.z*0.12,wp.y*0.8))*0.75+grain*0.25)*0.6);
 ALBEDO = c*0.9;
 EMISSION = vec3(sp*0.12);
 ROUGHNESS = 0.85;
 SPECULAR = 0.25;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tint", tint)
	return m

func _build_terrain() -> void:
	var mat := snow_material(Color.WHITE)
	var snow: Color = data.snow
	var rock: Color = data.rock
	var rows := int((n - 1) / 2.0)
	var nc := COLS.size()
	var verts := PackedVector3Array()
	verts.resize(rows * nc)
	for r in rows:
		var z := float(PRE - r * 2)
		var cx := center(-z)
		for c in nc:
			var x: float = cx + COLS[c]
			verts[r * nc + c] = Vector3(x, ground(x, z), z)
	var norms := PackedVector3Array()
	norms.resize(rows * nc)
	var cols := PackedColorArray()
	cols.resize(rows * nc)
	for r in rows:
		for c in nc:
			var dx := verts[r * nc + mini(c + 1, nc - 1)] - verts[r * nc + maxi(c - 1, 0)]
			var dz := verts[maxi(r - 1, 0) * nc + c] - verts[mini(r + 1, rows - 1) * nc + c]
			var nn := dz.cross(dx).normalized()
			norms[r * nc + c] = nn
			var pipe := a_pipe[r * 2] if absf(COLS[c]) < 13.0 else 0.0
			var rk := smoothstep(0.74, 0.58, nn.y) * (1.0 - pipe)
			var col := snow.lerp(rock, rk)
			col.a = (1.0 - rk) * (1.0 if absf(COLS[c]) < a_w[r * 2] else 0.3)
			cols[r * nc + c] = col
	var chunk := 32
	var r0 := 0
	while r0 < rows - 1:
		var r1 := mini(r0 + chunk, rows - 1)
		var idx := PackedInt32Array()
		for r in r1 - r0:
			for c in nc - 1:
				var a := r * nc + c
				idx.append_array([a, a + nc, a + 1, a + 1, a + nc, a + nc + 1])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts.slice(r0 * nc, (r1 + 1) * nc)
		arr[Mesh.ARRAY_NORMAL] = norms.slice(r0 * nc, (r1 + 1) * nc)
		arr[Mesh.ARRAY_COLOR] = cols.slice(r0 * nc, (r1 + 1) * nc)
		arr[Mesh.ARRAY_INDEX] = idx
		_add_mesh(arr, mat)
		r0 = r1

func _add_mesh(arr: Array, mat: Material) -> MeshInstance3D:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	add_child(mi)
	return mi

func flat_mat(c: Color, rough := 0.7, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m

func _build_kickers() -> void:
	var snow_m := flat_mat(Color(data.snow) * 0.97, 0.8)
	snow_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var line_m := flat_mat(Color(0.05, 0.3, 0.85), 0.8, 0.25)
	line_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k in kickers:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ln := SurfaceTool.new()
		ln.begin(Mesh.PRIMITIVE_TRIANGLES)
		var steps := 8
		var hw: float = k.w * 0.5
		for i in steps:
			var t0 := float(i) / steps
			var t1 := float(i + 1) / steps
			var q := []
			for t in [t0, t1]:
				var s: float = k.s - k.len + t * k.len
				for side in [-hw, 0.0, hw]:
					var x: float = center(s) + k.d + side
					var g := ground(x, -s)
					q.append([Vector3(x, g + k.h * pow(t, 1.7) + 0.03, -s), Vector3(x, g - 0.5, -s)])
			_quad(st, q[0][0], q[1][0], q[4][0], q[3][0])
			_quad(st, q[1][0], q[2][0], q[5][0], q[4][0])
			_quad(st, q[0][1], q[0][0], q[3][0], q[3][1])
			_quad(st, q[2][0], q[2][1], q[5][1], q[5][0])
			var up := Vector3.UP * 0.03
			for e in [[0, 1, 3, 4], [2, 1, 5, 4]]:
				var a: Vector3 = q[e[0]][0]
				var b: Vector3 = q[e[2]][0]
				_quad(ln, a + up, a.lerp(q[e[1]][0], 0.09) + up, b.lerp(q[e[3]][0], 0.09) + up, b + up)
			if i == steps - 1:
				_quad(st, q[3][1], q[3][0], q[4][0], q[4][1])
				_quad(st, q[4][1], q[4][0], q[5][0], q[5][1])
				_quad(ln, q[3][0].lerp(q[0][0], 0.35) + up, q[5][0].lerp(q[2][0], 0.35) + up, q[5][0] + up, q[3][0] + up)
		for pair in [[st, snow_m], [ln, line_m]]:
			pair[0].generate_normals()
			var mi := MeshInstance3D.new()
			mi.mesh = pair[0].commit()
			mi.material_override = pair[1]
			add_child(mi)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, c, b, a, d, c]:
		st.add_vertex(v)

func _build_rails() -> void:
	var mats := {"pipe": flat_mat(Color(0.95, 0.35, 0.1), 0.35), "box": flat_mat(Color(0.12, 0.35, 0.85), 0.5), "log": flat_mat(Color(0.36, 0.23, 0.14), 0.95)}
	var post_m := flat_mat(Color(0.25, 0.27, 0.3), 0.5)
	for r in rails:
		var pts: Array[Vector3] = []
		var hgt := 0.75 if r.type != "log" else 0.7
		var s: float = r.s0
		while s <= r.s1 + 0.01:
			var x: float = center(s) + r.d
			pts.append(Vector3(x, ground(x, -s) + hgt, -s))
			s += 2.0
		# glaetten, damit Rails nicht dem Buckel-Noise folgen
		for it in 6:
			for i in range(1, pts.size() - 1):
				pts[i].y = maxf(lerpf(pts[i].y, (pts[i - 1].y + pts[i + 1].y) * 0.5, 0.7), ground(pts[i].x, pts[i].z) + 0.35)
		r.pts = pts
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var mesh: Mesh
			if r.type == "box":
				mesh = BoxMesh.new()
				mesh.size = Vector3(0.6, 0.16, a.distance_to(b) + 0.03)
			else:
				mesh = CylinderMesh.new()
				mesh.top_radius = 0.09 if r.type == "pipe" else 0.24
				mesh.bottom_radius = mesh.top_radius
				mesh.height = a.distance_to(b) + 0.03
				mesh.radial_segments = 8
				mesh.rings = 1
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mats[r.type]
			add_child(mi)
			var sink := Vector3.UP * (0.24 if r.type == "log" else 0.09)
			mi.look_at_from_position((a + b) * 0.5 - sink, b - sink, Vector3.UP)
			if r.type != "box":
				mi.rotate_object_local(Vector3.RIGHT, PI / 2)
			if i % 4 == 1:
				var p := MeshInstance3D.new()
				p.mesh = BoxMesh.new()
				p.mesh.size = Vector3(0.1, 1.2, 0.1)
				p.material_override = post_m
				p.position = a - Vector3.UP * 0.75
				add_child(p)

func _build_bones() -> void:
	var gold := flat_mat(Color(1.0, 0.76, 0.12), 0.3, 0.55)
	for i in 5:
		var s := length * (0.12 + 0.18 * i)
		var d := rng.randf_range(-0.55, 0.55) * samp(a_w, s)
		var up := 1.3
		if i % 2 == 1 and kickers.size() > 0:
			# ueber dem naechsten Kicker, in der Flugbahn
			var best: Dictionary = kickers[0]
			for k in kickers:
				if absf(k.s - s) < absf(best.s - s):
					best = k
			s = best.s + 9.0
			d = best.d
			up = 3.6
		var x := center(s) + d
		var node := Node3D.new()
		for part in [[Vector3(0.11, 0.8, 0.11), Vector3.ZERO, true], [Vector3(0.17, 0, 0), Vector3(0.13, 0.42, 0), false], [Vector3(0.17, 0, 0), Vector3(-0.13, 0.42, 0), false], [Vector3(0.17, 0, 0), Vector3(0.13, -0.42, 0), false], [Vector3(0.17, 0, 0), Vector3(-0.13, -0.42, 0), false]]:
			var mi := MeshInstance3D.new()
			if part[2]:
				mi.mesh = CylinderMesh.new()
				mi.mesh.top_radius = 0.11
				mi.mesh.bottom_radius = 0.11
				mi.mesh.height = 0.8
			else:
				mi.mesh = SphereMesh.new()
				mi.mesh.radius = 0.17
				mi.mesh.height = 0.34
			mi.material_override = gold
			mi.position = part[1]
			node.add_child(mi)
		node.position = Vector3(x, height(x, -s) + up, -s)
		node.rotation.z = 0.5
		add_child(node)
		bones.append({"pos": node.position, "node": node, "got": false})

func near_feature(s: float, d: float, margin := 3.0) -> bool:
	for k in kickers:
		if s > k.s - k.len - 25 and s < k.s + 50 and absf(d - k.d) < k.w * 0.5 + margin:
			return true
	for r in rails:
		if s > r.s0 - 25 and s < r.s1 + 14 and absf(d - r.d) < margin:
			return true
	return false

func _obstacle(x: float, z: float, r: float) -> void:
	var key := Vector2i(floori(x / 8.0), floori(z / 8.0))
	if not obstacles.has(key):
		obstacles[key] = []
	obstacles[key].append(Vector3(x, z, r))

func hit_obstacle(p: Vector3) -> bool:
	var kx := floori(p.x / 8.0)
	var kz := floori(p.z / 8.0)
	for i in range(-1, 2):
		for j in range(-1, 2):
			for o in obstacles.get(Vector2i(kx + i, kz + j), []):
				if Vector2(p.x - o.x, p.z - o.y).length() < o.z + 0.3:
					return p.y < ground(o.x, o.y) + 5.0
	return false

func _multi(mesh: Mesh, xf: Array, mat: Material) -> void:
	# In Abschnitte teilen, damit weit entfernte Instanzen weggelassen werden
	var groups := {}
	for t in xf:
		var g := int(-t.origin.z / 120.0)
		if not groups.has(g):
			groups[g] = []
		groups[g].append(t)
	for g in groups:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = groups[g].size()
		for i in groups[g].size():
			mm.set_instance_transform(i, groups[g][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		add_child(mi)

func _tree_mesh(birch: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := Color(0.86, 0.85, 0.82) if birch else Color(0.28, 0.19, 0.13)
	_cone(st, 0.0, 6.5 if birch else 1.6, 0.17, 0.05 if birch else 0.15, trunk, trunk, 0)
	if birch:
		for i in 7:
			var a := i * 2.4
			var y := 2.4 + i * 0.6
			var tip := Vector3(cos(a) * 1.5, y + 1.3, sin(a) * 1.5)
			var side := Vector3(-sin(a), 0, cos(a)) * 0.05
			for tri in [[Vector3(0, y, 0) - side, tip, Vector3(0, y, 0) + side], [Vector3(0, y + 0.12, 0), tip, Vector3(0, y - 0.05, 0)]]:
				for v in tri:
					st.set_color(Color(0.8, 0.82, 0.88))
					st.set_normal(Vector3.UP)
					st.add_vertex(v)
	else:
		for i in 4:
			var y := 0.9 + i * 1.25
			var r := 1.75 - i * 0.38
			_cone(st, y, y + 1.9, r, 0.05, Color(0.09, 0.22, 0.17), Color(0.82, 0.88, 0.94), i)
	return st.commit()

func _cone(st: SurfaceTool, y0: float, y1: float, r0: float, r1: float, c0: Color, c1: Color, tw: int) -> void:
	for i in 7:
		var a := (i + tw * 0.5) * TAU / 7
		var b := (i + 1 + tw * 0.5) * TAU / 7
		var p := [Vector3(cos(a) * r0, y0, sin(a) * r0), Vector3(cos(b) * r0, y0, sin(b) * r0), Vector3(cos(b) * r1, y1, sin(b) * r1), Vector3(cos(a) * r1, y1, sin(a) * r1)]
		var nn := Vector3(cos((a + b) * 0.5), 0.5, sin((a + b) * 0.5)).normalized()
		for j in [0, 1, 2, 0, 2, 3]:
			st.set_color(c0 if j < 2 else c1)
			st.set_normal(nn)
			st.add_vertex(p[j])

func _build_scenery() -> void:
	var trees := []
	var rocks := []
	var s := -30.0
	while s < length + 120:
		var w := samp(a_w, s)
		var cn := samp(a_canyon, s)
		var forest: float = data.forest * (1.0 - cn)
		for side in [-1.0, 1.0]:
			for j in 3:
				if rng.randf() < forest * 0.5:
					var d: float = side * (w + 6.0 + rng.randf() * (18.0 if j == 0 else 55.0))
					_place(trees, s + rng.randf() * 5.0, d, rng.randf_range(0.8, 1.6), 0.35)
			if rng.randf() < 0.14 + cn * 0.2:
				_place(rocks, s, side * (w + 3.0 + rng.randf() * 25.0), rng.randf_range(0.7, 2.6), 0.75)
		s += 5.0
	for i in int(length):
		if rng.randf() < a_trees[i + PRE] / 100.0:
			var d2 := rng.randf_range(-0.95, 0.95) * a_w[i + PRE]
			if not near_feature(i, d2):
				_place(trees, i, d2, rng.randf_range(0.9, 1.3), 0.35)
	var tm := StandardMaterial3D.new()
	tm.vertex_color_use_as_albedo = true
	tm.roughness = 0.95
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_multi(_tree_mesh(data.get("birch", false)), trees, tm)
	var rm := SphereMesh.new()
	rm.radius = 1.0
	rm.height = 1.7
	rm.radial_segments = 6
	rm.rings = 3
	_multi(rm, rocks, flat_mat(data.rock, 0.95))
	# Pistenmarkierung / Netze
	var poles := []
	s = 0.0
	while s < length:
		for side in [-1.0, 1.0]:
			var x: float = center(s) + side * (samp(a_w, s) + 0.5)
			poles.append(Transform3D(Basis(), Vector3(x, ground(x, -s) + 0.8, -s)))
		s += 25.0 if not data.nets else 8.0
	var pm := CylinderMesh.new()
	pm.top_radius = 0.05
	pm.bottom_radius = 0.05
	pm.height = 1.8
	pm.radial_segments = 5
	_multi(pm, poles, flat_mat(Color(0.9, 0.12, 0.12) if data.nets else Color(1.0, 0.5, 0.05), 0.6, 0.2))
	if data.nets:
		_nets()
	if data.get("night", false):
		_floodlights()

func _place(list: Array, s: float, d: float, sc: float, r: float) -> void:
	var x := center(s) + d
	var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc)
	list.append(Transform3D(b, Vector3(x, ground(x, -s) - 0.15, -s)))
	_obstacle(x, -s, r * sc)

func _nets() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var s := 0.0
		while s < length - 8:
			var p := []
			for q in [s, s + 8.0]:
				var x: float = center(q) + side * (samp(a_w, q) + 0.5)
				p.append(Vector3(x, ground(x, -q) + 0.2, -q))
			_quad(st, p[0], p[1], p[1] + Vector3.UP * 1.3, p[0] + Vector3.UP * 1.3)
			s += 8.0
	st.generate_normals()
	var m := flat_mat(Color(0.9, 0.15, 0.12, 0.45), 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)

func _floodlights() -> void:
	var s := 20.0
	var side := 1.0
	var pole_m := flat_mat(Color(0.3, 0.32, 0.36))
	var lamp_m := flat_mat(Color(1.0, 0.92, 0.7), 0.5, 3.0)
	while s < length + 40:
		var x := center(s) + side * (samp(a_w, s) + 2.0)
		var g := ground(x, -s)
		var pole := MeshInstance3D.new()
		pole.mesh = BoxMesh.new()
		pole.mesh.size = Vector3(0.18, 9, 0.18)
		pole.material_override = pole_m
		pole.position = Vector3(x, g + 4.5, -s)
		add_child(pole)
		var lamp := MeshInstance3D.new()
		lamp.mesh = BoxMesh.new()
		lamp.mesh.size = Vector3(1.4, 0.5, 0.3)
		lamp.material_override = lamp_m
		lamp.position = Vector3(x - side * 0.4, g + 9, -s)
		add_child(lamp)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.88, 0.66)
		l.light_energy = 7.0
		l.omni_range = 36.0
		l.omni_attenuation = 0.8
		l.position = Vector3(x - side * 4.0, g + 9, -s)
		l.distance_fade_enabled = true
		l.distance_fade_begin = 90.0
		l.distance_fade_length = 30.0
		add_child(l)
		side = -side
		s += 42.0

func _build_gates() -> void:
	for g in [[4.0, "START", Color(0.1, 0.35, 0.85)], [length, "ZIEL", Color(0.9, 0.15, 0.15)]]:
		var s: float = g[0]
		var w := samp(a_w, s) * 0.8
		var cx := center(s)
		var y := ground(cx, -s)
		var m := flat_mat(g[2], 0.6, 0.15)
		for b in [[Vector3(0.6, 7, 0.6), Vector3(-w, 3, 0)], [Vector3(0.6, 7, 0.6), Vector3(w, 3, 0)], [Vector3(w * 2 + 0.6, 1.5, 0.6), Vector3(0, 6.2, 0)]]:
			var mi := MeshInstance3D.new()
			mi.mesh = BoxMesh.new()
			mi.mesh.size = b[0]
			mi.material_override = m
			mi.position = Vector3(cx, y, -s) + b[1]
			add_child(mi)
		var l := Label3D.new()
		l.text = g[1]
		l.font_size = 160
		l.pixel_size = 0.008
		l.outline_size = 0
		l.position = Vector3(cx, y + 6.2, -s + 0.35)
		add_child(l)
