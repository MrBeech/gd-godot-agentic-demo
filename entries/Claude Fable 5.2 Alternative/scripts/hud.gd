extends Control
## Captions (the fable itself), end titles and an optional technical HUD.

var caption: Label
var title_small: Label
var credit: Label
var hint: Label
var hud_panel: Control
var hud_text: Label
var bars: Array[ColorRect] = []
var hud_visible := false


func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Cormorant Garamond", "EB Garamond", "Iowan Old Style", "Palatino", "Palatino Linotype", "Georgia", "DejaVu Serif", "Times New Roman", "serif"])
	serif.font_italic = true
	var sans := SystemFont.new()
	sans.font_names = PackedStringArray(["Helvetica Neue", "Avenir Next", "Inter", "Segoe UI", "DejaVu Sans", "sans-serif"])
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["SF Mono", "Menlo", "JetBrains Mono", "DejaVu Sans Mono", "Consolas", "monospace"])

	caption = _label(serif, 30, Color(1.0, 0.97, 0.92))
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_top = -152.0
	caption.offset_bottom = -104.0
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_constant_override("outline_size", 6)
	caption.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))

	title_small = _label(sans, 14, Color(0.8, 0.86, 1.0))
	title_small.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	title_small.offset_top = -130.0
	title_small.offset_bottom = -106.0
	title_small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_small.text = "A   F A B L E   I N   2 6 2 , 1 4 4   P O I N T S   O F   L I G H T"

	credit = _label(sans, 12, Color(0.72, 0.78, 0.92))
	credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	credit.offset_top = -107.0
	credit.offset_bottom = -83.0
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credit.text = "C L A U D E   F A B L E   5 . 2      ·      E V E R Y   M O T E   I S   A   P U R E   F U N C T I O N   O F   T I M E"

	hint = _label(mono, 11, Color(0.7, 0.8, 1.0))
	hint.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hint.offset_left = 18.0
	hint.offset_top = 14.0
	hint.offset_right = 900.0
	hint.offset_bottom = 34.0
	hint.text = "[H] HUD   [Space] Pause   [1-7] Act   [←/→] ±4 s   [R] Restart   [C] Free-Cam"

	hud_panel = Control.new()
	hud_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_panel.visible = false
	add_child(hud_panel)
	hud_text = Label.new()
	hud_text.add_theme_font_override("font", mono)
	hud_text.add_theme_font_size_override("font_size", 12)
	hud_text.add_theme_color_override("font_color", Color(0.78, 0.88, 1.0, 0.92))
	hud_text.position = Vector2(18, 40)
	hud_panel.add_child(hud_text)
	var names := ["low", "mid", "high", "rms"]
	for i in names.size():
		var r := ColorRect.new()
		r.color = Color(0.45, 0.8, 1.0, 0.85)
		r.position = Vector2(18, 172 + i * 9)
		r.size = Vector2(4, 5)
		hud_panel.add_child(r)
		bars.append(r)


func _label(font: Font, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.modulate.a = 0.0
	add_child(l)
	return l


func toggle_hud() -> void:
	hud_visible = not hud_visible
	hud_panel.visible = hud_visible


func update_view(t: float, cap: Dictionary, info: Dictionary) -> void:
	caption.text = str(cap.get("text", ""))
	caption.modulate.a = float(cap.get("alpha", 0.0)) * 0.95
	# captions drift upwards a hair while they live
	caption.offset_top = -152.0 - 6.0 * float(cap.get("u", 0.0))
	caption.offset_bottom = caption.offset_top + 48.0
	title_small.modulate.a = 0.85 * smoothstep(75.2, 76.6, t) * (1.0 - smoothstep(77.6, 78.3, t))
	credit.modulate.a = 0.75 * smoothstep(76.0, 77.2, t) * (1.0 - smoothstep(77.6, 78.3, t))
	hint.modulate.a = 0.55 * (1.0 - smoothstep(4.5, 6.5, t)) * smoothstep(0.2, 1.0, t) * (0.0 if hud_visible else 1.0)
	if hud_visible:
		hud_text.text = "MOTE  //  Claude Fable 5.2\nt   %6.2f / %.0f s   %s\nact %d  %s\nbar %02d.%d   120 BPM\nfps %d   motes %d\nshape %s > %s   morph %.2f\nstate bytes: 0" % [
			t, float(info.get("duration", 84.0)), "PAUSED" if info.get("paused", false) else "",
			int(info.get("act", 0)) + 1, str(info.get("act_name", "")),
			int(info.get("bar", 1)), int(info.get("beat", 1)),
			int(info.get("fps", 0)), int(info.get("motes", 0)),
			str(info.get("shape_a", "")), str(info.get("shape_b", "")), float(info.get("morph", 0.0)),
		]
		var e: Array = info.get("env", [0.0, 0.0, 0.0, 0.0])
		for i in bars.size():
			bars[i].size.x = 4.0 + 150.0 * clampf(float(e[i]), 0.0, 1.3)
