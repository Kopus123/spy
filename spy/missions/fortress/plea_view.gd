extends Control
## The plea at court: paper to plead on, in Korean (how much, and why), then what the King decided, in English too (a
## player who skips the Korean still knows). At the top of the screen, buttons in the top row, so the phone's keyboard
## never covers them. It only shows and passes on: court.gd hears the King, Plea (plea.gd) judges.

signal pleaded(text: String)                # you made your plea
signal leave                                # back to Suwon

const INK := Color(0.137, 0.09, 0.063)
var paper: PanelContainer
var dim: ColorRect
var ask_l: Label
var pen: TextEdit
var plead_b: Button
var leave_b: Button
var said_l: Label                           # what he decided, in English


func setup(button: Callable) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT); visible = false; z_index = 40; mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new(); th.default_font = load("res://fonts/GowunBatang-Regular.ttf"); theme = th   # (the site's paper look)
	dim = ColorRect.new(); dim.color = Color(0, 0, 0, 0.25); dim.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(dim)
	paper = PanelContainer.new(); var ps := StyleBoxTexture.new(); ps.texture = load("res://ui/tag.png")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: ps.set_texture_margin(side, 10)
	ps.content_margin_left = 26; ps.content_margin_right = 26; ps.content_margin_top = 18; ps.content_margin_bottom = 18
	paper.add_theme_stylebox_override("panel", ps); add_child(paper)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 10); paper.add_child(col)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 14); col.add_child(top)
	var title := _label(top, 24); title.text = "청원 · plead to the King"; title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plead_b = button.call(top, "아뢰기\nplead", 17, Vector2(120, 56)); plead_b.pressed.connect(_plead)
	leave_b = button.call(top, "물러나기\nleave", 17, Vector2(140, 56)); leave_b.pressed.connect(func(): leave.emit())
	ask_l = _label(col, 18); ask_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; ask_l.add_theme_color_override("font_color", Color(0.56, 0.16, 0.12))
	pen = TextEdit.new(); pen.custom_minimum_size.y = 130; pen.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY; pen.add_theme_font_size_override("font_size", 22); col.add_child(pen)
	var st := StyleBoxFlat.new(); st.bg_color = Color(0.99, 0.97, 0.9); st.border_color = Color(0.42, 0.29, 0.165); st.set_border_width_all(2); st.set_corner_radius_all(4); st.set_content_margin_all(10)
	for k in ["normal", "focus", "read_only"]: pen.add_theme_stylebox_override(k, st)
	pen.add_theme_color_override("font_color", INK); pen.add_theme_color_override("font_readonly_color", Color(INK, 0.6)); pen.add_theme_color_override("caret_color", INK)
	said_l = _label(col, 20); said_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; said_l.visible = false


func _label(parent: Node, size: int) -> Label:
	var l := Label.new(); l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", INK); parent.add_child(l)
	return l


func layout(r: Vector2) -> void:
	position = Vector2.ZERO; size = r; dim.size = r
	paper.custom_minimum_size.x = minf(1000.0, r.x - 60.0); paper.size.x = paper.custom_minimum_size.x
	paper.position = Vector2((r.x - paper.size.x) / 2.0, 16)


func open() -> void:
	visible = true; pen.text = ""; pen.editable = true; plead_b.visible = true; said_l.visible = false
	leave_b.text = "물러나기\nleave"
	ask_l.text = "Plead in Korean: how much you need (a sum with 냥), and why."
	pen.grab_focus()


func _plead() -> void:
	var text := pen.text.strip_edges()
	if text == "": ask_l.text = "Say something first: how much, and why."; return
	pen.release_focus(); pen.editable = false; plead_b.visible = false
	pleaded.emit(text)


func decided(english: String) -> void:   # what he decided; now you can only go
	said_l.text = english; said_l.visible = true
	ask_l.text = ""
	leave_b.text = "수원으로\nback to Suwon"
