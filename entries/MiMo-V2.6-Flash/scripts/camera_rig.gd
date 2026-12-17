# SIGNALKATHEDRALE - Kamera: Catmull-Rom-Flugbahn, Beat-Shake und
# freie Forscher-Kamera.
extends Node3D

const ENTRY := "res://entries/MiMo-V2.6-Flash"

# [t, px, py, pz, tx, ty, tz, fov, roll]
const KEYS := [
	[0.0, 0.0, 2.2, 80.0, 0.0, 10.0, 0.0, 52.0, 0.0],
	[7.619, 0.0, 3.6, 46.0, 0.0, 12.0, 0.0, 58.0, 0.02],
	[15.238, 26.0, 10.0, 40.0, 0.0, 14.0, 0.0, 62.0, -0.03],
	[22.857, 42.0, 21.0, 8.0, 0.0, 15.0, 0.0, 66.0, 0.04],
	[30.476, 24.0, 27.0, -32.0, 0.0, 15.0, 0.0, 70.0, 0.0],
	[34.5, -6.0, 19.0, -36.0, 0.0, 14.0, 0.0, 78.0, 0.09],
	[38.5, -36.0, 10.0, -8.0, 0.0, 13.0, 0.0, 85.0, -0.11],
	[42.5, -25.0, 6.5, 27.0, 0.0, 12.0, 0.0, 88.0, 0.12],
	[45.714, 7.0, 17.0, 38.0, 0.0, 14.0, 0.0, 78.0, -0.05],
	[50.0, 0.0, 36.0, 76.0, 0.0, 14.0, 0.0, 66.0, 0.0],
	[55.0, 0.0, 56.0, 138.0, 0.0, 12.0, 0.0, 58.0, 0.0],
	[57.6, 0.0, 32.0, 74.0, 0.0, 12.0, 0.0, 50.0, 0.0],
	[60.0, 0.0, 14.0, 27.0, 0.0, 11.0, 0.0, 44.0, 0.0],
]

var cam: Camera3D
var free_cam := false

var _free_pos := Vector3(0.0, 4.0, 60.0)
var _free_yaw := 0.0
var _free_pitch := 0.0
var _shake := 0.0
var _pending_fov := 60.0


var _inited := false


func _ready() -> void:
	setup()


func setup() -> void:
	if _inited:
		return
	_inited = true
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.near = 0.25
	cam.far = 1200.0
	cam.fov = 60.0
	add_child(cam)
	cam.current = true
	cam.transform = _path_transform(0.0)
	cam.fov = _pending_fov


func update(st: Dictionary, delta: float) -> void:
	var t := float(st.get("time", 0.0))
	var energy := float(st.get("energy", 0.0))
	var pulse := float(st.get("pulse", 0.0))
	var act := int(st.get("act", 0))

	if free_cam:
		_update_free(delta)
		return

	var xf := _path_transform(t)

	# Beat-Shake: im Drop (Akt III) deutlich starker Ausschlag
	var amp := 0.05 + energy * 0.15
	if act == 2:
		amp += 0.40
	amp += pulse * 0.20
	_shake = lerpf(_shake, amp, clampf(delta * 8.0, 0.0, 1.0))

	var s := t * 41.0
	xf.origin += Vector3(sin(s * 1.73), cos(s * 2.31), sin(s * 2.97)) * _shake
	var roll_shake := sin(s * 2.11) * _shake * 0.09
	var pitch_shake := cos(s * 1.47) * _shake * 0.06
	xf.basis = xf.basis * Basis(Vector3(0.0, 0.0, 1.0), roll_shake) \
			* Basis(Vector3.RIGHT, pitch_shake)
	xf.basis = xf.basis.orthonormalized()

	cam.transform = xf
	cam.fov = _pending_fov


func _path_transform(t: float) -> Transform3D:
	var n := KEYS.size()
	var i := 0
	while i < n - 2 and t > float(KEYS[i + 1][0]):
		i += 1
	var k0: Array = KEYS[maxi(i - 1, 0)]
	var k1: Array = KEYS[i]
	var k2: Array = KEYS[i + 1]
	var k3: Array = KEYS[mini(i + 2, n - 1)]

	var span := float(k2[0]) - float(k1[0])
	var u := 0.0
	if span > 0.0:
		u = clampf((t - float(k1[0])) / span, 0.0, 1.0)

	var p0 := Vector3(float(k0[1]), float(k0[2]), float(k0[3]))
	var p1 := Vector3(float(k1[1]), float(k1[2]), float(k1[3]))
	var p2 := Vector3(float(k2[1]), float(k2[2]), float(k2[3]))
	var p3 := Vector3(float(k3[1]), float(k3[2]), float(k3[3]))
	var g0 := Vector3(float(k0[4]), float(k0[5]), float(k0[6]))
	var g1 := Vector3(float(k1[4]), float(k1[5]), float(k1[6]))
	var g2 := Vector3(float(k2[4]), float(k2[5]), float(k2[6]))
	var g3 := Vector3(float(k3[4]), float(k3[5]), float(k3[6]))

	var pos := _cr(p0, p1, p2, p3, u)
	var goal := _cr(g0, g1, g2, g3, u)
	var su := u * u * (3.0 - 2.0 * u)
	_pending_fov = lerpf(float(k1[7]), float(k2[7]), su)
	var roll := lerpf(float(k1[8]), float(k2[8]), su)

	var xf := Transform3D()
	xf.origin = pos
	xf = xf.looking_at(goal, Vector3.UP)
	xf.basis = (xf.basis * Basis(Vector3(0.0, 0.0, 1.0), roll)).orthonormalized()
	return xf


func _cr(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u: float) -> Vector3:
	var u2 := u * u
	var u3 := u2 * u
	return 0.5 * ((2.0 * b) + (-a + c) * u
			+ (2.0 * a - 5.0 * b + 4.0 * c - d) * u2
			+ (-a + 3.0 * b - 3.0 * c + d) * u3)


# ---------------------------------------------------------------------------
# Freie Kamera
# ---------------------------------------------------------------------------
func set_free(on: bool) -> void:
	if on == free_cam:
		return
	free_cam = on
	if on:
		_free_pos = cam.global_position
		var e := cam.global_transform.basis.get_euler()
		_free_yaw = e.y
		_free_pitch = e.x
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func toggle_free() -> void:
	set_free(not free_cam)


func _update_free(delta: float) -> void:
	var speed := 26.0
	if Input.is_key_pressed(KEY_SHIFT):
		speed = 95.0
	var dir := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		dir += Vector3.FORWARD
	if Input.is_key_pressed(KEY_S):
		dir -= Vector3.FORWARD
	if Input.is_key_pressed(KEY_A):
		dir -= Vector3.RIGHT
	if Input.is_key_pressed(KEY_D):
		dir += Vector3.RIGHT
	if Input.is_key_pressed(KEY_E):
		dir += Vector3.UP
	if Input.is_key_pressed(KEY_Q):
		dir -= Vector3.UP

	var yaw_basis := Basis(Vector3.UP, _free_yaw)
	if dir.length_squared() > 0.0:
		_free_pos += (yaw_basis * dir).normalized() * speed * delta

	var xf := Transform3D()
	xf.origin = _free_pos
	xf.basis = (Basis(Vector3.UP, _free_yaw) * Basis(Vector3.RIGHT, _free_pitch)) \
			.orthonormalized()
	cam.transform = xf


func _input(event: InputEvent) -> void:
	if not free_cam:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_free_yaw -= mm.relative.x * 0.0025
		_free_pitch = clampf(_free_pitch - mm.relative.y * 0.0025,
				deg_to_rad(-85.0), deg_to_rad(85.0))
