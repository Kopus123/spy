extends RefCounted
## The Menu button during a mission: the game stops, and you can restart the mission, go to the main menu, or go back.


static func add(root: Control, anchor_bottom: bool, at: Vector2) -> Button:
	var b := Button.new(); b.text = "Menu"; b.add_theme_font_size_override("font_size", 20); b.custom_minimum_size = Vector2(110, 48); root.add_child(b)
	if anchor_bottom: b.anchor_top = 1.0; b.anchor_bottom = 1.0   # (at.y counts up from the bottom edge)
	b.offset_left = at.x; b.offset_top = at.y; b.offset_right = at.x + 110; b.offset_bottom = at.y + 48
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.6); dim.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(dim)
	dim.process_mode = Node.PROCESS_MODE_ALWAYS; dim.visible = false   # (works while the game's stopped)
	var c := CenterContainer.new(); c.set_anchors_preset(Control.PRESET_FULL_RECT); dim.add_child(c)
	var pan := PanelContainer.new(); var st := StyleBoxFlat.new(); st.bg_color = Color(0.06, 0.07, 0.1, 0.98); st.set_corner_radius_all(16); st.set_content_margin_all(24)
	pan.add_theme_stylebox_override("panel", st); c.add_child(pan)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 14); pan.add_child(v)
	var t := Label.new(); t.text = "Paused"; t.add_theme_font_size_override("font_size", 34); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(t)
	for o in [["Back to the mission", "back"], ["Restart the mission", "restart"], ["Main menu", "menu"]]:
		var ob := Button.new(); ob.text = o[0]; ob.add_theme_font_size_override("font_size", 26); ob.custom_minimum_size = Vector2(380, 76); v.add_child(ob)
		ob.pressed.connect(_pick.bind(root, dim, o[1]))
	b.pressed.connect(func(): dim.visible = true; root.get_tree().paused = true)
	b.set_meta("pause", dim)
	return b


static func _pick(root: Control, dim: Control, what: String) -> void:
	var tree := root.get_tree()
	tree.paused = false; dim.visible = false
	match what:
		"restart": tree.change_scene_to_file("res://missions/gala/cover.tscn")   # from the car again (it picks a new deal)
		"menu": tree.change_scene_to_file("res://gui/menu.tscn")
