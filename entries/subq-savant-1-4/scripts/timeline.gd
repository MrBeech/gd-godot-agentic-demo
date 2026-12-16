extends RefCounted

## Timeline sampler for PHONON BLOOM.
##
## Loads assets/audio/timeline.json (written by pipeline/compose_bloom.py):
## score events plus 60 fps band envelopes. All queries are pure functions of
## demo time, so seeking, act jumps and the headless test can evaluate any
## moment of the demo without playback state.

var duration := 60.0
var bpm := 120.0
var bar_sec := 2.0
var sections: Array = []

var kicks := PackedFloat32Array()
var snares := PackedFloat32Array()
var hats := PackedFloat32Array()
var impacts := PackedFloat32Array()
var bells := PackedFloat32Array()
var arp_times := PackedFloat32Array()
var lead_times := PackedFloat32Array()
var bass_times := PackedFloat32Array()

var rms := PackedFloat32Array()
var low := PackedFloat32Array()
var mid := PackedFloat32Array()
var high := PackedFloat32Array()


func load_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = parsed
	duration = float(d.get("duration", 60.0))
	bpm = float(d.get("bpm", 120.0))
	bar_sec = float(d.get("bar_sec", 2.0))
	sections = d.get("sections", [])

	var ev: Dictionary = d.get("events", {})
	kicks = _to_f32(ev.get("kicks", []))
	snares = _to_f32(ev.get("snares", []))
	hats = _to_f32(ev.get("hats", []))
	impacts = _to_f32(ev.get("impacts", []))
	bells = _events_to_f32(ev.get("bells", []))
	arp_times = _events_to_f32(ev.get("arp", []))
	lead_times = _events_to_f32(ev.get("lead", []))
	bass_times = _events_to_f32(ev.get("bass", []))

	var env: Dictionary = d.get("env", {})
	rms = _to_f32(env.get("rms", []))
	low = _to_f32(env.get("low", []))
	mid = _to_f32(env.get("mid", []))
	high = _to_f32(env.get("high", []))
	return rms.size() > 0


static func _to_f32(a: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(a.size())
	for i in a.size():
		out[i] = float(a[i])
	return out


static func _events_to_f32(a: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(a.size())
	for i in a.size():
		out[i] = float(a[i].get("t", 0.0))
	return out


## Linear interpolation into a 60 fps envelope array.
func env_at(env: PackedFloat32Array, t: float) -> float:
	if env.is_empty():
		return 0.0
	var x := clampf(t / maxf(duration, 0.001), 0.0, 1.0) * float(env.size() - 1)
	var i := int(x)
	var j := mini(i + 1, env.size() - 1)
	return lerpf(env[i], env[j], x - float(i))


## Decaying pulse of the most recent event in a sorted event list.
func pulse(times: PackedFloat32Array, t: float, decay := 5.0) -> float:
	var best := 0.0
	for k in times:
		if k > t:
			break
		var v := exp(-(t - k) * decay)
		if v > best:
			best = v
	return best


## Fraction of events in the trailing window, 0..1.
func density(times: PackedFloat32Array, t: float, window := 1.0) -> float:
	var count := 0
	for k in times:
		if k > t:
			break
		if t - k <= window:
			count += 1
	return clampf(float(count) / maxf(window * 8.0, 1.0), 0.0, 1.0)


func section_index(t: float) -> int:
	var idx := 0
	for i in sections.size():
		if t >= float(sections[i].get("t", 0.0)):
			idx = i
	return idx


func section_at(t: float) -> Dictionary:
	if sections.is_empty():
		return {}
	return sections[section_index(t)]


func bar_at(t: float) -> int:
	return int(t / maxf(bar_sec, 0.001))


func beat_at(t: float) -> float:
	var beat_sec := bar_sec / 4.0
	return fmod(t / maxf(beat_sec, 0.001), 4.0)
