extends SceneTree

func _initialize() -> void:
	var visuals = load("res://scripts/world/CitizenVisuals.gd")
	for avatar: String in ["adult_male", "adult_female"]:
		for action: String in ["turn", "move_back", "carry", "carry_back"]:
			assert(visuals.has_native_action(avatar, action))
			var frames: Array = visuals.action_frames(avatar, action)
			assert(frames.size() == 8)
			var size: Vector2 = visuals.texture(avatar, action).get_size()
			for frame: Array in frames:
				assert(frame[0] >= 0 and frame[1] >= 0)
				assert(frame[0]+frame[2] <= size.x and frame[1]+frame[3] <= size.y)
				assert(frame[3] * visuals.scale_for(avatar, action) <= 49)
	var renderer = load("res://scripts/world/WorldRenderer.gd").new()
	renderer._record_visual_motion("test", Vector2(2,2), Vector2(3,3))
	assert(not renderer._entity_back.test)
	renderer._record_visual_motion("test", Vector2(3,3), Vector2(2,2))
	assert(renderer._entity_back.test and renderer._entity_turns.has("test"))
	renderer.free()
	print("PASS: directional frames, bounds, scale and turn transitions")
	quit()
