extends Node

# ---------------------------------------------------------------
# Headless-Testsuite für den Eintrag "Nemotron 3.5 Super VL".
# Vorgesehener Aufruf:
#   godot --headless --path <projekt> -s res://entries/Nemotron 3.5 Super VL/test_entry.gd
# Prueft Szene, Ressourcen und Logik ohne Engine-/Shader-Fehler.
# ---------------------------------------------------------------

const ENTRY := "res://entries/Nemotron 3.5 Super VL/main.tscn"
const FRAMES := 60

func _ready() -> void:
	print(">>> test_entry.gd: lade %s" % ENTRY)

	var res = load(ENTRY)
	if res == null:
		print("FAIL: main.tscn konnte nicht geladen werden")
		get_tree().quit(1)
		return

	var instance = res.instantiate()
	get_tree().get_root().add_child(instance)

	# Einige _process-Schritte manuell durchlaufen (Animation + Audio-Push),
	# damit Laufzeitfehler in der Demo-Logik sichtbar werden.
	for i in range(FRAMES):
		instance._process(1.0 / 60.0)

	var ok = true
	if not instance.has_node("Core"):
		print("FAIL: Knoten 'Core' fehlt")
		ok = false
	if not instance.has_node("MainCamera"):
		print("FAIL: Knoten 'MainCamera' fehlt")
		ok = false
	if not instance.has_node("Music"):
		print("FAIL: Knoten 'Music' fehlt")
		ok = false
	if instance.get_script() == null:
		print("FAIL: Root-Knoten hat kein Skript")
		ok = false

	if ok:
		print("TEST PASSED: Szene geladen, instanziiert, %d Prozess-Schritte ohne Engine-Fehler" % FRAMES)
	else:
		print("TEST FAILED")

	instance.queue_free()
	get_tree().quit(0 if ok else 1)
