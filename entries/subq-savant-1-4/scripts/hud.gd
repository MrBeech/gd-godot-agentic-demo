extends CanvasLayer

## PHONON BLOOM -- minimal HUD: title block, act card, timecode, progress bar
## and controls. Everything is styled from code, no external font assets.

const FONT_REGULAR := preload("res://entries/subq-savant-1-4/assets/fonts/OpenSans-Regular.ttf")
const FONT_SEMIBOLD := preload("res://entries/subq-savant-1-4/assets/fonts/OpenSans-Semibold.ttf")

const ACCENT := Color(0.30, 0.86, 1.0)
const WARM := Color(1.0, 0.72, 0.38)
const SOFT := Color(0.72, 0.80, 0.92, 0.85)

var root: Control
var title_label: Label
var subtitle_label: Label
var act_label: Label
var act_sub_label: Label
var time_label: Label
var help_label: Label
var progress: ProgressBar
var card_title: Label
var card_sub: Label

var _last_section := -1
var _card_t0 := 0.0


func _ready() -> void:
	layer = 20
	root = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	title_label = _make_label("PHONON BLOOM", 34, Color(0.95, 0.98, 1.0), FONT_SEMIBOLD)
	title_label.position = Vector2(44, 28)
	title_label.name = "Title"
	root.add_child(title_label)

	subtitle_label = _make_label("SubQ Savant 1.4  ·  60 s  ·  120 BPM  ·  procedural audiovisual study", 14, SOFT)
	subtitle_label.position = Vector2(46, 72)
	root.add_child(subtitle_label)

	var accent := ColorRect.new()
	accent.color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.8)
	accent.position = Vector2(46, 98)
	accent.size = Vector2(280, 2)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(accent)

	act_label = _make_label("", 21, ACCENT, FONT_SEMIBOLD)
	act_label.position = Vector2(46, 110)
	root.add_child(act_label)

	act_sub_label = _make_label("", 14, SOFT)
	act_sub_label.position = Vector2(46, 142)
	root.add_child(act_sub_label)

	# centered act card
	card_title = _make_label("", 48, Color(0.97, 0.99, 1.0), FONT_SEMIBOLD)
	card_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card_title.offset_top = -40
	card_title.offset_bottom = -40
	root.add_child(card_title)

	card_sub = _make_label("", 16, SOFT)
	card_sub.set_anchors_preset(Control.PRESET_FULL_RECT)
	card_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card_sub.offset_top = 34
	card_sub.offset_bottom = 34
	root.add_child(card_sub)

	time_label = _make_label("00:00 / 01:00", 15, SOFT)
	time_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	time_label.offset_left = -260
	time_label.offset_right = -44
	time_label.offset_top = -54
	time_label.offset_bottom = -32
	root.add_child(time_label)

	help_label = _make_label(
		"[1-4] Akt   [Space] Pause   [Left/Right] +/-5 s   [R] Neustart   [C] Free-Cam   [H] HUD   [ESC] Launcher",
		13, Color(0.62, 0.70, 0.82, 0.75))
	help_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	help_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	help_label.offset_left = 46
	help_label.offset_right = -420
	help_label.offset_top = -54
	help_label.offset_bottom = -32
	root.add_child(help_label)

	progress = ProgressBar.new()
	progress.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	progress.offset_left = 46
	progress.offset_right = -46
	progress.offset_top = -20
	progress.offset_bottom = -16
	progress.max_value = 100.0
	progress.show_percentage = false
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.18, 0.30, 0.45)
	bg.set_corner_radius_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.85)
	fill.set_corner_radius_all(2)
	progress.add_theme_stylebox_override("background", bg)
	progress.add_theme_stylebox_override("fill", fill)
	root.add_child(progress)


func _make_label(text: String, size: int, color: Color, font: Font = FONT_REGULAR) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _fmt(t: float) -> String:
	t = maxf(t, 0.0)
	return "%02d:%02d" % [int(t) / 60, int(t) % 60]


func apply(t: float, s: Dictionary, tl: RefCounted) -> void:
	var dur: float = tl.duration
	progress.value = clampf(t / maxf(dur, 0.001), 0.0, 1.0) * 100.0
	time_label.text = "%s / %s" % [_fmt(t), _fmt(dur)]

	var idx: int = tl.section_index(t)
	if idx != _last_section:
		_last_section = idx
		var sec: Dictionary = tl.section_at(t)
		act_label.text = str(sec.get("name", ""))
		act_sub_label.text = str(sec.get("sub", ""))
		card_title.text = str(sec.get("name", ""))
		card_sub.text = str(sec.get("sub", ""))
		_card_t0 = float(sec.get("t", 0.0))

	var lt := t - _card_t0
	var card_alpha := smoothstep(0.15, 0.7, lt) * (1.0 - smoothstep(3.2, 4.2, lt))
	card_title.modulate.a = card_alpha
	card_sub.modulate.a = card_alpha * 0.9

	var hud_alpha := float(s.get("hud_alpha", 1.0))
	root.modulate.a = hud_alpha
	act_label.modulate = Color(ACCENT.r, ACCENT.g, ACCENT.b, 1.0).lerp(WARM, clampf(float(s.get("act", 0)) / 3.0, 0.0, 1.0))
