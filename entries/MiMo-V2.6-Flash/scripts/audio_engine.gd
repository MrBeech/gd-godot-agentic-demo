# SIGNALKATHEDRALE - Audio- & Timeline-Engine (MiMo-V2.6-Flash)
#
# Traegt die Zeitbasierte Choreografie: Playback, Beat-Phasen, Energiekurven
# aus der Offline-FFT-Analyse und die Akt-Einteilung. Wird zentral von
# main.gd ueber update(delta) gesteuert (kein eigener _process).
extends Node

const ENTRY := "res://entries/MiMo-V2.6-Flash"

var player: AudioStreamPlayer
var timeline: Dictionary = {}
var analysis: Dictionary = {}
var duration := 60.0
var bpm := 126.0
var beat_sec := 0.476190476
var acts: Array = []

# Zustand
var time := 0.0
var paused := false
var wrapped := false
var energy := 0.0
var low := 0.0
var mid := 0.0
var high := 0.0
var beat_phase := 0.0
var beat_age := 10.0
var beat_index := 0
var pulse := 0.0
var act_index := 0
var act_local := 0.0
var act_frac := 0.0

var _clock := 0.0
var _last_pos := 0.0
var _last_beat := -1
var _has_audio_clock := false
var _audio_missing := false


var _inited := false


func _ready() -> void:
	setup()


func setup() -> void:
	if _inited:
		return
	_inited = true
	player = AudioStreamPlayer.new()
	player.name = "TrackPlayer"
	player.bus = "Master"
	add_child(player)
	_load_resources()
	duration = float(timeline.get("duration", 60.0))
	bpm = float(timeline.get("bpm", 126.0))
	beat_sec = float(timeline.get("beat_sec", 60.0 / bpm))
	acts = timeline.get("acts", [])
	_apply_stream()
	compute(0.0)


func _load_resources() -> void:
	var tl_path := ENTRY + "/assets/audio/timeline.json"
	var an_path := ENTRY + "/assets/analysis.json"
	var f := FileAccess.open(tl_path, FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		if typeof(parsed) == TYPE_DICTIONARY:
			timeline = parsed
	f = FileAccess.open(an_path, FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		if typeof(parsed) == TYPE_DICTIONARY:
			analysis = parsed


func _apply_stream() -> void:
	for ext in ["ogg", "mp3", "wav"]:
		var p: String = ENTRY + "/assets/audio/signal_kathedrale." + str(ext)
		if ResourceLoader.exists(p):
			var stream = load(p)
			if stream != null:
				if stream is AudioStreamMP3:
					stream.loop = true
				elif "loop" in stream:
					stream.loop = true
				player.stream = stream
				return
	push_warning("SIGNALKATHEDRALE: Audiospur nicht gefunden.")


func has_track() -> bool:
	return player != null and player.stream != null


# ---------------------------------------------------------------------------
# Zeit & Zustand
# ---------------------------------------------------------------------------
func play_from(t: float) -> void:
	time = clampf(t, 0.0, duration)
	_clock = time
	_last_pos = time
	_last_beat = -1
	# In headless-Laufen leakt der Dummy-Audiotreiber die Playback-Objekte
	# (Godot 4.7.2, unabhaengig von stop/free). Dort reicht die Simulations-Clock.
	if has_track() and not _is_headless():
		player.stop()
		player.play(time)
	pulse = 1.0
	compute(0.0)


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func restart() -> void:
	play_from(0.0)


func set_paused(value: bool) -> void:
	paused = value
	if has_track():
		player.stream_paused = value


func update(delta: float) -> void:
	wrapped = false
	if paused:
		compute(0.0)
		return

	var advanced := delta
	_clock += advanced

	# Audio-Clock nur nutzen, wenn er erkennbar mitschwingt (headless: Dummy).
	if has_track() and player.playing:
		var pos := player.get_playback_position()
		# pos == 0.0 deutet auf einen nicht gestarteten Dummy-Clock -> nicht als
		# Wrap werten, sonst springt die Zeit zurueck auf 0.
		if pos > 0.05:
			if pos + 1.0 < _last_pos:
				wrapped = true
				_clock = pos
			elif absf(pos - _clock) > 0.5:
				_clock = pos
			_last_pos = pos
	elif not has_track():
		_audio_missing = true

	if wrapped:
		time = _clock
		_last_beat = -1
	else:
		time = _clock

	if time >= duration:
		time = fmod(time, duration)
		_clock = time
		wrapped = true

	compute(advanced)


func compute(delta: float) -> void:
	# Analysekurven (25 Hz Offline-FFT)
	energy = _curve("energy", time)
	low = _curve("low", time)
	mid = _curve("mid", time)
	high = _curve("high", time)

	# Beat-Phasen
	if beat_sec > 0.0:
		var raw := time / beat_sec
		beat_index = int(floor(raw))
		beat_phase = raw - float(beat_index)
		beat_age = time - float(beat_index) * beat_sec
		if beat_index != _last_beat:
			_last_beat = beat_index
			pulse = 1.0
	if delta > 0.0:
		pulse = maxf(0.0, pulse - delta * 4.2)

	# Akt
	var idx := 0
	for i in acts.size():
		var a: Dictionary = acts[i]
		if time >= float(a.get("start", 0.0)) - 0.0001:
			idx = i
	act_index = idx
	if act_index < acts.size():
		var act: Dictionary = acts[act_index]
		var s := float(act.get("start", 0.0))
		var e := float(act.get("end", duration))
		act_local = time - s
		act_frac = clampf((time - s) / maxf(e - s, 0.001), 0.0, 1.0)
	else:
		act_local = 0.0
		act_frac = 0.0


func act_name(idx: int) -> String:
	if idx < 0 or idx >= acts.size():
		return ""
	return str(acts[idx].get("name", ""))


func act_start(idx: int) -> float:
	if idx < 0 or idx >= acts.size():
		return 0.0
	return float(acts[idx].get("start", 0.0))


func _curve(key: String, t: float) -> float:
	var arr: Array = analysis.get(key, [])
	if arr.is_empty():
		return 0.0
	var rate := float(analysis.get("rate", 25.0))
	var x := t * rate
	var i := int(floor(x))
	if i < 0:
		return float(arr[0])
	if i >= arr.size() - 1:
		return float(arr[arr.size() - 1])
	var frac := x - float(i)
	return lerpf(float(arr[i]), float(arr[i + 1]), frac)


# ---------------------------------------------------------------------------
# Hilfen fuer HUD & Test
# ---------------------------------------------------------------------------
func format_time(t: float) -> String:
	var s := int(floor(t))
	var ms := int(floor((t - float(s)) * 100.0))
	return "%02d.%02d" % [s, ms]


func progress() -> float:
	return clampf(time / maxf(duration, 0.001), 0.0, 1.0)
