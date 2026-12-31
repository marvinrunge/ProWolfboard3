extends CanvasLayer
## Menue, HUD, Ergebnis und Touch-Steuerung (komplett per Code gebaut).

signal play(index: int)
signal retry
signal to_menu
signal resume
signal mute
signal pause_req
signal apk

const Tracks := preload("res://scripts/tracks.gd")
const Touch := preload("res://scripts/touch.gd")
const BLUE := Color(0.03, 0.2, 0.62)
const DARK := Color(0.02, 0.07, 0.2, 0.82)
const ORANGE := Color(1.0, 0.55, 0.1)

var menu: Control
var hud: Control
var result: Control
var pause: Control
var touch: Control
var rotate_hint: ColorRect
var touch_mode := DisplayServer.is_touchscreen_available()
var l_score: Label
var l_time: Label
var l_speed: Label
var l_section: Label
var l_combo: Label
var l_combo_pts: Label
var l_big: Label
var l_bones: Label
var moon_bar: ProgressBar
var prog_bar: ProgressBar
var bal_bg: ColorRect
var bal_mark: ColorRect
var res_title: Label
var res_body: Label
var cards: Array = []
var big_t := 0.0
var sec_t := 0.0

func _style(bg: Color, border := Color.TRANSPARENT, r := 12, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(r)
	s.set_content_margin_all(pad)
	if border.a > 0:
		s.border_color = border
		s.set_border_width_all(3)
	return s

func label(parent: Node, txt: String, size: int, col := Color.WHITE, outline := 6) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.01, 0.05, 0.18))
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func button(parent: Node, txt: String, cb: Callable, size := 24) -> Button:
	var b := Button.new()
	b.text = txt
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _style(BLUE, Color.TRANSPARENT))
	b.add_theme_stylebox_override("hover", _style(BLUE.lightened(0.15), Color.WHITE))
	b.add_theme_stylebox_override("focus", _style(Color(0, 0, 0, 0), ORANGE))
	b.add_theme_stylebox_override("pressed", _style(ORANGE))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _full(c: Control) -> Control:
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func at(c: Control, ax: float, ay: float, off: Rect2) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = off.position.x
	c.offset_top = off.position.y
	c.offset_right = off.end.x
	c.offset_bottom = off.end.y

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_hud()
	_build_touch()
	_build_menu()
	_build_result()
	_build_pause()

func _build_menu() -> void:
	menu = _full(Control.new())
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.06, 0.2, 0.5)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var t := label(menu, "PRO WOLFBOARD", 74, Color.WHITE, 18)
	at(t, 0, 0, Rect2(44, 16, 800, 90))
	var sub := label(menu, "Kalle Wolf: halb Werwolf, halb Maschine. Fünf Berge.", 22, ORANGE)
	at(sub, 0, 0, Rect2(48, 110, 800, 30))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	menu.add_child(box)
	at(box, 0, 0, Rect2(44, 156, 640, 480))
	for i in Tracks.ALL.size():
		var d: Dictionary = Tracks.ALL[i]
		var b := button(box, "", func(): play.emit(i), 20)
		b.custom_minimum_size = Vector2(640, 84)
		var n := label(b, d.name, 25)
		n.position = Vector2(18, 6)
		var p := label(b, d.info, 16, Color(0.8, 0.88, 1.0), 3)
		p.position = Vector2(18, 41)
		p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p.size = Vector2(470, 40)
		var st := label(b, "", 16, ORANGE, 3)
		st.position = Vector2(480, 10)
		st.size = Vector2(146, 64)
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cards.append([b, st])
	var help := label(menu, "PFEILE / WASD   Lenken · in der Luft Drehen (Q/E schneller)\nLEERTASTE / K   halten = ducken, loslassen = springen\nY / J   Trick: Flip (+ Richtung)      X / L   Grab (+ Richtung)\nC / I   Grinden am Rail (+ Richtung)\nR  Neustart     ESC  Pause     M  Ton     Gamepad geht auch", 16, Color(0.92, 0.96, 1.0), 5)
	if touch_mode:
		help.text = "LINKER DAUMEN   Lenken · in der Luft drehen\nSPRUNG   halten = ducken, loslassen = springen\nTRICK / GRAB   in der Luft, mit Richtung variieren\nGRIND   am Rail drücken, dann Balance halten"
		help.add_theme_font_size_override("font_size", 20)
	if OS.has_feature("web") and not OS.has_feature("web_ios") and not OS.has_feature("web_macos"):
		var ab := button(menu, "Android-App laden (APK)", func(): apk.emit(), 20)
		at(ab, 1, 0, Rect2(-330, 24, 306, 56))
	at(help, 1, 1, Rect2(-560, -160, 540, 140))
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func refresh_menu(save: Dictionary) -> void:
	for i in cards.size():
		var e: Dictionary = save.get(str(i), {})
		var m := int(e.get("medal", 0))
		cards[i][1].text = "%s\n%s\nKnochen %d/5" % [["Keine Medaille", "BRONZE", "SILBER", "GOLD"][m], fmt(int(e.get("score", 0))), int(e.get("bones", 0))] if not e.is_empty() else "NEU"

static func fmt(v: int) -> String:
	var s := str(v)
	var o := ""
	while s.length() > 3:
		o = "." + s.right(3) + o
		s = s.left(-3)
	return s + o

static func clock(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60), fmod(t, 60)]

func _build_hud() -> void:
	hud = _full(Control.new())
	l_score = label(hud, "0", 46, Color.WHITE, 12)
	at(l_score, 0, 0, Rect2(28, 12, 400, 60))
	moon_bar = _bar(hud, ORANGE)
	at(moon_bar, 0, 0, Rect2(30, 76, 230, 14))
	var ml := label(hud, "VOLLMOND", 13, Color(1, 0.9, 0.7), 4)
	at(ml, 0, 0, Rect2(30, 92, 200, 20))
	l_bones = label(hud, "Goldknochen 0/5", 19, Color(1, 0.85, 0.35))
	at(l_bones, 0, 0, Rect2(30, 114, 300, 30))
	l_time = label(hud, "0:00", 34, Color.WHITE, 10)
	at(l_time, 1, 0, Rect2(-330, 12, 300, 44))
	l_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l_speed = label(hud, "0 km/h", 26, Color(0.8, 0.9, 1))
	at(l_speed, 1, 0, Rect2(-330, 56, 300, 36))
	l_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prog_bar = _bar(hud, Color(0.45, 0.7, 1))
	at(prog_bar, 0.5, 0, Rect2(-190, 20, 380, 10))
	l_section = label(hud, "", 26, Color.WHITE, 8)
	at(l_section, 0.5, 0, Rect2(-300, 36, 600, 40))
	l_section.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_big = label(hud, "", 54, Color.WHITE, 16)
	at(l_big, 0.5, 0.25, Rect2(-600, -30, 1200, 80))
	l_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_combo_pts = label(hud, "", 38, ORANGE, 12)
	at(l_combo_pts, 0.5, 1, Rect2(-500, -118, 1000, 48))
	l_combo_pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_combo = label(hud, "", 23, Color.WHITE, 8)
	at(l_combo, 0.5, 1, Rect2(-400, -68, 800, 40))
	l_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_combo.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bal_bg = ColorRect.new()
	bal_bg.color = DARK
	hud.add_child(bal_bg)
	at(bal_bg, 0.5, 0.62, Rect2(-130, 0, 260, 16))
	bal_mark = ColorRect.new()
	bal_mark.color = ORANGE
	bal_mark.size = Vector2(12, 28)
	bal_bg.add_child(bal_mark)
	bal_bg.visible = false

func _bar(parent: Node, col: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = 1.0
	b.step = 0.001
	b.show_percentage = false
	b.add_theme_stylebox_override("background", _style(DARK, Color.TRANSPARENT, 6, 0))
	b.add_theme_stylebox_override("fill", _style(col, Color.TRANSPARENT, 6, 0))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b

func big(txt: String, col := Color.WHITE, dur := 1.3) -> void:
	l_big.text = txt
	l_big.add_theme_color_override("font_color", col)
	big_t = dur

func section(txt: String) -> void:
	l_section.text = txt
	sec_t = 3.0

func update_hud(r, t: float, track, bones: int, dt: float) -> void:
	l_score.text = fmt(r.score)
	l_time.text = clock(t)
	l_speed.text = "%d km/h" % int(r.speed() * 3.6)
	l_bones.text = "Goldknochen %d/5" % bones
	moon_bar.value = r.moon
	moon_bar.modulate = Color(1, 1, 1).lerp(Color(1.8, 1.8, 1.2), 0.5 + 0.5 * sin(t * 12)) if r.moon_on > 0 else Color.WHITE
	prog_bar.value = clampf(-r.position.z / track.length, 0, 1)
	big_t -= dt
	sec_t -= dt
	l_big.modulate.a = clampf(big_t * 3, 0, 1)
	l_section.modulate.a = clampf(sec_t * 2, 0, 1)
	if r.combo_mult > 0:
		l_combo_pts.text = "%s  x %d" % [fmt(r.combo_pts), r.combo_mult]
		l_combo.text = " + ".join(r.combo.slice(-4))
	else:
		l_combo_pts.text = ""
		l_combo.text = ""
	bal_bg.visible = r.state == "rail"
	bal_mark.position = Vector2(130 + r.balance * 120 - 6, -6)

func _panel(title: String) -> Array:
	var root := _full(Control.new())
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(Color(0.02, 0.08, 0.26, 0.93), Color.WHITE, 18, 26))
	root.add_child(p)
	at(p, 0.5, 0.5, Rect2(-290, -235, 580, 470))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var t := label(v, title, 42)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return [root, v, t]

func _build_result() -> void:
	var a := _panel("ZIEL!")
	result = a[0]
	res_title = a[2]
	res_body = label(a[1], "", 22, Color(0.92, 0.96, 1), 3)
	res_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button(a[1], "Nochmal", func(): retry.emit()).name = "first"
	button(a[1], "Streckenwahl", func(): to_menu.emit())
	result.visible = false

func _build_pause() -> void:
	var a := _panel("PAUSE")
	pause = a[0]
	button(a[1], "Weiter", func(): resume.emit()).name = "first"
	button(a[1], "Neustart", func(): retry.emit())
	button(a[1], "Ton an/aus", func(): mute.emit())
	button(a[1], "Streckenwahl", func(): to_menu.emit())
	pause.visible = false

func show_only(which: String) -> void:
	menu.visible = which == "menu"
	hud.visible = which != "menu"
	result.visible = which == "result"
	pause.visible = which == "pause"
	touch.visible = which == "hud" and touch_mode
	if which == "menu":
		cards[0][0].grab_focus()
	elif which in ["result", "pause"]:
		var root: Control = result if which == "result" else pause
		root.find_child("first", true, false).grab_focus()

func _build_touch() -> void:
	touch = Touch.new()
	add_child(touch)
	touch.pause_pressed.connect(func(): pause_req.emit())
	rotate_hint = ColorRect.new()
	rotate_hint.color = Color(0.02, 0.08, 0.26, 0.97)
	add_child(rotate_hint)
	rotate_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var l := label(rotate_hint, "Bitte Handy\nquer drehen", 110)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rotate_hint.visible = false

func _process(_dt: float) -> void:
	var sz := get_viewport().get_visible_rect().size
	var portrait: bool = touch_mode and sz.y > sz.x
	if portrait != rotate_hint.visible:
		rotate_hint.visible = portrait
		move_child(rotate_hint, -1)
		if portrait and touch.visible:
			pause_req.emit()
