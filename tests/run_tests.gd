extends SceneTree
## Runs every automated test and exits with code 1 if any fail:
##
##   godot --headless --path . --script res://tests/run_tests.gd
##
## Each test file extends TestCase; every method starting with "test_" runs
## on a fresh pair of fighters.

const SUITES: Array[Script] = [
	preload("res://tests/test_combat.gd"),
	preload("res://tests/test_combos.gd"),
	preload("res://tests/test_input.gd"),
	preload("res://tests/test_visuals.gd"),
]


func _initialize() -> void:
	# Run inside a physics frame (nodes are in the tree, and move_and_slide
	# uses the 60 Hz physics delta like in the game).
	physics_frame.connect(_run_all, CONNECT_ONE_SHOT)


func _run_all() -> void:
	var failed := 0
	var passed := 0
	for suite_script in SUITES:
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
