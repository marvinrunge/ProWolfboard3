extends SceneTree
## Modell-Vorschau: xvfb-run godot --rendering-driver opengl3 --script res://tests/model.gd -- ausgabe.png
func _initialize() -> void:
	var w := Node3D.new(); root.add_child(w); root.size = Vector2i(1200, 500)
	var e := WorldEnvironment.new(); e.environment = Environment.new()
	e.environment.background_mode = Environment.BG_COLOR; e.environment.background_color = Color(0.6, 0.72, 0.88)
	e.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.environment.ambient_light_color = Color.WHITE; e.environment.ambient_light_energy = 0.5
	w.add_child(e)
	var s := DirectionalLight3D.new(); s.rotation_degrees = Vector3(-40, 30, 0); s.light_energy = 0.7; w.add_child(s)
	var x := -2.4
	for v in [["ride", 0.5], ["ride", 2.4], ["howl", -0.6], ["grind", -1.6]]:
		var m = load("res://scripts/rider_model.gd").new(); w.add_child(m)
		m.position.x = x; m.rotation.y = v[1]; x += 1.6
		await process_frame
		for i in 60: m.update_pose(v[0], 0.3, 0, 0.05)
	var c := Camera3D.new(); w.add_child(c); c.position = Vector3(0, 1.2, 4.2); c.fov = 34; c.look_at_from_position(c.position, Vector3(0, 0.8, 0))
	for i in 8: await process_frame
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0]); quit()
