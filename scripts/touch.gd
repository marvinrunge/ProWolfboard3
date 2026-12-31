extends Control
## Touch-Steuerung: schwebender Joystick (linke Haelfte) und grosse Tasten rechts, Multitouch-faehig.

signal pause_pressed

const R := 95.0
const CROSS := Vector2(-205, -200)   # Mitte des Tastenkreuzes
const BTN := {
	"jump": {"off": CROSS + Vector2(0, 112), "r": 70.0, "txt": "SPRUNG", "col": Color(0.2, 0.45, 0.95)},
	"flip": {"off": CROSS + Vector2(-122, 0), "r": 62.0, "txt": "TRICK", "col": Color(0.75, 0.3, 0.75)},
	"grab": {"off": CROSS + Vector2(122, 0), "r": 62.0, "txt": "GRAB", "col": Color(0.9, 0.25, 0.25)},
	"grind": {"off": CROSS + Vector2(0, -112), "r": 62.0, "txt": "GRIND", "col": Color(0.15, 0.65, 0.4)},
	"pause": {"off": Vector2(-62, 0), "r": 36.0, "txt": "II", "col": Color(0.03, 0.2, 0.62)},
}
var stick := Vector2.ZERO
var stick_id := -1
var origin := Vector2.ZERO
var held := {}     # Finger -> Taste

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visibility_changed.connect(func(): if not is_visible_in_tree(): release_all())

func pos_of(b: String) -> Vector2:
	return Vector2(size.x - 62, 140) if b == "pause" else size + BTN[b].off

func rest() -> Vector2:
	return Vector2(190, size.y - 170)

func release_all() -> void:
	stick = Vector2.ZERO
	stick_id = -1
	for id in held:
		Input.action_release(held[id])
	held.clear()

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if e.position.distance_to(pos_of("pause")) < 60:
				release_all()
				pause_pressed.emit()
				return
			if e.position.x < size.x * 0.5:
				if stick_id < 0:
					stick_id = e.index
					origin = e.position
			else:
				# Grosszuegig: die ganze rechte Haelfte reagiert, naechste Taste gewinnt
				var b := nearest(e.position)
				held[e.index] = b
				Input.action_press(b)
		else:
			if e.index == stick_id:
				stick_id = -1
				stick = Vector2.ZERO
			elif held.has(e.index):
				_let_go(e.index)
		queue_redraw()
	elif e is InputEventScreenDrag and e.index == stick_id:
		var v: Vector2 = e.position - origin
		if v.length() > R:
			origin = e.position - v.normalized() * R
			v = v.normalized() * R
		v /= R
		stick = v if v.length() > 0.16 else Vector2.ZERO
		queue_redraw()
	elif e is InputEventScreenDrag and held.has(e.index):
		# Daumen rutscht auf eine andere Taste, wie auf dem Pad
		var b := nearest(e.position)
		if b != held[e.index] and e.position.distance_to(pos_of(b)) < BTN[b].r * 0.8:
			_let_go(e.index)
			held[e.index] = b
			Input.action_press(b)
			queue_redraw()

func nearest(p: Vector2) -> String:
	var best := "jump"
	for b in ["flip", "grab", "grind"]:
		if p.distance_to(pos_of(b)) - BTN[b].r < p.distance_to(pos_of(best)) - BTN[best].r:
			best = b
	return best

func _let_go(id: int) -> void:
	var b: String = held[id]
	held.erase(id)
	if not b in held.values():
		Input.action_release(b)

func axis() -> Vector2:
	## Nur die dominante Richtung zaehlt voll, damit man nicht versehentlich bremst oder flippt
	var v := stick
	if absf(v.y) < absf(v.x) * 1.2:
		v.y = 0.0
	return Vector2(clampf(v.x * 1.25, -1, 1), -v.y)

func _draw() -> void:
	var c := origin if stick_id >= 0 else rest()
	var a := 0.55 if stick_id >= 0 else 0.35
	draw_circle(c, R, Color(1, 1, 1, 0.12))
	draw_arc(c, R, 0, TAU, 48, Color(1, 1, 1, a), 4, true)
	draw_circle(c + stick * R, 42, Color(1, 1, 1, a))
	var f := ThemeDB.fallback_font
	for b in BTN:
		var p := pos_of(b)
		var on: bool = b in held.values()
		draw_circle(p, BTN[b].r, Color(1.0, 0.55, 0.1, 0.75) if on else Color(BTN[b].col, 0.5))
		draw_arc(p, BTN[b].r, 0, TAU, 48, Color(1, 1, 1, 0.75), 4, true)
		draw_string(f, p + Vector2(-100, 9), BTN[b].txt, HORIZONTAL_ALIGNMENT_CENTER, 200, 25)

func _notification(w: int) -> void:
	if w == NOTIFICATION_RESIZED:
		queue_redraw()
