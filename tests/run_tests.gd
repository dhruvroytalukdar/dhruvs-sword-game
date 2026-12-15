extends SceneTree
## Runs every automated test and exits with code 1 if any fail:
##
##   godot --headless --path . --script res://tests/run_tests.gd
##
## Each test file extends TestCase; every method starting with "test_" runs
## on a fresh pair of fighters.

## Loaded when the tests run (not preloaded), so the game's autoloads such
## as Router exist when the scripts compile.
const SUITES: Array[String] = [
	"res://tests/test_combat.gd",
	"res://tests/test_combos.gd",
	"res://tests/test_input.gd",
	"res://tests/test_visuals.gd",
	"res://tests/test_netcode.gd",
]


func _initialize() -> void:
	# Run inside a physics frame (nodes are in the tree, and move_and_slide
	# uses the 60 Hz physics delta like in the game).
	physics_frame.connect(_run_all, CONNECT_ONE_SHOT)


func _run_all() -> void:
	var failed := 0
	var passed := 0
	for suite_path in SUITES:
		var suite_script: Script = load(suite_path)
		for method in suite_script.get_script_method_list():
			var method_name: String = method.name
			if not method_name.begins_with("test_"):
				continue
			var case: TestCase = suite_script.new()
			case.setup(root)
			case.call(method_name)
			case.teardown()
			var suite_name := suite_script.resource_path.get_file().get_basename()
			if case.failures.is_empty():
				passed += 1
				print("  ok    %s.%s" % [suite_name, method_name])
			else:
				failed += 1
				print("  FAIL  %s.%s" % [suite_name, method_name])
				for failure in case.failures:
					print("          " + failure)
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
