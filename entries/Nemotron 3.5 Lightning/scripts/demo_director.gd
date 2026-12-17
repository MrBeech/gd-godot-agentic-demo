# demo_director.gd
# Controls the Neuron Lattice demo logic, act timing, and node visibility.
# Runs headlessly and via the editor.

extends Node3D

# Demo configuration
@export var demo_time := 0.0
@export var duration := 60.0
var start_time := 0.0

# Act state
var current_act := 0
var act_times := [0.0, 12.0, 24.0, 36.0, 48.0]

# Node references
var photon_swarm := null
var resonant_lattice := null
var canticle_knot := null
var supernova_bulb := null
var main_camera := null
var music_player := null
var world_env := null
var post_fx := null
var hud := null

# HUD state
var hud_visible := true

# Physics/procedural state
var lattice_count := 2304
var swarm_count := 6000

func _process(delta: float) -> void:
    _update_time(delta)
    _update_visibility()

func _update_time(delta: float) -> void:
    if not GET("paused") and demo_time < duration:
        demo_time += delta
        for i in range(act_times.size()):
            if demo_time >= act_times[i] - 0.5 and current_act != i:
                current_act = i

func _update_visibility() -> void:
    var visible_photonswarm := current_act == 0 or current_act == 4
    var visible_resonantlattice := current_act == 1
    var visible_canticleknot := current_act == 2
    var visible_supernovabulb := current_act == 3
    
    if photon_swarm != null:
        photon_swarm.visible = visible_photonswarm
    if resonant_lattice != null:
        resonant_lattice.visible = visible_resonantlattice
    if canticle_knot != null:
        canticle_knot.visible = visible_canticleknot
    if supernova_bulb != null:
        supernova_bulb.visible = visible_supernovabulb

func apply_time(t: float) -> void:
    demo_time = t
    for i in range(act_times.size()):
        if t >= act_times[i] - 0.5 and current_act != i:
            current_act = i
    _update_visibility()

func get_act_index() -> int:
    return current_act

func get_demo_time() -> float:
    return demo_time

func compute_state(t: float) -> Dictionary:
    return {"time": t, "act": current_act, "lattice_count": lattice_count, "swarm_count": swarm_count}

func camera_pose(offset: float, rot: float) -> Array:
    var pos = Vector3(0, 5, -10 + offset)
    var target = Vector3(0, 0, 0)
    return [pos, target]

func toggle_hud() -> void:
    hud_visible = not hud_visible
    if hud != null:
        hud.visible = hud_visible

func toggle_free_cam() -> void:
    free_cam_active = not free_cam_active
    if free_cam_active:
        print("Free camera activated")
    else:
        print("Free camera deactivated")

func seek(t: float) -> void:
    demo_time = t
    if demo_time > duration:
        demo_time = duration

func env_at(rms: PackedFloat32Array, t: float) -> float:
    var frame := int(t * 60.0) % rms.size()
    return rms[frame]

func _ready() -> void:
    world_env = get_node_or_null("WorldEnv")
    post_fx = get_node_or_null("PostFX")
    hud = get_node_or_null("HUD")
    main_camera = get_node_or_null("MainCamera")
    music_player = get_node_or_null("Music")
    _update_visibility()
    start_time = demo_time
    print("[demo_director] NeuronLattice demo ready, duration: %.1fs" % duration)
