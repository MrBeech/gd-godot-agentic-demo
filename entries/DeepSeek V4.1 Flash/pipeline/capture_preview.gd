extends SceneTree

## Development helper: renders still frames of HANAMI // NOCTURNE at fixed
## timeline positions for visual inspection.
## Usage (windowed, GPU):
##   HANAMI_PREVIEW_DIR=/tmp/hanami_preview \
##     godot --path <project> -s "res://entries/DeepSeek V4.1 Flash/pipeline/capture_preview.gd"

const SCENE_PATH := "res://entries/DeepSeek V4.1 Flash/main.tscn"
const TIMES := [2.5, 8.0, 15.0, 21.0, 27.2, 33.0, 40.0, 45.0, 50.0, 54.0, 60.0, 67.0, 72.0]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out_dir := OS.get_environment("HANAMI_PREVIEW_DIR")
	if out_dir == "":
		out_dir = OS.get_user_data_dir().path_join("hanami_preview")
	DirAccess.make_dir_recursive_absolute(out_dir)

	var packed: PackedScene = load(SCENE_PATH)
	var demo: Node3D = packed.instantiate()
	root.add_child(demo)
	await process_frame
	await process_frame
	demo.set_process(false)
	for t in TIMES:
		demo.call("seek_to", float(t))
		await process_frame
		await process_frame
		await process_frame
		var image := root.get_texture().get_image()
		var target := out_dir.path_join("hanami_%05.1f.png" % float(t))
		var err := image.save_png(target)
		print("[capture] %s -> %d" % [target, err])
	demo.queue_free()
	await process_frame
	quit(0)
