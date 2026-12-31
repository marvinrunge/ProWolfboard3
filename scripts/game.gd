extends Node3D
## Spielablauf: Menue, Lauf, Kamera, Himmel, Effekte, Speicherstand.

const Tracks := preload("res://scripts/tracks.gd")
const Track := preload("res://scripts/track.gd")
const Rider := preload("res://scripts/rider.gd")
const UI := preload("res://scripts/ui.gd")
const SAVE := "user://wolfboard.json"

var ui
var track
var rider
var world: Node3D
var cam := Camera3D.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var sky_mat := ShaderMaterial.new()
var peaks: MeshInstance3D
var spray: CPUParticles3D
var flakes: CPUParticles3D
var trail: MeshInstance3D
var trail_pts: Array = []
var trail_mat: StandardMaterial3D
var mode := "menu"        # menu, count, run, done
var idx := 0
var time := 0.0
var count := 0.0
var bones := 0
var sec_i := -1
var done_t := 0.0
var shake := 0.0
var save := {}
var cam_dir := Vector3.FORWARD
var look := Vector3.ZERO
var sounds := {}
var loop_lv := {}
var max_scale := 1.0
var fps_t := 0.0
var fps_n := 0

func _ready() -> void:
	randomize()
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_inputs()
	_load()
	_environment()
	_audio()
	add_child(cam)
	cam.far = 900.0
	cam.fov = 68
	ui = UI.new()
	add_child(ui)
	ui.play.connect(func(i): _fullscreen(); start_track(i))
	ui.retry.connect(func(): get_tree().paused = false; start_track(idx))
	ui.to_menu.connect(func(): get_tree().paused = false; menu())
	ui.resume.connect(func(): get_tree().paused = false; ui.show_only("hud"))
	ui.mute.connect(toggle_mute)
	ui.pause_req.connect(pause_game)
	ui.apk.connect(func(): JavaScriptBridge.eval("location.href='ProWolfboard.apk'", true))
	if ui.touch_mode:
		_mobile_quality()
	menu()
	# Fuer Tests und Direktlinks: ?track=2
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("new URLSearchParams(location.search).get('track')||''", true)
		if str(q).is_valid_int():
			start_track(clampi(int(str(q)) - 1, 0, Tracks.ALL.size() - 1))

func _inputs() -> void:
	var map := {
		"left": [KEY_LEFT, KEY_A, JOY_BUTTON_DPAD_LEFT], "right": [KEY_RIGHT, KEY_D, JOY_BUTTON_DPAD_RIGHT],
		"up": [KEY_UP, KEY_W, JOY_BUTTON_DPAD_UP], "down": [KEY_DOWN, KEY_S, JOY_BUTTON_DPAD_DOWN],
		# Tastenkreuz wie auf dem PS2-Pad: unten Sprung, links Trick, rechts Grab, oben Grind
		"jump": [KEY_SPACE, KEY_K, JOY_BUTTON_A], "flip": [KEY_Z, KEY_J, JOY_BUTTON_X], "grab": [KEY_X, KEY_L, JOY_BUTTON_B], "grind": [KEY_C, KEY_I, JOY_BUTTON_Y],
		"spin_l": [KEY_Q, KEY_Q, JOY_BUTTON_LEFT_SHOULDER], "spin_r": [KEY_E, KEY_E, JOY_BUTTON_RIGHT_SHOULDER],
		"restart": [KEY_R, KEY_R, JOY_BUTTON_BACK], "pause": [KEY_ESCAPE, KEY_P, JOY_BUTTON_START], "mute": [KEY_M, KEY_M, JOY_BUTTON_RIGHT_STICK],
	}
	for a in map:
		InputMap.add_action(a, 0.35)
		for i in 2:
			var k := InputEventKey.new()
			k.physical_keycode = map[a][i]
			InputMap.action_add_event(a, k)
		var j := InputEventJoypadButton.new()
		j.button_index = map[a][2]
		InputMap.action_add_event(a, j)
	for ax in [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0], ["up", JOY_AXIS_LEFT_Y, -1.0], ["down", JOY_AXIS_LEFT_Y, 1.0]]:
		var m := InputEventJoypadMotion.new()
		m.axis = ax[1]
		m.axis_value = ax[2]
		InputMap.action_add_event(ax[0], m)

func _environment() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type sky;
uniform vec3 top : source_color;
uniform vec3 hor : source_color;
uniform vec3 suncol : source_color;
uniform float night = 0.0;
float hash(vec3 p){ p=fract(p*0.3183099+.1); p*=17.0; return fract(p.x*p.y*p.z*(p.x+p.y+p.z)); }
void sky(){
 float h = clamp(EYEDIR.y,0.0,1.0);
 vec3 c = mix(hor, top, pow(h,0.55));
 float d = max(dot(EYEDIR, LIGHT0_DIRECTION),0.0);
 c += suncol*(pow(d,900.0)*3.0 + pow(d,12.0)*0.22)*(1.0-night*0.6);
 if(night>0.5){ vec3 g=floor(EYEDIR*170.0); c += vec3(step(0.9975,hash(g)))*h*1.3; }
 COLOR = c;
}
"""
	sky_mat.shader = sh
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 55.0
	sun.shadow_bias = 0.06
	add_child(sun)
	# Bergpanorama, folgt der Kamera
	peaks = MeshInstance3D.new()
	var pm := ShaderMaterial.new()
	var ps := Shader.new()
	ps.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec3 hor : source_color;
void fragment(){ ALBEDO = mix(COLOR.rgb, hor, clamp(0.92 - UV.y*1.0, 0.25, 1.0)); }
"""
	pm.shader = ps
	peaks.material_override = pm
	add_child(peaks)

func _make_peaks(seed_v: int, snow: Color, rock: Color, dim: float) -> void:
	## Zwei Ringe aus einzelnen, unregelmaessigen Gipfeln
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in 2:
		var cnt := 26 if ring == 0 else 20
		var dist := 800.0 if ring == 0 else 640.0
		for i in cnt:
			var a := (i + r.randf_range(-0.35, 0.35)) * TAU / cnt
			var h := r.randf_range(110, 250) if ring == 0 else r.randf_range(35, 105)
			var rad := h * r.randf_range(0.9, 1.25) + 60.0
			var c := Vector3(cos(a) * dist, -90, sin(a) * dist)
			var seg := 9
			var lv := [[0.0, 1.0], [0.38, 0.62], [0.7, 0.3], [1.0, 0.0]]
			var pts := []
			for l in 4:
				var row := []
				for j in seg:
					var b := j * TAU / seg + l * 0.3
					var q: float = rad * lv[l][1] * r.randf_range(0.75, 1.25)
					row.append(c + Vector3(cos(b) * q, (h + 90) * lv[l][0] + (r.randf_range(-0.08, 0.08) * h if l in [1, 2] else 0.0), sin(b) * q))
				pts.append(row)
			for l in 3:
				for j in seg:
					var j2 := (j + 1) % seg
					for tri in [[pts[l][j], pts[l][j2], pts[l + 1][j2]], [pts[l][j], pts[l + 1][j2], pts[l + 1][j]]]:
						var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
						if n.y < 0: n = -n
						var lit := clampf(0.62 + 0.45 * n.dot(sun.basis.z), 0.35, 1.05)
						var rk := clampf([0.55, 0.42, 0.1][l] + r.randf_range(-0.3, 0.3), 0.0, 0.8)
						var col := snow.lerp(rock, rk) * lit * dim
						for v in tri:
							st.set_color(col)
							st.set_uv(Vector2(0, clampf((v.y + 90.0) / 340.0 + (0.12 if ring == 1 else 0.0), 0, 1)))
							st.add_vertex(v)
	peaks.mesh = st.commit()

func _setup_world(i: int) -> void:
	if world:
		world.queue_free()
	world = Node3D.new()
	add_child(world)
	var d: Dictionary = Tracks.ALL[i]
	track = Track.new()
	world.add_child(track)
	track.build(d)
	var night: bool = d.get("night", false)
	sky_mat.set_shader_parameter("top", d.sky[0])
	sky_mat.set_shader_parameter("hor", d.sky[1])
	sky_mat.set_shader_parameter("suncol", d.sun)
	sky_mat.set_shader_parameter("night", 1.0 if night else 0.0)
	peaks.material_override.set_shader_parameter("hor", d.sky[1])
	sun.light_color = d.sun
	sun.light_energy = d.energy * (0.4 if night else 0.55)
	sun.rotation_degrees = Vector3(d.sun_deg[0], d.sun_deg[1], 0)
	_make_peaks(d.seed, d.snow, d.rock, 0.3 if night else 1.0)
	env.ambient_light_color = Color(0.6, 0.72, 0.95) if not night else Color(0.3, 0.4, 0.8)
	env.ambient_light_energy = 0.5 if not night else 0.3
	env.fog_light_color = d.sky[1]
	env.fog_density = 0.0016 if d.snowfall == 0 else 0.0034
	rider = Rider.new()
	world.add_child(rider)
	rider.setup(track)
	rider.trick_text.connect(func(t): ui.big(t, Color(1, 0.85, 0.3) if t.begins_with("VOLL") else Color.WHITE))
	rider.banked.connect(func(p, _t): if p >= 500: ui.big("+" + ui.fmt(p), Color(1, 0.65, 0.2)))
	rider.crashed.connect(func(): shake = 1.0; ui.big("STURZ!", Color(1, 0.35, 0.3)))
	rider.landed.connect(func(t): if t > 0.7: shake = minf(t * 0.22, 0.6))
	rider.sfx.connect(play_sfx)
	_effects(d)

func _effects(d: Dictionary) -> void:
	var dot := SphereMesh.new()
	dot.radius = 0.07
	dot.height = 0.14
	dot.radial_segments = 5
	dot.rings = 2
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(d.snow, 0.8)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dot.material = m
	spray = CPUParticles3D.new()
	spray.mesh = dot
	spray.amount = 170
	spray.lifetime = 0.65
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	spray.emission_sphere_radius = 0.35
	spray.spread = 38
	spray.initial_velocity_min = 2.0
	spray.initial_velocity_max = 6.0
	spray.gravity = Vector3(0, -9, 0)
	spray.scale_amount_min = 0.25
	spray.scale_amount_max = 0.8
	spray.emitting = false
	world.add_child(spray)
	flakes = CPUParticles3D.new()
	var fm := dot.duplicate()
	fm.radius = 0.035
	fm.height = 0.07
	flakes.mesh = fm
	flakes.amount = 350 if d.snowfall > 0 else 60
	flakes.lifetime = 2.6
	flakes.preprocess = 2.0
	flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flakes.emission_box_extents = Vector3(20, 9, 22)
	flakes.direction = Vector3(0.3, -1, 0.2)
	flakes.initial_velocity_min = 1.5
	flakes.initial_velocity_max = 4
	flakes.gravity = Vector3.ZERO
	world.add_child(flakes)
	trail = MeshInstance3D.new()
	trail.mesh = ImmediateMesh.new()
	trail_mat = StandardMaterial3D.new()
	trail_mat.albedo_color = Color(Color(d.snow) * Color(0.62, 0.72, 0.9), 0.55)
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail_mat.roughness = 1.0
	world.add_child(trail)
	trail_pts = []

func menu() -> void:
	mode = "menu"
	_setup_world(idx)
	ui.refresh_menu(save)
	ui.show_only("menu")

func start_track(i: int) -> void:
	idx = i
	_setup_world(i)
	mode = "count"
	count = 2.4
	time = 0.0
	bones = 0
	sec_i = -1
	done_t = 0.0
	ui.show_only("hud")
	ui.big(Tracks.ALL[i].name, Color.WHITE, 1.6)
	cam_dir = Vector3.FORWARD
	_camera(1.0, true)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("mute"):
		toggle_mute()
	if mode in ["count", "run"]:
		if e.is_action_pressed("pause"):
			pause_game()
			get_viewport().set_input_as_handled()
		elif e.is_action_pressed("restart"):
			start_track(idx)

func pause_game() -> void:
	if mode in ["count", "run"] and not get_tree().paused:
		get_tree().paused = true
		for n in ["wind", "carve", "grind"]:
			sounds[n].volume_db = -60
		ui.show_only("pause")

func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_GO_BACK_REQUEST and ui:   # Android-Zurueck-Taste
		if mode in ["count", "run"] and not get_tree().paused:
			pause_game()
		elif mode != "menu":
			get_tree().paused = false
			menu()
		else:
			get_tree().quit()
	if w == NOTIFICATION_APPLICATION_FOCUS_OUT and ui and ui.touch_mode:
		pause_game()

func _fullscreen() -> void:
	## Android: Vollbild + Querformat. iPhone-Safari kann das nicht und ignoriert es.
	if ui.touch_mode and OS.has_feature("web"):
		JavaScriptBridge.eval("(async()=>{try{if(!document.fullscreenElement)await document.documentElement.requestFullscreen({navigationUI:'hide'});await screen.orientation.lock('landscape')}catch(e){}})()", true)

func _mobile_quality() -> void:
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED
	var px := Vector2(DisplayServer.window_get_size())
	max_scale = clampf(sqrt(1100000.0 / maxf(px.x * px.y, 1.0)), 0.35, 1.0)
	vp.scaling_3d_scale = max_scale
	RenderingServer.directional_shadow_atlas_set_size(1024, true)
	sun.directional_shadow_max_distance = 32.0

func _adapt(dt: float) -> void:
	## Haelt das Spiel fluessig: Aufloesung, dann Schatten reduzieren
	fps_t += dt
	fps_n += 1
	if fps_t < 2.0:
		return
	var fps := fps_n / fps_t
	fps_t = 0.0
	fps_n = 0
	if fps < 42.0:
		var vp := get_viewport()
		if vp.scaling_3d_scale > max_scale * 0.6:
			vp.scaling_3d_scale = maxf(vp.scaling_3d_scale * 0.85, max_scale * 0.6)
		elif sun.shadow_enabled:
			sun.shadow_enabled = false
		else:
			flakes.visible = false

func toggle_mute() -> void:
	AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))

func _audio() -> void:
	for n in ["jump", "land", "grab", "rail", "crash", "bone", "howl", "wind", "carve", "grind", "music"]:
		var st: AudioStream = load("res://audio/%s.%s" % [n, "ogg" if n == "music" else "wav"])
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		if n == "music":
			st.loop = true
			p.volume_db = -13
		elif n in ["wind", "carve", "grind"]:
			st.loop_mode = AudioStreamWAV.LOOP_FORWARD
			st.loop_end = int(st.get_length() * st.mix_rate)
			p.volume_db = -60
		else:
			p.volume_db = -7
			p.max_polyphony = 3
		p.stream = st
		add_child(p)
		sounds[n] = p
		if n in ["wind", "carve", "grind", "music"]:
			p.play()

func play_sfx(n: String) -> void:
	if sounds.has(n):
		sounds[n].play()

func _loops(dt: float) -> void:
	var on: bool = mode in ["run", "done"] and not get_tree().paused
	var spd: float = rider.speed()
	var g: bool = rider.state in ["ground", "done"]
	var lv := {
		"wind": clampf(spd / 42.0, 0, 1) * (0.55 if g else 0.75) if on else 0.0,
		"carve": (0.1 + absf(rider.lean) * 0.4 + (0.4 if rider.in_y < -0.5 else 0.0)) * clampf(spd / 20.0, 0, 1) if on and g else 0.0,
		"grind": 0.55 if on and rider.state == "rail" else 0.0,
	}
	for n in lv:
		loop_lv[n] = lerpf(loop_lv.get(n, 0.0), lv[n], 1.0 - exp(-10.0 * dt))
		sounds[n].volume_db = linear_to_db(maxf(loop_lv[n], 0.0005)) - 6.0
	sounds.wind.pitch_scale = 0.8 + clampf(spd / 45.0, 0, 1) * 0.6

func _physics_process(dt: float) -> void:
	if mode == "count":
		var before := ceili(count)
		count -= dt
		if count < 1.0 and before != ceili(count):
			ui.big("LOS!" if count <= 0.0 else "BEREIT?", Color(1, 0.7, 0.2))
		if count <= 0:
			mode = "run"
			rider.start()
	if mode == "run":
		rider.in_x = Input.get_axis("left", "right")
		rider.in_y = Input.get_axis("down", "up")
		rider.in_grab = Input.is_action_pressed("grab")
		rider.in_grind = Input.is_action_pressed("grind")
		if ui.touch_mode:
			var ax: Vector2 = ui.touch.axis()
			if ax != Vector2.ZERO:
				rider.in_x = ax.x
				rider.in_y = ax.y
		rider.in_spin = Input.get_axis("spin_l", "spin_r")
		if Input.is_action_just_pressed("flip"):
			rider.press_flip()
		rider.in_jump = Input.is_action_pressed("jump")
		if Input.is_action_just_released("jump"):
			rider.release_jump()
		time += dt
		_bones()
		_sections()
		if -rider.position.z >= track.length:
			_finish()
	if mode == "done":
		done_t += dt
		if done_t > 2.4 and not ui.result.visible:
			ui.show_only("result")
	if mode != "menu" and mode != "count":
		rider.step(dt)
	else:
		rider.in_y = 0.0
		rider._animate(dt)

func _sections() -> void:
	var s: float = -rider.position.z
	while sec_i + 1 < track.section_marks.size() and s >= track.section_marks[sec_i + 1][0]:
		sec_i += 1
		ui.section(track.section_marks[sec_i][1])

func _bones() -> void:
	for b in track.bones:
		if not b.got and rider.position.distance_squared_to(b.pos - Vector3(0, 0.7, 0)) < 5.5:
			b.got = true
			b.node.visible = false
			bones += 1
			rider.score += 500
			ui.big("Goldknochen %d/5" % bones, Color(1, 0.85, 0.3))
			play_sfx("bone")

func _finish() -> void:
	rider.finish()
	mode = "done"
	var d: Dictionary = Tracks.ALL[idx]
	var time_ok: bool = time <= d.goal_time
	if time_ok:
		rider.score += 3000
	if bones == 5:
		rider.score += 5000
	var medal := 0
	for g in d.goal_score:
		if rider.score >= g:
			medal += 1
	var old: Dictionary = save.get(str(idx), {})
	var rec: bool = rider.score > int(old.get("score", 0))
	save[str(idx)] = {"score": maxi(rider.score, int(old.get("score", 0))), "medal": maxi(medal, int(old.get("medal", 0))), "bones": maxi(bones, int(old.get("bones", 0))), "time": minf(time, float(old.get("time", 9999)))}
	_store()
	ui.res_title.text = ["ZIEL!", "BRONZE!", "SILBER!", "GOLD!"][medal]
	var next := "Alle Medaillen geholt!" if medal == 3 else "Nächste Medaille ab %s" % ui.fmt(d.goal_score[medal])
	ui.res_body.text = "Punkte: %s%s\nZeit: %s  (Ziel %s: %s)\nGoldknochen: %d/5%s\nBeste Combo: %s\nLängster Sprung: %.1f s     Stürze: %d\n%s" % [ui.fmt(rider.score), "   NEUER REKORD!" if rec else "", ui.clock(time), ui.clock(d.goal_time), "+3.000" if time_ok else "verpasst", bones, "  +5.000" if bones == 5 else "", ui.fmt(rider.best_combo), rider.best_air, rider.bails, next]
	play_sfx("howl")

func _process(dt: float) -> void:
	if rider == null:
		return
	_loops(dt)
	if ui.touch_mode and mode == "run":
		_adapt(dt)
	_camera(dt, false)
	for b in track.bones:
		b.node.rotation.y += dt * 2.5
	if mode != "menu":
		ui.update_hud(rider, time, track, bones, dt)
	peaks.position = Vector3(cam.position.x, cam.position.y - 95, cam.position.z)
	flakes.position = cam.position + rider.vel * 0.5 + Vector3(0, 5, -8)
	_snow_fx()

func _snow_fx() -> void:
	var grounded: bool = rider.state in ["ground", "done"]
	var v: Vector3 = rider.vel
	var carve: float = absf(rider.lean) + (1.0 if rider.in_y < -0.5 or rider.state == "done" else 0.0)
	spray.emitting = (grounded and v.length() > 5.0 and carve > 0.25) or rider.state == "bail"
	spray.position = rider.position + Vector3(0, 0.1, 0)
	spray.direction = (Vector3(-rider.lean * 1.2, 0.8, 0) + v.normalized() * 0.5).normalized()
	spray.initial_velocity_max = 3.0 + v.length() * 0.16
	if mode in ["run", "done"]:
		var p: Vector3 = rider.position + rider.up * 0.05
		var side: Vector3 = rider.model.basis.x * 0.15
		if trail_pts.is_empty() or trail_pts[-1][0].distance_to(p) > 0.8:
			trail_pts.append([p, side, grounded])
			if trail_pts.size() > 90:
				trail_pts.pop_front()
			var im: ImmediateMesh = trail.mesh
			im.clear_surfaces()
			if trail_pts.size() > 2:
				im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, trail_mat)
				for i in trail_pts.size() - 1:
					var a: Array = trail_pts[i]
					var b: Array = trail_pts[i + 1]
					if i == 0 or (a[2] and b[2]):
						for q in [a[0] - a[1], b[0] - b[1], a[0] + a[1], a[0] + a[1], b[0] - b[1], b[0] + b[1]]:
							im.surface_set_normal(Vector3.UP)
							im.surface_add_vertex(q if a[2] else a[0])
				im.surface_end()

func _camera(dt: float, snap: bool) -> void:
	var p: Vector3 = rider.position
	if mode == "menu":
		var a := Time.get_ticks_msec() * 0.00015 + 0.9
		cam.position = p + Vector3(cos(a) * 3.2 , 1.5, -absf(sin(a)) * 2.2 - 1.4)
		cam.look_at(p + Vector3(0, 0.85, 0) + cam.position.direction_to(p).cross(Vector3.UP) * -1.1)
		cam.fov = 55
		return
	var v: Vector3 = rider.vel
	var want := Vector3(v.x, 0, v.z)
	want = want.normalized() if want.length() > 2.0 else Vector3.FORWARD
	want = want.lerp(Vector3.FORWARD, 0.25).normalized()
	cam_dir = cam_dir.lerp(want, 1.0 if snap else 1.0 - exp(-4.5 * dt)).normalized()
	var spd := v.length()
	var dist := 4.3 + spd * 0.035
	if mode == "done":
		var a2 := done_t * 0.7
		cam_dir = Vector3.FORWARD.rotated(Vector3.UP, minf(a2, 2.6))
		dist = 4.5
	var goal := p - cam_dir * dist + Vector3.UP * 2.15
	goal.y = maxf(goal.y, track.height(goal.x, goal.z) + 1.1)
	cam.position = goal
	var tgt := p + cam_dir * 3.0 + Vector3.UP * (0.9 if mode != "done" else 0.6)
	look = tgt if snap else look.lerp(tgt, 1.0 - exp(-22.0 * dt))
	shake = move_toward(shake, 0, dt * 1.8)
	if shake > 0:
		cam.position += Vector3(randf() - 0.5, randf() - 0.5, 0) * shake * 0.35
	cam.look_at(look)
	cam.fov = lerpf(cam.fov, 66.0 + clampf(spd, 0, 45) * 0.42, 1.0 if snap else dt * 3)

func _load() -> void:
	if FileAccess.file_exists(SAVE):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if d is Dictionary:
			save = d

func _store() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save))
