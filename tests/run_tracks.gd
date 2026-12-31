extends SceneTree
## Faehrt jede Strecke mit einem einfachen Testfahrer ab und prueft, dass das Ziel erreicht wird.
## Einzelne Strecke: godot --headless --script res://tests/run_tracks.gd -- 2

const Tracks := preload("res://scripts/tracks.gd")
const Track := preload("res://scripts/track.gd")
const Rider := preload("res://scripts/rider.gd")

func _init() -> void:
	seed(1)
	var failed := false
	var only := -1
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		only = int(args[0])
	for i in Tracks.ALL.size():
		if only >= 0 and i != only:
			continue
		var t0 := Time.get_ticks_msec()
		var track := Track.new()
		track.build(Tracks.ALL[i])
		var build_ms := Time.get_ticks_msec() - t0
		var r := Rider.new()
		r.model = null
		r.setup(track)
		r.model._ready()
		r.start()
		var t := 0.0
		var airs := 0
		var top := 0.0
		var rails := 0
		var held := 0.0
		var last := "ground"
		var tricks := {}
		r.trick_text.connect(func(x): tricks[x] = tricks.get(x, 0) + 1)
		while t < 240.0 and -r.position.z < track.length:
			var s: float = -r.position.z
			var look: float = 14.0 + r.speed() * 0.4
			var aim: float = track.center(s + look)
			for f in track.rails:
				if f.s0 > s and f.s0 < s + 45:
					aim = track.center(f.s0) + f.d
					look = maxf(f.s0 - s, 6.0)
					break
			r.in_grind = true
			r.in_x = 0.0
			r.in_y = 0.0
			r.in_grab = false
			if r.state == "ground":
				var want := atan2(aim - r.position.x, look)
				r.in_x = clampf((want - r.yaw) * 4.0, -1, 1)
				held += 1.0 / 60
				r.in_jump = held > 0.4
				var near_rail: bool = track.rails.any(func(q): return q.s0 > s and q.s0 - s < r.speed() * 0.35)
				if held > 1.6 or (near_rail and held > 0.4):
					held = 0.0
					r.in_jump = false
					r.release_jump()
			elif r.state == "air":
				var clear: float = r.position.y - track.height(r.position.x, r.position.z)
				if clear > 2.5 and airs % 4 == 0 and r.flip_goal == 0.0:
					r.press_flip()
				if clear > 2.0 and r.air_t < 0.9:
					r.in_x = 1.0
				elif clear > 2.0:
					r.in_grab = true
			elif r.state == "rail":
				r.in_x = clampf(-r.balance * 3.0, -1, 1)
			r.step(1.0 / 60)
			if not r.position.is_finite():
				break
			if r.state != last:
				if r.state == "air": airs += 1
				if r.state == "rail": rails += 1
				last = r.state
			top = maxf(top, r.speed())
			t += 1.0 / 60
		r.finish()
		var ok: bool = -r.position.z >= track.length and r.position.is_finite()
		failed = failed or not ok
		print("%s %s | %d m, %d Hm | Zeit %.1f s | max %d km/h | Airs %d (max %.1f s) | Rails %d/%d | Stuerze %d | Punkte %d | Build %d ms | %s" % ["OK  " if ok else "FAIL", track.data.name, track.length, -track.a_base[int(track.length) + 40], t, top * 3.6, airs, r.best_air, rails, track.rails.size(), r.bails, r.score, build_ms, tricks])
		r.free()
		track.free()
	quit(1 if failed else 0)
