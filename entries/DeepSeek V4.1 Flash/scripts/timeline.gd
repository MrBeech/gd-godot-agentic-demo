extends RefCounted

## Loads the sample-accurate audio timeline (assets/audio/timeline.json)
## produced by pipeline/compose_hanami.py and exposes envelope / event queries.

var duration := 75.0
var bpm := 96.0
var beat := 0.625
var fps := 60.0
var act_length := 18.75
var acts: Array[Dictionary] = []

var rms := PackedFloat32Array()
var low := PackedFloat32Array()
var mid := PackedFloat32Array()
var high := PackedFloat32Array()

var kicks := PackedFloat32Array()
var taikos := PackedFloat32Array()
var claps := PackedFloat32Array()
var impacts := PackedFloat32Array()
var bells := PackedFloat32Array()
var plucks := PackedFloat32Array()


func load_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return false
	var data: Dictionary = parsed
	duration = float(data.get("duration", 75.0))
	bpm = float(data.get("bpm", 96.0))
	beat = float(data.get("beat", 0.625))
	fps = float(data.get("fps", 60.0))
	act_length = float(data.get("act_length", 18.75))
	acts.clear()
	for act in data.get("acts", []):
		if act is Dictionary:
			acts.append(act)
	rms = _to_curve(data.get("rms", []))
	low = _to_curve(data.get("low", []))
	mid = _to_curve(data.get("mid", []))
	high = _to_curve(data.get("high", []))
	kicks = _to_curve(data.get("kicks", []))
	taikos = _to_curve(data.get("taikos", []))
	claps = _to_curve(data.get("claps", []))
	impacts = _to_curve(data.get("impacts", []))
	bells = _to_curve(data.get("bells", []))
	plucks = _to_curve(data.get("plucks", []))
	return rms.size() > 0


func _to_curve(source: Variant) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if source is Array:
		out.resize(source.size())
		for i in range(source.size()):
			out[i] = float(source[i])
	return out


func sample(curve: PackedFloat32Array, time: float) -> float:
	if curve.is_empty():
		return 0.0
	var f := clampf(time * fps, 0.0, float(curve.size() - 1))
	var i := int(floor(f))
	var j := mini(i + 1, curve.size() - 1)
	return lerpf(curve[i], curve[j], f - float(i))


func rms_at(time: float) -> float:
	return sample(rms, time)


func low_at(time: float) -> float:
	return sample(low, time)


func mid_at(time: float) -> float:
	return sample(mid, time)


func high_at(time: float) -> float:
	return sample(high, time)


## Exponential decay envelope of the most recent event at or before `time`.
func pulse(events: PackedFloat32Array, time: float, decay: float) -> float:
	var best := 0.0
	for event in events:
		if event > time + 0.0005:
			break
		var value := exp(-(time - event) * decay)
		if value > best:
			best = value
	return best


## Same as pulse() but ignores events older than `window` seconds.
func pulse_windowed(events: PackedFloat32Array, time: float, decay: float, window: float) -> float:
	var best := 0.0
	for event in events:
		if event > time + 0.0005:
			break
		if time - event > window:
			continue
		var value := exp(-(time - event) * decay)
		if value > best:
			best = value
	return best


func act_index(time: float) -> int:
	if acts.is_empty():
		return 0
	return clampi(int(floor(time / act_length)), 0, acts.size() - 1)


func act_time(time: float) -> float:
	return clampf(fmod(maxf(time, 0.0), act_length), 0.0, act_length)


func act_end(index: int) -> float:
	if index < 0 or index >= acts.size():
		return duration
	return float(acts[index].get("end", float(index + 1) * act_length))


func act_name(index: int) -> String:
	if index < 0 or index >= acts.size():
		return ""
	return str(acts[index].get("name", ""))
