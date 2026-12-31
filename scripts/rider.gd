extends Node3D
## Arcade-Physik auf der Hoehenfunktion der Strecke + Trick-System.

signal trick_text(text: String)
signal banked(points: int, text: String)
signal crashed
signal landed(air_time: float)
signal sfx(name: String)

const G := 13.0
const G_AIR := 11.8
const Model := preload("res://scripts/rider_model.gd")
const GRABS := {"": ["Indy", "indy", 350], "left": ["Melon", "melon", 400], "right": ["Tail Grab", "tail", 450], "up": ["Nose Grab", "nose", 450], "down": ["Mondheuler", "howl", 600]}

var track
var model: Node3D
var vel := Vector3.ZERO
var yaw := 0.0            # 0 = bergab (-Z)
var up := Vector3.UP
var state := "ground"     # ground, air, rail, bail, idle, done
var air_t := 0.0
var spin := 0.0
var spin_v := 0.0
var flip := 0.0
var flip_v := 0.0
var fakie := false
var crouch := 0.0
var lean := 0.0
var jump_held := false
var grab := ""
var grab_t := 0.0
var air_tricks: Array = []
var rail: Dictionary = {}
var rail_s := 0.0
var rail_t := 0.0
var rail_cool := 0.0
var balance := 0.0
var bal_dir := 1.0
var bail_t := 0.0
var safe_t := 0.0
# Combo
var combo: Array = []
var combo_pts := 0
var combo_mult := 0
var combo_t := 0.0
var score := 0
var best_combo := 0
var moon := 0.0           # Vollmond-Leiste 0..1
var moon_on := 0.0
var bails := 0
var best_air := 0.0
# Eingaben (Spieler oder Testfahrer schreibt hier hinein)
var in_x := 0.0
var in_y := 0.0
var in_jump := false
var in_grab := false
var in_grind := false
var in_spin := 0.0          # L1/R1: schneller drehen
var flip_goal := 0.0
var corked := false
var grind_kind := ""

func setup(t) -> void:
	track = t
	model = Model.new()
	add_child(model)
	position = Vector3(track.center(0), track.height(track.center(0), 0), 0)
	up = track.normal(position.x, position.z)
	state = "idle"
	_orient(1.0)

func start() -> void:
	state = "ground"
	vel = Vector3(0, 0, -7)

func speed() -> float:
	return vel.length()

func dir_vec(a: float) -> Vector3:
	return Vector3(sin(a), 0, -cos(a))

func step(dt: float) -> void:
	safe_t = maxf(0, safe_t - dt)
	rail_cool = maxf(0, rail_cool - dt)
	if moon_on > 0.0:
		moon_on -= dt
		moon = maxf(0.0, moon_on / 10.0)
	match state:
		"ground", "done": _ground(dt)
		"air": _air(dt)
		"rail": _rail(dt)
		"bail": _bail(dt)
	if state == "ground" and combo_mult > 0:
		combo_t -= dt
		if combo_t <= 0:
			bank()
	_limits()
	if state in ["ground", "air"] and safe_t <= 0 and track.hit_obstacle(position):
		crash()
	_animate(dt)

func _limits() -> void:
	var s := -position.z
	var w: float = track.samp(track.a_w, s) + 22.0
	var cx: float = track.center(s)
	var d := position.x - cx
	if absf(d) > w:
		position.x = cx + signf(d) * w
		vel.x = -signf(d) * 3.0
		if state == "ground":
			yaw = -signf(d) * 0.4

func _ground(dt: float) -> void:
	var nrm: Vector3 = track.normal(position.x, position.z)
	up = up.lerp(nrm, 1.0 - exp(-16.0 * dt)).normalized()
	var x := in_x
	var braking := in_y < -0.5
	if state == "done":
		x = 0.0
		braking = true
	jump_held = in_jump and state == "ground"
	crouch = move_toward(crouch, 1.0 if jump_held else (0.65 if in_y > 0.5 else 0.25), dt * 4.0)
	var spd := vel.length()
	lean = move_toward(lean, x, dt * 5.0)
	yaw += lean * dt * lerpf(2.5, 1.45, clampf(spd / 35.0, 0, 1)) * (1.25 if braking else 1.0)
	yaw = clampf(yaw, -1.35, 1.35)
	if absf(x) < 0.1:
		var td := atan2(vel.x, -vel.z)
		yaw = lerp_angle(yaw, td, 1.0 - exp(-3.0 * dt))
	var f := dir_vec(yaw)
	f = (f - nrm * f.dot(nrm)).normalized()
	var r := f.cross(nrm).normalized()
	# Richtung an den Hang anpassen, Tempo erhalten
	var into := vel.dot(nrm)
	vel -= nrm * into
	if vel.length() > 0.1 and into > -6.0:
		vel = vel.normalized() * spd
	vel += (Vector3.DOWN * G - nrm * Vector3.DOWN.dot(nrm) * G) * dt
	var vf := vel.dot(f)
	var vl := vel.dot(r)
	vl *= exp(-(5.5 if not braking else 2.5) * dt)
	var drag := 0.0112 if in_y > 0.5 else 0.0148
	if moon_on > 0:
		drag *= 0.7
	vf -= (drag * vf * absf(vf) + 0.25 + maxf(vf - 27.0, 0.0) * 1.4) * dt
	if braking:
		vf = move_toward(vf, 3.0 if state == "ground" else 0.0, dt * 11.0)
	elif vf < 8.0:
		vf += 6.0 * dt
	vel = f * vf + r * vl
	var was_up := vel.y
	position += vel * dt
	var h: float = track.height(position.x, position.z)
	if state == "done":
		position.y = h
		return
	# Grind-Taste holt Kalle auch vom Boden aufs Rail
	if in_grind and rail_cool <= 0.0:
		air_t = 0.0
		air_tricks = []
		spin = 0.0
		flip = 0.0
		if _try_rail():
			return
	# Halfpipe: an der Coping-Kante nach oben und zurueck in die Pipe
	var s := -position.z
	var d: float = track.lateral(position)
	if track.samp(track.a_pipe, s) > 0.5 and absf(d) > 9.45 and absf(d) < 11.5 and vel.x * signf(d) > 1.5:
		var rise := maxf(maxf(vel.y, 0.0), absf(vel.x) * 0.9)
		position.x = track.center(s) + signf(d) * 9.4
		position.y = maxf(position.y, track.height(position.x, position.z))
		vel = Vector3(-signf(d) * 1.6, clampf(rise + (3.5 if jump_held else 1.5), 6.0, 13.0), vel.z)
		_takeoff()
		return
	var gap := position.y - h
	var n2: Vector3 = track.normal(position.x, position.z)
	var follow := -(n2.x * vel.x + n2.z * vel.z) / maxf(n2.y, 0.15)
	if gap > 0.3 or (gap > -0.02 and was_up - follow > 0.6):
		if jump_held:
			vel.y += 5.0
			sfx.emit("jump")
		_takeoff()
	else:
		position.y = h

func release_jump() -> void:
	## Ollie beim Loslassen der Sprungtaste
	if state == "ground":
		vel += Vector3.UP * lerpf(4.5, 6.8, crouch)
		position.y += 0.15
		sfx.emit("jump")
		_takeoff()
	elif state == "rail":
		_leave_rail(6.0)

func _takeoff() -> void:
	state = "air"
	air_t = 0.0
	spin = 0.0
	flip = 0.0
	spin_v = 0.0
	flip_goal = 0.0
	corked = false
	flip_v = 0.0
	grab = ""
	grab_t = 0.0
	air_tricks = []
	jump_held = false

func _air(dt: float) -> void:
	air_t += dt
	vel.y -= G_AIR * dt
	vel = vel.limit_length(37.0)
	position += vel * dt
	crouch = move_toward(crouch, 0.55, dt * 3)
	lean = move_toward(lean, 0.0, dt * 4)
	var h: float = track.height(position.x, position.z)
	var clear := position.y - h
	# Grabs
	if in_grab and air_t > 0.12:
		if grab == "":
			var k := ""
			if in_y > 0.5: k = "up"
			elif in_y < -0.5: k = "down"
			elif in_x < -0.5: k = "left"
			elif in_x > 0.5: k = "right"
			grab = k if k != "" else "std"
			grab_t = 0.0
			sfx.emit("grab")
		grab_t += dt
	elif grab != "":
		_end_grab()
	# Rotation
	var gf := 0.72 if grab != "" else 1.0
	var turn := clampf(in_x + in_spin * 1.35, -1.35, 1.35)
	if absf(turn) > 0.3:
		spin_v = move_toward(spin_v, turn * 7.0 * gf, dt * 30)
	else:
		var near := roundf(spin / PI) * PI
		spin_v = clampf((near - spin) * 7.0, -5.0, 5.0)
	var before := flip
	# Kurz vor der Landung dreht der Salto schneller, damit spaete Tricks noch aufgehen
	var gn: Vector3 = track.normal(position.x, position.z)
	var rel := vel.y + (gn.x * vel.x + gn.z * vel.z) / maxf(gn.y, 0.2)
	var eta := maxf((rel + sqrt(maxf(rel * rel + 2.0 * G_AIR * clear, 0.0))) / G_AIR, 0.05)
	var rate := clampf(absf(flip_goal - flip) / (eta * 0.85), 7.6 * gf, 14.0)
	flip = move_toward(flip, flip_goal, rate * dt)
	flip_v = (flip - before) / dt
	spin += spin_v * dt
	up = up.lerp(Vector3.UP.lerp(track.normal(position.x, position.z), 0.6), 1.0 - exp(-3.0 * dt)).normalized()
	if rail_cool <= 0 and _try_rail():
		return
	if clear <= 0.0:
		position.y = h
		_land()

func press_flip() -> void:
	## Trick-Taste: ein Druck = ein ganzer Salto, die Richtung bestimmt die Art
	if state != "air" or absf(flip_goal) >= TAU * 3 - 0.1:
		return
	var way := 1.0
	if flip_goal != 0.0:
		way = signf(flip_goal)
	elif in_y > 0.5:
		way = -1.0
	flip_goal += way * TAU
	if absf(in_x) > 0.5 and absf(in_y) <= 0.5:
		corked = true
	sfx.emit("grab")

func _end_grab() -> void:
	if grab_t > 0.2:
		var g: Array = GRABS["" if grab == "std" else grab]
		var mult := 1.0 + minf(grab_t, 2.0)
		air_tricks.append([g[0], int(g[2] * mult)])
		trick_text.emit(g[0])
	grab = ""

func _collect_air() -> void:
	if grab != "":
		_end_grab()
	var halves := int(roundf(absf(spin) / PI))
	var flips := int(roundf(absf(flip) / TAU))
	var txt := ""
	var pts := 0
	if flips > 0:
		txt = ("Doppel-" if flips == 2 else ("Dreifach-" if flips > 2 else "")) + ("Backflip" if flip > 0 else "Frontflip")
		if corked:
			txt = ["", "Rodeo", "Doppel-Cork", "Triple-Cork"][mini(flips, 3)]
			pts += 300
		pts += 900 * flips * flips
	if halves > 0:
		txt += (" " if txt != "" else "") + str(halves * 180)
		pts += 150 * halves + 100 * halves * (halves - 1)
	if flips > 0 and halves > 0:
		pts = int(pts * 1.3)
	if txt != "":
		if fakie:
			txt = "Switch " + txt
			pts = int(pts * 1.15)
		air_tricks.append([txt, pts])
	if air_t > 1.4:
		air_tricks.append(["Big Air", int(air_t * 200)])
	for t in air_tricks:
		add_trick(t[0], t[1])

func _land() -> void:
	var nrm: Vector3 = track.normal(position.x, position.z)
	var spin_err := absf(spin - roundf(spin / PI) * PI)
	var flip_err := absf(flip - roundf(flip / TAU) * TAU)
	best_air = maxf(best_air, air_t)
	if air_t > 0.35 and (spin_err > 0.95 or flip_err > 1.15):
		crash()
		return
	if air_t > 0.35:
		_collect_air()
		sfx.emit("land")
	if int(roundf(spin / PI)) % 2 != 0:
		fakie = not fakie
	var hv := Vector2(vel.x, vel.z)
	vel -= nrm * minf(vel.dot(nrm), 0.0)
	if hv.length() > 1.0:
		yaw = clampf(atan2(vel.x, -vel.z), -1.35, 1.35)
	spin = 0.0
	flip = 0.0
	crouch = 1.0 if air_t > 0.5 else crouch
	state = "ground"
	combo_t = 1.7
	landed.emit(air_t)

func add_trick(txt: String, pts: int) -> void:
	var reps := combo.count(txt)
	pts = int(pts * pow(0.6, reps))
	if moon_on > 0:
		pts *= 2
	combo.append(txt)
	combo_pts += pts
	combo_mult += 1
	combo_t = 1.7
	if moon_on <= 0:
		moon += pts / 9000.0
		if moon >= 1.0:
			moon = 1.0
			moon_on = 10.0
			sfx.emit("howl")
			trick_text.emit("VOLLMOND! Doppelte Punkte")

func bank() -> void:
	if combo_mult > 0:
		var p := combo_pts * combo_mult
		score += p
		best_combo = maxi(best_combo, p)
		banked.emit(p, " + ".join(combo.slice(-5)))
	clear_combo()

func clear_combo() -> void:
	combo = []
	combo_pts = 0
	combo_mult = 0

func _try_rail() -> bool:
	var s := -position.z
	for r in track.rails:
		if s < r.s0 or s > r.s1 - 3.0:
			continue
		var p := rail_point(r, s)
		var reach := 2.4 if in_grind else 0.75
		var dy := position.y - p.y
		if absf(position.x - p.x) < reach and dy < 0.45 and dy > (-1.3 if in_grind else -0.35) and vel.y < 3.0:
			_collect_air()
			if int(roundf(spin / PI)) % 2 != 0:
				fakie = not fakie
			rail = r
			rail_s = s
			rail_t = 0.0
			grind_kind = "up" if in_y > 0.5 else ("down" if in_y < -0.5 else ("side" if absf(in_x) > 0.5 else ""))
			balance = 0.05 * signf(position.x - p.x)
			bal_dir = 1.0 if randf() > 0.5 else -1.0
			state = "rail"
			spin = 0.0
			flip = 0.0
			sfx.emit("rail")
			return true
	return false

func rail_point(r: Dictionary, s: float) -> Vector3:
	var pts: Array = r.pts
	var f: float = clampf((s - r.s0) / 2.0, 0, pts.size() - 1.001)
	return pts[int(f)].lerp(pts[int(f) + 1], f - int(f))

func _rail(dt: float) -> void:
	rail_t += dt
	jump_held = in_jump
	crouch = move_toward(crouch, 1.0 if jump_held else 0.3, dt * 4)
	var spd := clampf(vel.length(), 9.0, 32.0)
	var a := rail_point(rail, rail_s)
	rail_s += spd * dt * 0.93
	position = rail_point(rail, rail_s)
	var dir := (rail_point(rail, minf(rail_s + 1, rail.s1)) - rail_point(rail, rail_s - 1)).normalized()
	vel = dir * spd
	yaw = atan2(dir.x, -dir.z)
	up = up.lerp(Vector3.UP, 0.2).normalized()
	balance += (bal_dir * 0.26 + balance * 1.15) * dt + in_x * 2.4 * dt
	lean = balance
	if absf(balance) > 1.0:
		_grind_points()
		crash()
		return
	if rail_s >= rail.s1:
		_leave_rail(2.5)

func _grind_points() -> void:
	if rail_t > 0.15:
		var nm: String = {"": "50-50", "side": "Boardslide", "up": "Nosepress", "down": "Tailpress"}[grind_kind]
		if rail.type == "log":
			nm += " am Baumstamm"
		add_trick(nm, int((200 if grind_kind == "" else 350) + rail_t * 700))
		trick_text.emit(nm)

func _leave_rail(boost: float) -> void:
	_grind_points()
	rail_cool = 0.5
	vel.y += boost
	position.y += 0.15
	_takeoff()

func crash() -> void:
	if state == "bail" or state == "done":
		return
	bails += 1
	clear_combo()
	moon = 0.0
	moon_on = 0.0
	grab = ""
	state = "bail"
	bail_t = 0.0
	crashed.emit()
	sfx.emit("crash")

func _bail(dt: float) -> void:
	bail_t += dt
	vel.x *= exp(-1.6 * dt)
	vel.z *= exp(-1.6 * dt)
	vel.y -= G * dt
	position += vel * dt
	var h: float = track.height(position.x, position.z)
	if position.y < h:
		position.y = h
		vel.y = maxf(vel.y, -vel.y * 0.25)
	flip = bail_t * 9.0
	spin = bail_t * 5.0
	if bail_t > 1.35:
		# Aufstehen, etwas zur Pistenmitte versetzt
		var cx: float = track.center(-position.z)
		var w: float = track.samp(track.a_w, -position.z)
		var d := clampf(position.x - cx, -w * 0.7, w * 0.7)
		position.x = cx + d
		position.y = track.height(position.x, position.z)
		flip = 0.0
		spin = 0.0
		yaw = 0.0
		fakie = false
		vel = Vector3(0, 0, -8)
		state = "ground"
		safe_t = 2.0

func finish() -> void:
	if state == "air":
		_collect_air()
	elif state == "rail":
		_grind_points()
	bank()
	spin = 0.0
	flip = 0.0
	state = "done"

func _animate(dt: float) -> void:
	_orient(dt)
	var kind := "ride"
	if state == "bail":
		kind = "bail"
	elif state == "rail":
		kind = "grind"
	elif state == "done":
		kind = "howl" if speed() < 6.0 else "ride"
	elif grab != "":
		kind = GRABS["" if grab == "std" else grab][1]
	model.update_pose(kind, crouch, lean * (-1.0 if fakie else 1.0), dt)
	visible = safe_t <= 0 or int(safe_t * 12) % 2 == 0

func _orient(_dt: float) -> void:
	var f := dir_vec(yaw)
	f = (f - up * f.dot(up)).normalized()
	var b := Basis(f.cross(up).normalized(), up, -f)
	if state in ["ground", "done"]:
		b = b * Basis(Vector3.BACK, -lean * 0.45 * clampf(speed() / 14.0, 0, 1))
	var side := 0.0
	if state == "ground" and in_y < -0.5 or state == "done":
		side = 1.1
	if state == "rail" and grind_kind == "side":
		side = PI / 2
	b = b * Basis(Vector3.UP, -spin) * Basis(Vector3.RIGHT, flip)
	if fakie:
		b = b * Basis(Vector3.UP, PI)
	if state == "rail" and grind_kind in ["up", "down"]:
		b = b * Basis(Vector3.RIGHT, -0.22 if grind_kind == "up" else 0.22)
	if side != 0.0:
		b = b * Basis(Vector3.UP, side)
	model.basis = b.orthonormalized()
	# Drehpunkt in Koerpermitte
	var piv := 0.75
	model.position = up * piv - model.basis.y * piv
