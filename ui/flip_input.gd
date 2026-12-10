class_name FlipInput
extends RefCounted
## Pinball mode input actions "flip_left" / "flip_right": A / D, the gamepad shoulder
## buttons (L1 / R1, e.g. a Retroid Pocket's) and triggers (L2 / R2). Kept apart from
## Race (which needs the autoloads) so the headless self test can check the bindings.


## Adds the actions, unless Project Settings > Input Map already has them (so they can be
## rebound there).
static func ensure_actions() -> void:
	for spec: Array in [["flip_left", KEY_A, JOY_BUTTON_LEFT_SHOULDER, JOY_AXIS_TRIGGER_LEFT],
			["flip_right", KEY_D, JOY_BUTTON_RIGHT_SHOULDER, JOY_AXIS_TRIGGER_RIGHT]]:
		var action := StringName(spec[0])
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.5)
		var key := InputEventKey.new()
		key.keycode = spec[1]
		InputMap.action_add_event(action, key)
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = spec[2]
		InputMap.action_add_event(action, button)
		var trigger := InputEventJoypadMotion.new()
		trigger.device = -1
		trigger.axis = spec[3]
		trigger.axis_value = 1.0
		InputMap.action_add_event(action, trigger)
