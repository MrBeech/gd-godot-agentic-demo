# SIGNALKATHEDRALE - HUD: Titel, Akt-Anzeige, Zeitbalken, Bedienhinweise
extends CanvasLayer

var panel: Control
var title_label: Label
var sub_label: Label
var act_label: Label
var time_label: Label
var controls_label: Label
var act_title: Label
var act_sub: Label
var bar_bg: ColorRect
var bar_fg: ColorRect
var energy_bg: ColorRect
var energy_fg: ColorRect

var _act_title_t := 99.0
var _last_act := -1


var _inited := false


func _ready() -> void:
	setup()


func setup() -> void:
	if _inited:
		return
	_inited = true
	layer = 10

	panel = Control.new()
	panel.name = "HUDRoot"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	title_label = _label(panel, "SIGNALKATHEDRALE", 30)
	title_label.position = Vector2(26.0, 16.0)
	title_label.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	title_label.add_theme_constant_override("outline_size", 6)
	title_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))

	sub_label = _label(panel, "MiMo-V2.6-Flash  ·  Godot 4.7 Forward+", 14)
	sub_label.position = Vector2(28.0, 54.0)
	sub_label.add_theme_color_override("font_color", Color(0.45, 0.75, 0.95, 0.9))

	act_label = _label(panel, "AKT I — SIGNAL", 20)
	act_label.anchor_left = 1.0
	act_label.anchor_right = 1.0
	act_label.offset_left = -420.0
	act_label.offset_right = -28.0
	act_label.offset_top = 20.0
	act_label.offset_bottom = 50.0
	act_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	act_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	act_label.add_theme_constant_override("outline_size", 5)
	act_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))

	time_label = _label(panel, "00.00 / 60.00", 16)
	time_label.anchor_left = 1.0
	time_label.anchor_right = 1.0
	time_label.offset_left = -420.0
	time_label.offset_right = -28.0
	time_label.offset_top = 52.0
	time_label.offset_bottom = 76.0
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time_label.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0, 0.95))

	controls_label = _label(panel,
			"[1/2/3/4] Akt   [Space] Pause   [C] Free-Cam   [H] HUD   [R] Neustart",
			15)
	controls_label.position = Vector2(26.0, -48.0)
	controls_label.anchor_top = 1.0
	controls_label.anchor_bottom = 1.0
	controls_label.offset_top = -48.0
	controls_label.offset_bottom = -22.0
	controls_label.add_theme_color_override("font_color",
			Color(0.75, 0.85, 0.95, 0.85))

	act_title = _label(panel, "", 64)
	act_title.anchor_left = 0.5
	act_title.anchor_right = 0.5
	act_title.anchor_top = 0.5
	act_title.anchor_bottom = 0.5
	act_title.offset_left = -500.0
	act_title.offset_right = 500.0
	act_title.offset_top = -150.0
	act_title.offset_bottom = -70.0
	act_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	act_title.add_theme_color_override("font_color", Color(1, 1, 1, 0))
	act_title.add_theme_constant_override("outline_size", 12)
	act_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))

	act_sub = _label(panel, "", 22)
	act_sub.anchor_left = 0.5
	act_sub.anchor_right = 0.5
	act_sub.anchor_top = 0.5
	act_sub.anchor_bottom = 0.5
	act_sub.offset_left = -500.0
	act_sub.offset_right = 500.0
	act_sub.offset_top = -62.0
	act_sub.offset_bottom = -30.0
	act_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	act_sub.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0, 0))

	bar_bg = _rect(panel, Color(0.02, 0.05, 0.10, 0.75))
	bar_bg.anchor_top = 1.0
	bar_bg.anchor_bottom = 1.0
	bar_bg.offset_top = -6.0
	bar_bg.offset_bottom = -2.0

	bar_fg = _rect(panel, Color(0.15, 0.85, 1.0, 0.95))
	bar_fg.anchor_top = 1.0
	bar_fg.anchor_bottom = 1.0
	bar_fg.anchor_right = 0.0
	bar_fg.offset_top = -6.0
	bar_fg.offset_bottom = -2.0

	energy_bg = _rect(panel, Color(0.02, 0.05, 0.10, 0.6))
	energy_bg.anchor_left = 1.0
	energy_bg.anchor_right = 1.0
	energy_bg.anchor_top = 1.0
	energy_bg.anchor_bottom = 1.0
	energy_bg.offset_left = -14.0
	energy_bg.offset_right = -8.0
	energy_bg.offset_top = -166.0
	energy_bg.offset_bottom = -16.0

	energy_fg = _rect(panel, Color(0.15, 0.85, 1.0, 0.95))
	energy_fg.anchor_left = 1.0
	energy_fg.anchor_right = 1.0
	energy_fg.anchor_top = 1.0
	energy_fg.anchor_bottom = 1.0
	energy_fg.offset_left = -14.0
	energy_fg.offset_right = -8.0
	energy_fg.offset_top = -16.0
	energy_fg.offset_bottom = -16.0


func _label(parent: Control, text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l


func _rect(parent: Control, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func set_visible_flag(on: bool) -> void:
	if panel != null:
		panel.visible = on


func is_shown() -> bool:
	return panel != null and panel.visible


func update(st: Dictionary) -> void:
	var act := int(st.get("act", 0))
	var act_name := str(st.get("act_name", ""))
	var energy := float(st.get("energy", 0.0))
	var progress := float(st.get("progress", 0.0))

	if act != _last_act:
		_last_act = act
		_act_title_t = 0.0
		act_label.text = "AKT %s — %s" % [_roman(act + 1), act_name]
		act_title.text = act_name
		act_sub.text = str(st.get("act_sub", ""))

	_act_title_t += float(st.get("delta", 0.0))
	var a := 0.0
	if _act_title_t < 3.0:
		a = clampf(_act_title_t / 0.45, 0.0, 1.0) * clampf((3.0 - _act_title_t) / 1.1, 0.0, 1.0)
	act_title.modulate.a = a
	act_sub.modulate.a = a * 0.9

	time_label.text = "%s / 60.00" % str(st.get("time_text", "00.00"))
	bar_fg.anchor_right = clampf(progress, 0.0, 1.0)
	energy_fg.offset_top = lerpf(-16.0, -166.0, clampf(energy, 0.0, 1.0))
	energy_fg.color = Color(0.15 + 0.85 * energy, 0.85 - 0.55 * energy,
			1.0 - 0.85 * energy, 0.95)


func _roman(n: int) -> String:
	match n:
		1: return "I"
		2: return "II"
		3: return "III"
		4: return "IV"
		5: return "V"
	return str(n)
