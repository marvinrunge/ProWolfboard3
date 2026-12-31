extends Control
## Touch-Steuerung: schwebender Joystick (linke Haelfte) und grosse Tasten rechts, Multitouch-faehig.

signal pause_pressed

const R := 95.0
const BTN := {
	"jump": {"off": Vector2(-135, -135), "r": 92.0, "txt": "SPRUNG"},
	"grab": {"off": Vector2(-320, -105), "r": 72.0, "txt": "GRAB"},
	"pause": {"off": Vector2(-62, 0), "r": 36.0, "txt": "II"},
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
				var dj: float = e.position.distance_to(pos_of("jump")) - BTN.jump.r
				var dg: float = e.position.distance_to(pos_of("grab")) - BTN.grab.r
				var b := "jump" if dj <= dg else "grab"
				held[e.index] = b
				Input.action_press(b)
		else:
			if e.index == stick_id:
				stick_id = -1
				stick = Vector2.ZERO
			elif held.has(e.index):
				var b: String = held[e.index]
				held.erase(e.index)
				if not b in held.values():
					Input.action_release(b)
		queue_redraw()
	elif e is InputEventScreenDrag and e.index == stick_id:
		var v: Vector2 = e.position - origin
		if v.length() > R:
			origin = e.position - v.normalized() * R
			v = v.normalized() * R
		v /= R
		stick = v if v.length() > 0.16 else Vector2.ZERO
		queue_redraw()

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
		draw_circle(p, BTN[b].r, Color(1.0, 0.55, 0.1, 0.65) if on else Color(0.03, 0.2, 0.62, 0.45))
		draw_arc(p, BTN[b].r, 0, TAU, 48, Color(1, 1, 1, 0.75), 4, true)
		draw_string(f, p + Vector2(-100, 10), BTN[b].txt, HORIZONTAL_ALIGNMENT_CENTER, 200, 28)

func _notification(w: int) -> void:
	if w == NOTIFICATION_RESIZED:
		queue_redraw()
