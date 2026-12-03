extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1000,700)
	var renderer := WorldRenderer.new()
	renderer.position = Vector2(500,100)
	root.add_child(renderer)
	var tiles := {}
	for x in range(10):
		for y in range(10):
			tiles[Vector2i(x,y)] = {"terrain":"grass","metadata":{}}
	var houses := [{"id":"home","x":4,"y":4,"structure_type":"shelter","completed":true,"progress_ratio":1.0}]
	var citizens := [{"id":"male","x":5,"y":5,"kind":"agent","avatar_id":"adult_male","action":"move","inventory":{"items":{"wood":4}},"sleep_home_position":[4,4],"indoors":false}, {"id":"female","x":7,"y":4,"kind":"agent","avatar_id":"adult_female","action":"move","inventory":{"items":{"wood":4}}}]
	renderer.render_world(tiles,[],houses,citizens)
	renderer.set_selected_tile(Vector2i(4,4))
	await create_timer(.2).timeout
	citizens[0].indoors = true
	citizens[1]["cargo_transfer"] = {"id":"new","boat_x":7,"boat_y":5,"direction":"load","amount":2}
	renderer.update_entities(citizens)
	assert(renderer._dynamic_layer._door_cues.has(Vector2i(4,4)))
	assert(renderer._dynamic_layer._cargo_cues.female.started >= 0)
	await create_timer(.3).timeout
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.agent-qa/interior-interactions.png")
	renderer.clear_selection()
	assert(renderer._dynamic_layer._selected_tile == renderer.NO_TILE)
	print("PASS: interior selection, door transition and cargo cue")
	quit()
