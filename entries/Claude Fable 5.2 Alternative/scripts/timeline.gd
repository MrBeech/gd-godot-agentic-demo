extends RefCounted
## The whole choreography as data + pure functions of demo time.
## Nothing here keeps state, so any moment of the demo can be evaluated in
## isolation (seeking, act jumps, screenshots and headless tests come for free).

const DURATION := 84.0
const FADE_OUT_START := 79.0
const FADE_OUT_END := 82.6

enum Shape { CLOUD, GALAXY, OCEAN, ROSE, HOPF, LORENZ, STORM, BIRD, TEXT, CORE }

const ACTS: Array[Dictionary] = [
	{"name": "DUST", "t": 0.0},
	{"name": "TURN", "t": 8.0},
	{"name": "TIDE", "t": 16.0},
	{"name": "BLOOM", "t": 32.0},
	{"name": "STORM", "t": 48.0},
	{"name": "FLIGHT", "t": 56.0},
	{"name": "OUTRO", "t": 72.0},
]

## The fable, one line per verse: [in, out, text]
const CAPTIONS: Array = [
	[1.6, 6.8, "once, there was only dust."],
	[9.0, 14.2, "the dust learned to turn,"],
	[17.4, 22.6, "to fall, and to rise as tide."],
	[25.0, 30.2, "it raised itself a sun."],
	[33.4, 38.2, "it learned to bloom."],
	[40.6, 46.6, "it learned every shape there is."],
	[49.0, 54.2, "then the storm came, and it forgot them all."],
	[57.4, 62.4, "all but one."],
	[65.0, 70.4, "it remembered how to fly."],
]

## Morph cues: at `t` the swarm starts leaving the previous shape; `dur` later
## every mote has arrived.  exp = exposure, mirror = black-glass reflection.
const CUES: Array[Dictionary] = [
	{"t": -10.0, "shape": Shape.CORE, "dur": 1.0, "turb": 0.0, "burst": 0.0, "exp": 1.3, "mirror": 0.0, "floor": -1.5},
	{"t": 0.5, "shape": Shape.CLOUD, "dur": 6.0, "turb": 0.5, "burst": 0.6, "exp": 0.85, "mirror": 0.0, "floor": -1.5},
	{"t": 8.0, "shape": Shape.GALAXY, "dur": 4.6, "turb": 1.0, "burst": 0.0, "exp": 0.75, "mirror": 0.0, "floor": -1.5},
	{"t": 15.4, "shape": Shape.OCEAN, "dur": 3.4, "turb": 1.6, "burst": 0.0, "exp": 1.4, "mirror": 0.0, "floor": -1.5},
	{"t": 31.75, "shape": Shape.ROSE, "dur": 1.9, "turb": 1.2, "burst": 1.5, "exp": 0.7, "mirror": 1.0, "floor": -1.45},
	{"t": 39.7, "shape": Shape.HOPF, "dur": 1.7, "turb": 1.4, "burst": 0.5, "exp": 0.5, "mirror": 0.0, "floor": -1.45},
	{"t": 43.7, "shape": Shape.LORENZ, "dur": 1.7, "turb": 1.2, "burst": 0.5, "exp": 0.28, "mirror": 0.0, "floor": -1.1},
	{"t": 47.7, "shape": Shape.STORM, "dur": 2.8, "turb": 2.2, "burst": 1.0, "exp": 1.0, "mirror": 0.0, "floor": -1.1},
	{"t": 55.97, "shape": Shape.BIRD, "dur": 1.7, "turb": 1.0, "burst": 3.2, "exp": 0.31, "mirror": 0.0, "floor": -1.1},
	{"t": 71.7, "shape": Shape.TEXT, "dur": 3.2, "turb": 1.8, "burst": 0.6, "exp": 0.34, "mirror": 1.0, "floor": -1.05},
	{"t": 78.0, "shape": Shape.CLOUD, "dur": 4.5, "turb": 1.0, "burst": 2.5, "exp": 1.2, "mirror": 0.0, "floor": -1.05},
]

## Palettes: [t, blend seconds, base, tip, accent, backdrop a, backdrop b] (linear HDR)
const PALETTES: Array = [
	[-1.0, 0.1, Vector3(0.30, 0.50, 1.00), Vector3(0.85, 0.92, 1.00), Vector3(1.00, 0.80, 0.50), Vector3(0.010, 0.016, 0.040), Vector3(0.020, 0.020, 0.060)],
	[8.0, 4.0, Vector3(1.00, 0.55, 0.22), Vector3(0.28, 0.48, 1.00), Vector3(1.00, 0.90, 0.75), Vector3(0.016, 0.014, 0.045), Vector3(0.050, 0.020, 0.070)],
	[15.4, 3.5, Vector3(0.04, 0.28, 0.95), Vector3(0.20, 0.95, 0.85), Vector3(1.00, 0.50, 0.13), Vector3(0.006, 0.020, 0.050), Vector3(0.010, 0.050, 0.070)],
	[31.75, 1.6, Vector3(0.95, 0.05, 0.22), Vector3(1.00, 0.46, 0.16), Vector3(1.00, 0.85, 0.60), Vector3(0.045, 0.006, 0.022), Vector3(0.090, 0.020, 0.030)],
	[39.7, 1.6, Vector3(0.95, 0.10, 0.75), Vector3(0.10, 0.75, 1.00), Vector3(1.00, 1.00, 1.00), Vector3(0.030, 0.008, 0.050), Vector3(0.010, 0.040, 0.080)],
	[43.7, 1.6, Vector3(1.00, 0.30, 0.06), Vector3(1.00, 0.85, 0.30), Vector3(1.00, 1.00, 0.90), Vector3(0.045, 0.014, 0.008), Vector3(0.080, 0.035, 0.010)],
	[47.7, 2.5, Vector3(0.20, 0.26, 0.42), Vector3(0.55, 0.68, 0.95), Vector3(1.00, 1.00, 1.00), Vector3(0.012, 0.014, 0.022), Vector3(0.022, 0.026, 0.040)],
	[55.97, 1.0, Vector3(1.00, 0.34, 0.06), Vector3(1.00, 0.84, 0.38), Vector3(1.00, 1.00, 0.95), Vector3(0.050, 0.016, 0.006), Vector3(0.090, 0.045, 0.012)],
	[64.0, 3.0, Vector3(1.00, 0.55, 0.18), Vector3(0.75, 0.95, 1.00), Vector3(1.00, 1.00, 1.00), Vector3(0.020, 0.024, 0.050), Vector3(0.070, 0.040, 0.030)],
	[71.7, 3.0, Vector3(0.50, 0.70, 1.00), Vector3(1.00, 0.95, 0.85), Vector3(1.00, 0.85, 0.50), Vector3(0.010, 0.016, 0.040), Vector3(0.020, 0.020, 0.060)],
]

## Camera: sequences of orbit keys, cut between sequences.
## key = [t, yaw deg, pitch deg, distance, target, fov, aperture]
## yaw 0 looks down -Z from +Z.
const CAMERA: Array = [
	[
		[0.0, -125.0, 4.0, 2.0, Vector3(0, 0, 0), 50.0, 9.0],
		[4.0, -112.0, 8.0, 9.5, Vector3(0, 0, 0), 50.0, 12.0],
		[8.0, -95.0, 14.0, 14.5, Vector3(0, 0, 0), 50.0, 14.0],
		[12.0, -70.0, 36.0, 15.5, Vector3(0, 0, 0), 50.0, 12.0],
		[16.0, -42.0, 30.0, 15.0, Vector3(0, 0, 0), 50.0, 10.0],
		[20.0, -12.0, 9.0, 12.5, Vector3(0, -0.8, -3.0), 50.0, 12.0],
		[26.0, 3.0, 4.5, 11.5, Vector3(0, 0.2, -8.0), 44.0, 12.0],
		[32.0, 8.0, 3.0, 13.0, Vector3(0, 1.7, -11.0), 40.0, 10.0],
	],
	[
		[32.0, 20.0, 68.0, 9.5, Vector3(0, -0.4, 0), 46.0, 14.0],
		[36.0, 78.0, 50.0, 8.0, Vector3(0, -0.4, 0), 46.0, 16.0],
		[40.0, 135.0, 30.0, 7.0, Vector3(0, -0.3, 0), 46.0, 18.0],
		[42.0, 165.0, 22.0, 9.5, Vector3(0, 0, 0), 52.0, 14.0],
		[44.0, 200.0, 30.0, 10.5, Vector3(0, 0, 0), 52.0, 14.0],
		[46.0, 235.0, 14.0, 9.2, Vector3(0, 0, 0), 50.0, 16.0],
		[48.0, 265.0, 6.0, 9.5, Vector3(0, 0, 0), 50.0, 14.0],
		[50.5, 292.0, -8.0, 13.0, Vector3(0, 0.6, 0), 54.0, 10.0],
		[53.5, 332.0, -12.0, 11.0, Vector3(0, 0.4, 0), 54.0, 10.0],
		[55.6, 352.0, 2.0, 5.0, Vector3(0, 0, 0), 50.0, 12.0],
		[56.0, 360.0, 5.0, 3.4, Vector3(0, 0, 0), 50.0, 12.0],
		[58.0, 336.0, 15.0, 10.5, Vector3(0, 0.3, 0.6), 56.0, 12.0],
		[60.0, 312.0, 10.0, 11.5, Vector3(0, 0.3, 0.6), 56.0, 12.0],
	],
	[
		[60.0, 152.0, 4.0, 12.5, Vector3(0, 0.3, 0.4), 46.0, 16.0],
		[64.0, 126.0, 9.0, 9.2, Vector3(0, 0.3, 0.4), 46.0, 18.0],
	],
	[
		[64.0, 96.0, -7.0, 10.0, Vector3(0, 0.4, 0.8), 50.0, 16.0],
		[68.0, 66.0, -2.0, 11.5, Vector3(0, 0.4, 1.4), 50.0, 14.0],
	],
	[
		[68.0, 16.0, 36.0, 10.5, Vector3(0, 0.3, 1.0), 60.0, 12.0],
		[72.0, 2.0, 14.0, 13.5, Vector3(0, 0.2, 0.6), 54.0, 12.0],
		[76.0, -7.0, 3.0, 12.6, Vector3(0, 0, 0), 48.0, 14.0],
		[84.0, 0.0, 0.0, 10.8, Vector3(0, 0, 0), 46.0, 14.0],
	],
]


static func smooth(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)


static func act_index(t: float) -> int:
	var idx := 0
	for i in ACTS.size():
		if t >= float(ACTS[i]["t"]):
			idx = i
	return idx


static func cue_index(t: float) -> int:
	var idx := 0
	for i in CUES.size():
		if t >= float(CUES[i]["t"]):
			idx = i
	return idx


static func morph_at(t: float, i: int) -> float:
	var c: Dictionary = CUES[i]
	return clampf((t - float(c["t"])) / float(c["dur"]), 0.0, 1.0)


## Everything the swarm shader needs to know about "what shape, how far along".
static func swarm_state(t: float, dt: float) -> Dictionary:
	var i := cue_index(t)
	var cur: Dictionary = CUES[i]
	var prev: Dictionary = CUES[maxi(i - 1, 0)]
	var m := morph_at(t, i)
	var e := m * m * (3.0 - 2.0 * m)
	return {
		"shape_a": int(prev["shape"]),
		"shape_b": int(cur["shape"]),
		"morph": m,
		"morph_prev": morph_at(t - dt, i),
		"seed": float(i) * 0.37,
		"turb": float(cur["turb"]),
		"burst": float(cur["burst"]),
		"exposure": lerpf(float(prev["exp"]), float(cur["exp"]), e),
		"mirror": lerpf(float(prev["mirror"]), float(cur["mirror"]), e),
		"floor": lerpf(float(prev["floor"]), float(cur["floor"]), e),
	}


## Shape parameters that evolve inside a scene.
static func params(t: float) -> Dictionary:
	return {
		"p_sun": smooth(23.6, 30.6, t),
		"p_bloom": smooth(32.2, 39.0, t),
		"p_core": smooth(54.1, 55.85, t),
		# one wing beat per two beats, power stroke centred on the kick
		"p_flap": PI + TAU * (t - 56.0),
		"dust_shift": dust_shift(t),
	}


## Integral of the "wind" the far dust is carried by (closed form, so seekable).
static func dust_shift(t: float) -> Vector3:
	var z := 0.25 * t
	# the tide scrolls towards the camera
	z += 0.5 * clampf(t - 16.0, 0.0, 16.0)
	# flight: accelerate to cruising speed, hold, decelerate
	var a := clampf(t - 56.0, 0.0, 1.5)
	z += 13.0 * (a * a / 3.0)
	z += 13.0 * clampf(t - 57.5, 0.0, 14.0)
	var d := clampf(t - 71.5, 0.0, 2.0)
	z += 13.0 * (d - d * d / 4.0)
	return Vector3(0.1 * t, 0.05 * t, z)


static func palette(t: float) -> Array:
	var idx := 0
	for i in PALETTES.size():
		if t >= float(PALETTES[i][0]):
			idx = i
	var cur: Array = PALETTES[idx]
	if idx == 0:
		return [cur[2], cur[3], cur[4], cur[5], cur[6]]
	var prev: Array = PALETTES[idx - 1]
	var k := smooth(0.0, 1.0, (t - float(cur[0])) / float(cur[1]))
	var out := []
	for j in range(2, 7):
		out.append((prev[j] as Vector3).lerp(cur[j] as Vector3, k))
	return out


static func _hermite(p0: float, p1: float, m0: float, m1: float, u: float) -> float:
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * p0 + (u3 - 2.0 * u2 + u) * m0 + (-2.0 * u3 + 3.0 * u2) * p1 + (u3 - u2) * m1


static func _key_value(k: Array, ch: int) -> float:
	match ch:
		0: return float(k[1])
		1: return float(k[2])
		2: return float(k[3])
		3: return (k[4] as Vector3).x
		4: return (k[4] as Vector3).y
		5: return (k[4] as Vector3).z
		6: return float(k[5])
		_: return float(k[6])


## Camera as a pure function of time (Catmull-Rom through orbit keys).
static func camera(t: float) -> Dictionary:
	var seq: Array = CAMERA[0]
	for s in CAMERA:
		if t >= float(s[0][0]):
			seq = s
	var n := seq.size()
	var i := 0
	for j in n - 1:
		if t >= float(seq[j][0]):
			i = j
	var k0: Array = seq[i]
	var k1: Array = seq[mini(i + 1, n - 1)]
	var span := maxf(float(k1[0]) - float(k0[0]), 1e-4)
	var u := clampf((t - float(k0[0])) / span, 0.0, 1.0)
	var v := PackedFloat32Array()
	v.resize(8)
	for ch in 8:
		var p0 := _key_value(k0, ch)
		var p1 := _key_value(k1, ch)
		var m0 := 0.0
		var m1 := 0.0
		if i > 0:
			var km: Array = seq[i - 1]
			m0 = (p1 - _key_value(km, ch)) / (float(k1[0]) - float(km[0])) * span
		else:
			m0 = p1 - p0
		if i + 2 < n:
			var kp: Array = seq[i + 2]
			m1 = (_key_value(kp, ch) - p0) / (float(kp[0]) - float(k0[0])) * span
		else:
			m1 = p1 - p0
		v[ch] = _hermite(p0, p1, m0, m1, u)
	var yaw := deg_to_rad(v[0])
	var pitch := deg_to_rad(v[1])
	var target := Vector3(v[3], v[4], v[5])
	var dist := maxf(v[2], 0.5)
	var pos := target + dist * Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	return {"pos": pos, "target": target, "fov": v[6], "aperture": v[7], "focus": dist}


static func fade(t: float) -> float:
	return smooth(0.0, 1.2, t) * (1.0 - smooth(FADE_OUT_START, FADE_OUT_END, t))


static func caption(t: float) -> Dictionary:
	for c in CAPTIONS:
		if t >= float(c[0]) and t <= float(c[1]):
			var a := smooth(float(c[0]), float(c[0]) + 1.1, t) * (1.0 - smooth(float(c[1]) - 1.0, float(c[1]), t))
			return {"text": str(c[2]), "alpha": a, "u": (t - float(c[0])) / (float(c[1]) - float(c[0]))}
	return {"text": "", "alpha": 0.0, "u": 0.0}


## World-space anchor of the brightest thing on screen (for the light shafts).
static func light_anchor(t: float) -> Vector3:
	if t >= 15.4 and t < 32.0:
		return Vector3(0.0, -2.2 + 4.8 * smooth(23.6, 30.6, t), -11.0)
	if t >= 32.0 and t < 40.0:
		return Vector3(0.0, -0.5, 0.0)
	return Vector3.ZERO
