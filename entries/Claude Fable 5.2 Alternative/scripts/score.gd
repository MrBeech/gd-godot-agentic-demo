extends RefCounted
## The synthesised score as data: sample-exact events and 60 fps band envelopes.
## All queries are pure functions of time, so the demo can seek anywhere.

var bpm := 120.0
var bar_sec := 2.0
var duration := 84.0
var sections: Array = []
var kick_t := PackedFloat32Array()
var kick_g := PackedFloat32Array()
var snare_t := PackedFloat32Array()
var snare_g := PackedFloat32Array()
var hat_t := PackedFloat32Array()
var hat_g := PackedFloat32Array()
var impact_t := PackedFloat32Array()
var note_t := PackedFloat32Array()   # lead + bell, merged and sorted
var note_m := PackedFloat32Array()
var note_lead := PackedByteArray()
var env_fps := 60.0
var env := {}
var ok := false


func load_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		return false
	bpm = float(data.get("bpm", 120.0))
	bar_sec = float(data.get("bar_sec", 2.0))
	duration = float(data.get("duration", 84.0))
	sections = data.get("sections", [])
	var ev: Dictionary = data.get("events", {})
	for e in ev.get("kick", []):
		kick_t.append(e[0]); kick_g.append(e[1])
	for e in ev.get("snare", []):
		snare_t.append(e[0]); snare_g.append(e[1])
	for e in ev.get("hat", []):
		hat_t.append(e[0]); hat_g.append(e[1])
	for e in ev.get("impact", []):
		impact_t.append(e)
	var notes: Array = []
	for e in ev.get("lead", []):
		notes.append([float(e[0]), float(e[1]), 1])
	for e in ev.get("bell", []):
		notes.append([float(e[0]), float(e[1]), 0])
	notes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for n in notes:
		note_t.append(n[0]); note_m.append(n[1]); note_lead.append(n[2])
	env_fps = float(data.get("env_fps", 60.0))
	for k in data.get("env", {}).keys():
		env[k] = PackedFloat32Array(data["env"][k])
	ok = kick_t.size() > 0 and note_t.size() > 0
	return ok


## Index of the last event at or before t, or -1.
static func last_index(times: PackedFloat32Array, t: float) -> int:
	return times.bsearch(t, false) - 1


## Exponentially decaying pulse of the most recent event (two events deep, so
## fast rolls add up instead of resetting).
static func pulse(times: PackedFloat32Array, gains: PackedFloat32Array, t: float, decay: float) -> float:
	var i := last_index(times, t)
	var v := 0.0
	for k in 2:
		if i - k >= 0:
			v += gains[i - k] * exp(-(t - times[i - k]) * decay)
	return minf(v, 1.5)


static func age(times: PackedFloat32Array, t: float) -> float:
	var i := last_index(times, t)
	return 99.0 if i < 0 else t - times[i]


func envelope(band: String, t: float) -> float:
	var a: PackedFloat32Array = env.get(band, PackedFloat32Array())
	if a.is_empty():
		return 0.0
	var f := clampf(t * env_fps, 0.0, float(a.size() - 1))
	var i := int(f)
	var j := mini(i + 1, a.size() - 1)
	return lerpf(a[i], a[j], f - float(i))


func bar_beat(t: float) -> Vector2i:
	var beat := t / (bar_sec / 4.0)
	return Vector2i(int(beat / 4.0) + 1, int(beat) % 4 + 1)


## The four most recent notes as (age, pitch 0..1, strength, is_lead).
func recent_notes(t: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var i := last_index(note_t, t)
	for k in 4:
		if i - k >= 0:
			var m := clampf((note_m[i - k] - 64.0) / 28.0, 0.0, 1.0)
			out.append(Vector4(t - note_t[i - k], m, 1.0 if note_lead[i - k] == 1 else 0.8, float(note_lead[i - k])))
		else:
			out.append(Vector4(99.0, 0.0, 0.0, 0.0))
	return out
