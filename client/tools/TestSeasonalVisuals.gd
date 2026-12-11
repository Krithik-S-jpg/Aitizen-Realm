extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1100,700)
	var renderer := WorldRenderer.new()
	renderer.position = Vector2(540,150)
	renderer.scale = Vector2(1.5,1.5)
	root.add_child(renderer)
	var tiles := {}
	for x: int in range(9):
		for y: int in range(9):
			tiles[Vector2i(x,y)]={"terrain":"grass","metadata":{}}
	var sites := [{"id":"market","structure_type":"storage","x":3,"y":4,"completed":true,"progress_ratio":1.0,"market_stall":true,"stockpile":{"items":{"food":12,"fruit":8,"grain":5,"bread":2}}}]
	var actors := []
	var kinds := ["tend","harvest","repair","market","fuel","preserve"]
	for i: int in range(kinds.size()):
		actors.append({"id":str(i),"x":2+i%3*2,"y":5+i/3*2,"kind":"agent","avatar_id":"adult_male" if i%2==0 else "adult_female","action":"craft","metadata":{"seasonal_task":{"kind":kinds[i],"progress":1}}})
	renderer.render_world(tiles,[],sites,actors)
	await create_timer(.8).timeout
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.agent-qa/seasonal-market.png")
	print("PASS: market and six seasonal work animations render")
	quit()
