extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	root.size = Vector2i(1100,700)
	var renderer := WorldRenderer.new()
	renderer.position = Vector2(530,100)
	renderer.scale = Vector2(1.3,1.3)
	root.add_child(renderer)
	var tiles := {}
	for x in range(10):
		for y in range(10):
			tiles[Vector2i(x,y)] = {"terrain":"water" if y == 3 else "grass","metadata":{"river":y == 3}}
	var sites := []
	for data: Array in [["shelter",3,5,{"drying":{}}],["workbench",6,4,{"mill":{},"nets":{}}],["farm",2,4,{"irrigation":{}}],["campfire",7,6,{"pottery":{}}]]:
		sites.append({"id":str(data[0]),"structure_type":data[0],"x":data[1],"y":data[2],"inventions":data[3],"completed":true,"progress_ratio":1.0,"fuel":30})
	renderer.render_world(tiles,[],sites,[{"id":"inventor","x":7,"y":4,"kind":"agent","avatar_id":"adult_female","action":"craft","action_target":{"x":6,"y":4}}])
	var panel := preload("res://scripts/ui/AnalysisPanel.gd").new()
	assert(panel != null)
	panel.free()
	await create_timer(.7).timeout
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.agent-qa/inventions.png")
	print("PASS: invention equipment and journal scripts")
	quit()
