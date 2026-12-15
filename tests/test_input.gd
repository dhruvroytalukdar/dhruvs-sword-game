extends TestCase
## Input plumbing and small helpers.


class OneShotSource:
	extends InputSource
	var samples := 0

	func _read(intent: FighterIntent) -> void:
		samples += 1
		intent.light = samples == 1


func test_presses_survive_until_taken() -> void:
	var source := OneShotSource.new()
	source.sample()
	source.sample()
	source.sample()
	check(source.take_intent().light, "press sampled during hit stop is kept")
	check(not source.take_intent().light, "and consumed once")


func test_dir_from_vector() -> void:
	check_eq(Combat.dir_from_vector(Vector2(0, -50), 10), Combat.Dir.TOP, "up")
	check_eq(Combat.dir_from_vector(Vector2(-50, 5), 10), Combat.Dir.LEFT, "left")
	check_eq(Combat.dir_from_vector(Vector2(50, -5), 10), Combat.Dir.RIGHT, "right")
	check_eq(Combat.dir_from_vector(Vector2(0, 50), 10), -1, "down is ignored")
	check_eq(Combat.dir_from_vector(Vector2(3, 0), 10), -1, "tiny movement is ignored")


func test_mirror() -> void:
	check_eq(Combat.mirror(Combat.Dir.LEFT), Combat.Dir.RIGHT, "left")
	check_eq(Combat.mirror(Combat.Dir.TOP), Combat.Dir.TOP, "top")


func test_combo_token_matching() -> void:
	check(ComboData.token_matches("L", "L@TOP"), "L matches any light")
	check(not ComboData.token_matches("H@TOP", "H@LEFT"), "direction must match")
	check(not ComboData.token_matches("L", "LUNGE"), "no partial words")


func test_training_dummy_blocks() -> void:
	place(2.0)
	var dummy := DummySource.new(b)
	dummy.mode = DummySource.Mode.BLOCK
	a.tick(press(&"light", Combat.Dir.LEFT), DT)
	dummy.sample()
	b.tick(dummy.take_intent(), DT)
	for i in 60:
		a.tick(FighterIntent.new(), DT)
		dummy.sample()
		b.tick(dummy.take_intent(), DT)
		if not strikes().is_empty():
			break
	check_eq(last_outcome(), Combat.Outcome.BLOCKED, "dummy blocks a light")
