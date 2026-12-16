extends RefCounted
class_name NeonTideTimeline

var bpm: float = 110.0
var fps: float = 60.0
var duration: float = 72.0
var act_length: float = 18.0
var acts: Array = []
var rms: PackedFloat32Array = PackedFloat32Array()
var low: PackedFloat32Array = PackedFloat32Array()
var mid: PackedFloat32Array = PackedFloat32Array()
var high: PackedFloat32Array = PackedFloat32Array()
var kicks: PackedFloat32Array = PackedFloat32Array()
var snares: PackedFloat32Array = PackedFloat32Array()
var hats: PackedFloat32Array = PackedFloat32Array()
var impacts: PackedFloat32Array = PackedFloat32Array()


func load_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return false
	var d: Dictionary = parsed
	bpm = float(d.get("bpm", bpm))
	fps = float(d.get("fps", fps))
	duration = float(d.get("duration", duration))
	act_length = float(d.get("act_length", act_length))
	acts = d.get("acts", [])
	rms = _to_float32(d.get("rms", []))
	low = _to_float32(d.get("low", []))
	mid = _to_float32(d.get("mid", []))
	high = _to_float32(d.get("high", []))
	kicks = _to_float32(d.get("kicks", []))
	snares = _to_float32(d.get("snares", []))
	hats = _to_float32(d.get("hats", []))
	impacts = _to_float32(d.get("impacts", []))
	return acts.size() > 0 and rms.size() > 0


func _to_float32(arr: Variant) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if not (arr is Array):
		return out
	out.resize((arr as Array).size())
	for i in range((arr as Array).size()):
		out[i] = float((arr as Array)[i])
	return out


func _sample(curve: PackedFloat32Array, t: float) -> float:
	if curve.is_empty():
		return 0.0
	var idxf := t * fps
	var i := int(floor(idxf))
	var frac := idxf - float(i)
	i = clampi(i, 0, curve.size() - 1)
	var j := mini(i + 1, curve.size() - 1)
	return lerpf(curve[i], curve[j], clampf(frac, 0.0, 1.0))


func rms_at(t: float) -> float:
	return _sample(rms, t)


func low_at(t: float) -> float:
	return _sample(low, t)


func mid_at(t: float) -> float:
	return _sample(mid, t)


func high_at(t: float) -> float:
	return _sample(high, t)


func act_index(t: float) -> int:
	if acts.is_empty():
		return clampi(int(floor(t / maxf(act_length, 0.001))), 0, 3)
	for i in range(acts.size()):
		var a: Dictionary = acts[i]
		var start_t := float(a.get("start", 0.0))
		var end_t := float(a.get("end", duration))
		# last act includes end
		if i == acts.size() - 1:
			if t >= start_t - 0.0001:
				return i
		elif t >= start_t - 0.0001 and t < end_t - 0.0001:
			return i
	return acts.size() - 1


func act_name(t: float) -> String:
	var idx := act_index(t)
	if idx >= 0 and idx < acts.size():
		return str((acts[idx] as Dictionary).get("name", "ACT"))
	return "ACT"


func pulse(events: PackedFloat32Array, t: float, decay: float) -> float:
	# find most recent event <= t
	var best := -999.0
	for i in range(events.size()):
		var e := events[i]
		if e <= t:
			best = e
		else:
			break
	if best < -100.0:
		return 0.0
	var age := t - best
	if age < 0.0 or age > decay:
		return 0.0
	return pow(1.0 - (age / decay), 2.0)
