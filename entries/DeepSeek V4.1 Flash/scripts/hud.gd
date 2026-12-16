extends CanvasLayer

## Minimal cinematic HUD for HANAMI // NOCTURNE:
## title block, act readout, fading act title cards, progress bar with act
## ticks, control legend, pause / free-cam / end-of-demo overlays.

const ROMAN := ["I", "II", "III", "IV"]

var hud_root: Control
var title_label: Label
var subtitle_label: Label
var tagline_label: Label
var act_label: Label
var underline: ColorRect
var time_label: Label
var meta_label: Label
var title_card: Label
var title_card_sub: Label
var progress_fill: ColorRect
var progress_track: ColorRect
var controls_label: Label
var act_counter: Label
var pause_label: Label
var pause_sub: Label
var end_label: Label
var end_sub: Label
var free_cam_label: Label

var hud_visible := true
var _accent := Color(1.0, 0.62, 0.78)


func _ready() -> void:
	layer = 10
	_build()


func _build() -> void:
	hud_root = Control.new()
	hud_root.name = "HudRoot"
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud_root)

	# --- top-left title block ------------------------------------------------
	title_label = _make_label("HANAMI", 38, Color(1.0, 0.95, 0.96, 0.96), true)
	title_label.position = Vector2(54.0, 26.0)
	hud_root.add_child(title_label)

	subtitle_label = _make_label("// NOCTURNE", 17, _accent, true)
	subtitle_label.position = Vector2(57.0, 78.0)
	hud_root.add_child(subtitle_label)

	tagline_label = _make_label("a nocturne in four petals", 12, Color(0.80, 0.84, 0.95, 0.72))
	tagline_label.position = Vector2(58.0, 104.0)
	hud_root.add_child(tagline_label)

	act_label = _make_label("ACT 01 / 04   MOONRISE", 15, Color(0.93, 0.95, 1.0, 0.92), true)
	act_label.position = Vector2(58.0, 138.0)
	hud_root.add_child(act_label)

	underline = ColorRect.new()
	underline.position = Vector2(58.0, 163.0)
	underline.size = Vector2(206.0, 2.0)
	underline.color = _accent
	underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(underline)

	# --- top-right time readout ----------------------------------------------
	time_label = _make_label("00:00.0 / 01:15.0", 18, Color(0.94, 0.96, 1.0, 0.92), true)
	time_label.anchor_left = 1.0
	time_label.anchor_right = 1.0
	time_label.offset_left = -340.0
	time_label.offset_right = -54.0
	time_label.offset_top = 58.0
	time_label.offset_bottom = 88.0
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud_root.add_child(time_label)

	meta_label = _make_label("96 BPM  //  4 ACTS", 12, Color(0.74, 0.79, 0.92, 0.68))
	meta_label.anchor_left = 1.0
	meta_label.anchor_right = 1.0
	meta_label.offset_left = -340.0
	meta_label.offset_right = -54.0
	meta_label.offset_top = 92.0
	meta_label.offset_bottom = 112.0
	meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud_root.add_child(meta_label)

	# --- centered overlays ---------------------------------------------------
	title_card = _make_label("I. MOONRISE", 46, Color(1.0, 0.97, 0.98, 1.0), true)
	title_card.anchor_left = 0.0
	title_card.anchor_right = 1.0
	title_card.offset_top = 272.0
	title_card.offset_bottom = 344.0
	title_card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_root.add_child(title_card)

	title_card_sub = _make_label("the moon wakes over still water", 15, _accent, true)
	title_card_sub.anchor_left = 0.0
	title_card_sub.anchor_right = 1.0
	title_card_sub.offset_top = 348.0
	title_card_sub.offset_bottom = 378.0
	title_card_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_root.add_child(title_card_sub)

	pause_label = _make_label("PAUSED", 36, Color(1.0, 0.97, 0.98, 0.96), true)
	pause_label.anchor_left = 0.0
	pause_label.anchor_right = 1.0
	pause_label.offset_top = 312.0
	pause_label.offset_bottom = 366.0
	pause_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_label.visible = false
	hud_root.add_child(pause_label)

	pause_sub = _make_label("[SPACE] RESUME", 14, Color(0.92, 0.94, 1.0, 0.8), true)
	pause_sub.anchor_left = 0.0
	pause_sub.anchor_right = 1.0
	pause_sub.offset_top = 368.0
	pause_sub.offset_bottom = 392.0
	pause_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_sub.visible = false
	hud_root.add_child(pause_sub)

	end_label = _make_label("FIN", 42, Color(1.0, 0.96, 0.97, 0.95), true)
	end_label.anchor_left = 0.0
	end_label.anchor_right = 1.0
	end_label.offset_top = 292.0
	end_label.offset_bottom = 350.0
	end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_label.visible = false
	hud_root.add_child(end_label)

	end_sub = _make_label("[R] REPLAY", 14, Color(0.92, 0.94, 1.0, 0.8), true)
	end_sub.anchor_left = 0.0
	end_sub.anchor_right = 1.0
	end_sub.offset_top = 354.0
	end_sub.offset_bottom = 378.0
	end_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_sub.visible = false
	hud_root.add_child(end_sub)

	free_cam_label = _make_label("FREE CAM  //  WASD + QE  |  RMB LOOK  |  SHIFT BOOST", 13, Color(0.82, 0.95, 1.0, 0.9), true)
	free_cam_label.anchor_left = 0.0
	free_cam_label.anchor_right = 1.0
	free_cam_label.offset_top = 106.0
	free_cam_label.offset_bottom = 130.0
	free_cam_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	free_cam_label.visible = false
	hud_root.add_child(free_cam_label)

	# --- bottom progress bar -------------------------------------------------
	progress_track = ColorRect.new()
	progress_track.anchor_left = 0.0
	progress_track.anchor_right = 1.0
	progress_track.anchor_top = 1.0
	progress_track.anchor_bottom = 1.0
	progress_track.offset_left = 56.0
	progress_track.offset_right = -56.0
	progress_track.offset_top = -42.0
	progress_track.offset_bottom = -38.0
	progress_track.color = Color(0.78, 0.82, 0.96, 0.22)
	progress_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(progress_track)

	progress_fill = ColorRect.new()
	progress_fill.anchor_left = 0.0
	progress_fill.anchor_top = 0.0
	progress_fill.anchor_bottom = 0.0
	progress_fill.anchor_right = 0.0
	progress_fill.offset_left = 0.0
	progress_fill.offset_top = 0.0
	progress_fill.offset_bottom = 0.0
	progress_fill.offset_right = 0.0
	progress_fill.color = _accent
	progress_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_track.add_child(progress_fill)

	for p in [0.25, 0.5, 0.75]:
		var tick := ColorRect.new()
		tick.anchor_left = p
		tick.anchor_right = p
		tick.anchor_top = 0.0
		tick.anchor_bottom = 1.0
		tick.offset_left = -1.0
		tick.offset_right = 1.0
		tick.offset_top = -4.0
		tick.offset_bottom = 4.0
		tick.color = Color(0.92, 0.94, 1.0, 0.55)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		progress_track.add_child(tick)

	# --- bottom legend + act counter -----------------------------------------
	controls_label = _make_label(
		"[1-4] ACT   [SPACE] PAUSE   [C] FREE-CAM   [H] HUD   [R] RESTART   [<][>] SEEK   [ESC] LAUNCHER",
		12, Color(0.84, 0.88, 0.97, 0.76), true)
	controls_label.anchor_top = 1.0
	controls_label.anchor_bottom = 1.0
	controls_label.offset_left = 56.0
	controls_label.offset_top = -76.0
	controls_label.offset_right = 1000.0
	controls_label.offset_bottom = -54.0
	hud_root.add_child(controls_label)

	act_counter = _make_label("01 / 04", 13, Color(0.90, 0.93, 1.0, 0.82), true)
	act_counter.anchor_left = 1.0
	act_counter.anchor_right = 1.0
	act_counter.anchor_top = 1.0
	act_counter.anchor_bottom = 1.0
	act_counter.offset_left = -220.0
	act_counter.offset_right = -56.0
	act_counter.offset_top = -76.0
	act_counter.offset_bottom = -54.0
	act_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud_root.add_child(act_counter)


func _make_label(text: String, font_size: int, color: Color, shadow: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if shadow:
		label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.02, 0.55))
		label.add_theme_constant_override("shadow_offset_x", 1)
		label.add_theme_constant_override("shadow_offset_y", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func set_hud_visible(value: bool) -> void:
	hud_visible = value
	if hud_root:
		hud_root.visible = value


func toggle_hud() -> void:
	set_hud_visible(not hud_visible)


func update_state(time: float, duration: float, act_index: int, act_count: int,
		act_name: String, act_subtitle: String, act_elapsed: float,
		is_paused: bool, free_cam: bool, ended: bool, accent_color: Color) -> void:
	if not hud_root:
		return
	if accent_color != _accent:
		_accent = accent_color
		subtitle_label.add_theme_color_override("font_color", accent_color)
		title_card_sub.add_theme_color_override("font_color", accent_color)
		underline.color = accent_color
		progress_fill.color = accent_color

	act_label.text = "ACT %02d / %02d   %s" % [act_index + 1, act_count, act_name]
	time_label.text = "%s / %s" % [_format_time(time), _format_time(duration)]
	act_counter.text = "%02d / %02d" % [act_index + 1, act_count]

	var progress := 0.0
	if duration > 0.0:
		progress = clampf(time / duration, 0.0, 1.0)
	progress_fill.anchor_right = progress
	progress_fill.offset_right = 0.0

	# act title card: fade in, hold, fade out
	var card_alpha := 0.0
	if not ended and not is_paused:
		if act_elapsed < 0.6:
			card_alpha = smoothstep(0.0, 0.6, act_elapsed)
		elif act_elapsed < 3.1:
			card_alpha = 1.0
		else:
			card_alpha = 1.0 - smoothstep(3.1, 4.4, act_elapsed)
	title_card.text = "%s. %s" % [ROMAN[clampi(act_index, 0, ROMAN.size() - 1)], act_name]
	title_card_sub.text = act_subtitle
	title_card.modulate.a = card_alpha
	title_card_sub.modulate.a = card_alpha * 0.92

	pause_label.visible = is_paused and not ended
	pause_sub.visible = is_paused and not ended
	end_label.visible = ended
	end_sub.visible = ended
	free_cam_label.visible = free_cam


func _format_time(seconds: float) -> String:
	var clamped := maxf(seconds, 0.0)
	return "%02d:%04.1f" % [int(clamped / 60.0), fmod(clamped, 60.0)]
