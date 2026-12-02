extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1152,720)
	var renderer := WorldRenderer.new()
	renderer.position = Vector2(570,80)
	root.add_child(renderer)
	var tiles := {}
	var conditions := []
	for x in range(12):
		for y in range(12):
			tiles[Vector2i(x,y)] = {"terrain":"grass","metadata":{}}
			conditions.append([x,y,.85,.3])
	var trees := [{"id":"tree","x":4,"y":5,"type":"tree","growth":1.0,"variant":1}, {"id":"tree2","x":8,"y":3,"type":"tree","growth":1.0,"variant":0}]
	var houses := [{"id":"home","x":6,"y":6,"structure_type":"shelter","completed":true,"progress_ratio":1.0}]
	renderer.render_world(tiles,trees,houses,[{"id":"speaker","x":5,"y":5,"kind":"agent","avatar_id":"adult_male","action":"idle","metadata":{"speech":{"id":"test","text":"The river is rising. Let us head home."}}}])
	renderer.update_surface_conditions(conditions)
	renderer.configure_environment({"weather":"SNOW","weather_intensity":.9,"wind_speed":12,"wind_direction":80,"phase":"DAY"})
	var precipitation := WeatherOverlay.new()
	precipitation.renderer = renderer
	renderer.add_child(precipitation)
	precipitation.configure("SNOW",.9,12,80,Vector2(0,200),12,64,32)
	assert(is_equal_approx(renderer._surface_at(Vector2i(6,6)).x, .85))
	assert(is_equal_approx(renderer._dynamic_layer._surface_at(Vector2i(6,6)).x, .85))
	await create_timer(1).timeout
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.agent-qa/dialogue-overlay.png")
	renderer.update_surface_conditions([])
	assert(renderer._surface_at(Vector2i(6,6)) == Vector2.ZERO)
	assert(renderer._dynamic_layer._speech_cues.has("speaker"))
	print("PASS: dialogue overlay and weather regression")
	quit()
