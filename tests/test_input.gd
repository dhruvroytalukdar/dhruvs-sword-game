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


## Presses each controller input named on the controls card and checks that the
## fighter gets the action the card says it does.
func test_gamepad_matches_controls_card() -> void:
	var cases := [
		[_pad_axis(JOY_AXIS_LEFT_X, -1.0), "move", Vector2(-1, 0), "left stick left walks left"],
		[_pad_axis(JOY_AXIS_LEFT_Y, -1.0), "move", Vector2(0, 1), "left stick up walks forward"],
		[_pad_axis(JOY_AXIS_TRIGGER_LEFT, 1.0), "guard_held", true, "LT guards"],
		[_pad_button(JOY_BUTTON_RIGHT_SHOULDER), "light", true, "RB is a light attack"],
		[_pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0), "heavy", true, "RT is a heavy attack"],
		[_pad_button(JOY_BUTTON_LEFT_SHOULDER), "parry", true, "LB parries"],
		[_pad_button(JOY_BUTTON_X), "guard_break", true, "X guard breaks"],
		[_pad_button(JOY_BUTTON_A), "dodge", true, "A dodges"],
		[_pad_button(JOY_BUTTON_B), "feint", true, "B feints"],
		[_pad_axis(JOY_AXIS_RIGHT_X, -1.0), "guard_dir", Combat.Dir.LEFT, "right stick left guards left"],
		[_pad_axis(JOY_AXIS_RIGHT_Y, -1.0), "guard_dir", Combat.Dir.TOP, "right stick up guards top"],
		[_pad_axis(JOY_AXIS_RIGHT_X, 1.0), "guard_dir", Combat.Dir.RIGHT, "right stick right guards right"],
		[_pad_button(JOY_BUTTON_DPAD_LEFT), "guard_dir", Combat.Dir.LEFT, "D-pad left guards left"],
		[_pad_button(JOY_BUTTON_DPAD_UP), "guard_dir", Combat.Dir.TOP, "D-pad up guards top"],
	]
	# A real stick reports small values on the way out; start from centre so
	# no axis looks stuck.
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y,
			JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		Input.parse_input_event(_pad_axis(axis, 0.0))
	Input.flush_buffered_events()
	for case: Array in cases:
		var source := GamepadSource.new(0)
		var event: InputEvent = case[0]
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		source.sample()
		var intent := source.take_intent()
		check_eq(intent.get(case[1]), case[2], case[3])
		# Let go again before the next case (with a new event: Godot warns
		# about parsing one event twice in a frame).
		var release: InputEvent = event.duplicate()
		if release is InputEventJoypadButton:
			release.pressed = false
		else:
			release.axis_value = 0.0
		Input.parse_input_event(release)
		Input.flush_buffered_events()


func test_controller_labels_follow_the_pad_family() -> void:
	var xbox := Bindings.PadFamily.XBOX
	var ps := Bindings.PadFamily.PLAYSTATION
	var nintendo := Bindings.PadFamily.NINTENDO
	check_eq(Bindings.describe(&"dodge", Bindings.GAMEPAD, xbox), "A", "Xbox dodge")
	check_eq(Bindings.describe(&"dodge", Bindings.GAMEPAD, ps), "Cross", "PlayStation dodge")
	check_eq(Bindings.describe(&"guard_break", Bindings.GAMEPAD, ps), "Square", "PlayStation guard break")
	check_eq(Bindings.describe(&"feint", Bindings.GAMEPAD, ps), "Circle", "PlayStation feint")
	check_eq(Bindings.describe(&"light", Bindings.GAMEPAD, ps), "R1", "PlayStation light")
	check_eq(Bindings.describe(&"heavy", Bindings.GAMEPAD, ps), "R2", "PlayStation heavy")
	check_eq(Bindings.describe(&"guard", Bindings.GAMEPAD, ps), "L2", "PlayStation guard")
	check_eq(Bindings.describe(&"dodge", Bindings.GAMEPAD, nintendo), "B", "Nintendo dodge (bottom button)")
	check_eq(Bindings.describe(&"heavy", Bindings.GAMEPAD, nintendo), "ZR", "Nintendo heavy")
	check_eq(Bindings.describe(&"guard_left", Bindings.GAMEPAD, ps), "D-pad left", "D-pad is the same everywhere")
	check_eq(Bindings.describe(&"parry", Bindings.KEYBOARD), "Q", "keyboard is unaffected")


static func _pad_button(button: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = button
	ev.pressed = true
	return ev


static func _pad_axis(axis: JoyAxis, value: float, device := 0) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.device = device
	ev.axis = axis
	ev.axis_value = value
	return ev


## A device whose axis is pinned away from centre (a phantom "controller")
## must not walk the fighter, until that axis actually moves.
func test_stuck_axis_is_ignored_until_it_moves() -> void:
	var device := 3
	Input.parse_input_event(_pad_axis(JOY_AXIS_LEFT_Y, 1.0, device))
	Input.parse_input_event(_pad_axis(JOY_AXIS_TRIGGER_LEFT, 1.0, device))
	Input.flush_buffered_events()
	var source := GamepadSource.new(device)
	source.sample()
	var intent := source.take_intent()
	check_eq(intent.move, Vector2.ZERO, "pinned stick does not walk")
	check(not intent.guard_held, "pinned trigger does not guard")
	check(InputHub.is_axis_stuck(device, JOY_AXIS_LEFT_Y), "reported as stuck")
	# Once it really moves, it works.
	Input.parse_input_event(_pad_axis(JOY_AXIS_LEFT_Y, 0.0, device))
	Input.parse_input_event(_pad_axis(JOY_AXIS_LEFT_Y, -1.0, device))
	Input.flush_buffered_events()
	source.sample()
	check_eq(source.take_intent().move, Vector2(0, 1), "stick works after moving")
	Input.parse_input_event(_pad_axis(JOY_AXIS_LEFT_Y, 0.0, device))
	Input.parse_input_event(_pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.0, device))
	Input.flush_buffered_events()


func test_small_stick_drift_does_not_walk() -> void:
	var device := 4
	for value in [0.1, 0.24]:
		Input.parse_input_event(_pad_axis(JOY_AXIS_LEFT_Y, value, device))
		Input.flush_buffered_events()
		var source := GamepadSource.new(device)
		source.sample()
		check_eq(source.take_intent().move, Vector2.ZERO, "drift %.2f ignored" % value)
	Input.parse_input_event(_pad_axis(JOY_AXIS_LEFT_Y, 0.625, device))
	Input.flush_buffered_events()
	var pushed := GamepadSource.new(device)
	pushed.sample()
	check(is_equal_approx(pushed.take_intent().move.y, -0.5), "half push past the deadzone is half speed")
	Input.parse_input_event(_pad_axis(JOY_AXIS_LEFT_Y, 0.0, device))
	Input.flush_buffered_events()
