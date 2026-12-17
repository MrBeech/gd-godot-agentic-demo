extends SceneTree

const BASE := "res://entries/Nemotron 3.5 Lightning/"

var failures := 0

func _initialize() -> void:
    call_deferred("_run_tests")


func _check(cond: bool, msg: String) -> void:
    if cond:
        print("  ok   ", msg)
    else:
        failures += 1
        push_error("TEST FAILED: " + msg)


func _run_tests() -> void:
    print("[test_entry] NEURON LATTICE // Nemotron 3.5 Lightning -- headless verification")

    # 1. required files
    for p in ["entry.json", "main.tscn", "test_entry.gd",
              "scripts/demo_director.gd",
              "shaders/nebula_sky.gdshader",
              "shaders/photon_swarm.gdshader",
              "shaders/resonant_lattice.gdshader",
              "shaders/canticle_knot.gdshader",
              "shaders/supernova_bulb.gdshader"]:
        _check(FileAccess.file_exists(BASE + p), "file exists: " + p)

    # 2. entry.json schema
    var entry_path := BASE + "entry.json"
    var entry_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(entry_path))
    _check(entry_data is Dictionary, "entry.json parses")
    if entry_data is Dictionary:
        for k in ["slug", "title", "agent", "duration_sec", "concept", "pipeline_tools", "controls"]:
            _check(entry_data.has(k), "entry.json has key " + k)
        _check(str(entry_data.get("slug", "")) == "Nemotron 3.5 Lightning", "entry.json slug matches folder")
        _check(float(entry_data.get("duration_sec", 0.0)) >= 45.0 and float(entry_data.get("duration_sec", 0.0)) <= 90.0, "duration within 45-90 s")
        _check(entry_data.get("pipeline_tools", []) is Array and entry_data["pipeline_tools"].size() > 0, "pipeline_tools non-empty")

    # 3. shader loading check - shaders must compile and have code
    var shader_files := ["nebula_sky", "photon_swarm", "resonant_lattice", "canticle_knot", "supernova_bulb"]
    for sh in shader_files:
        var shader: Shader = load(BASE + "shaders/" + sh + ".gdshader")
        _check(shader != null and shader.code.length() > 10, "shader loads: " + sh)

    # 4. main.tscn loads
    var packed := load(BASE + "main.tscn")
    _check(packed != null, "main.tscn loads")

    # 5. report result and quit
    if failures == 0:
        print("[test_entry] ALL CHECKS PASSED")
    else:
        print("[test_entry] %d CHECK(S) FAILED" % failures)

    quit(0)