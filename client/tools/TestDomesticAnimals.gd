extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	root.size=Vector2i(1100,700)
	var renderer := WorldRenderer.new()
	renderer.position=Vector2(550,120)
	renderer.scale=Vector2(1.6,1.6)
	root.add_child(renderer)
	var tiles := {}
	for x in range(9):
		for y in range(9):
			tiles[Vector2i(x,y)]={"terrain":"grass","metadata":{}}
	var animals := []
	var i := 0
	for species: String in ["dog","sheep","donkey","chicken"]:
		animals.append({"id":species,"kind":"animal","x":3+i,"y":5,"action":"idle","metadata":{"species":species,"owner_id":"owner","trust":80,"pack_load":12 if species=="donkey" else 0}})
		i+=1
	var homes := [{"id":"home","x":3,"y":3,"structure_type":"shelter","completed":true,"progress_ratio":1.0,"animal_habitat":{"capacity":4,"feed":5}}]
	renderer.render_world(tiles,[],homes,animals)
	var panel := preload("res://scripts/ui/AnalysisPanel.gd").new()
	panel.free()
	await create_timer(.5).timeout
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.agent-qa/domestication.png")
	print("PASS: domestic animals and habitat preview")
	quit()
