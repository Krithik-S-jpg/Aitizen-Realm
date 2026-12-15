extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var renderer := WorldRenderer.new()
	root.add_child(renderer)
	var tiles := {}
	for x: int in range(12):
		for y: int in range(12):
			tiles[Vector2i(x,y)] = {"terrain":"mountain" if x<6 else "grass","metadata":{"terrace":2 if y<6 else 1}}
	renderer.render_world(tiles,[],[],[])
	var layer = renderer._dynamic_layer
	var ridges := 0
	for i: int in range(layer._static_depth_objects.size()):
		var item: Dictionary = layer._static_depth_objects[i]
		if item.kind == "mountain":
			ridges += 1
		if i>0:
			assert(not renderer._sort_ground_objects(item,layer._static_depth_objects[i-1]),"Cached scene must already be sorted")
	assert(ridges>0,"Ridges must participate in foreground depth ordering")
	assert(layer._mountain_profiles == renderer._mountain_profiles)
	var walker := {"kind":"entity","sort_y":0.0,"base":Vector2.ZERO,"data":{"id":"walker"}}
	var edges := 0
	for item in layer._static_depth_objects:
		if item.kind == "terrace":
			edges += 1
			assert(renderer._sort_ground_objects(item,walker))
			assert(not renderer._sort_ground_objects(walker,item))
	assert(edges > 0)
	for point in [Vector2i(2,3),Vector2i(3,2)]:
		tiles[point].metadata.terrace = 0
	for direction in [1,-1]:
		layer._entity_segment_starts["walker"] = Vector2(2,2) if direction==1 else Vector2(3,3)
		layer._entity_target_positions["walker"] = Vector2(3,3) if direction==1 else Vector2(2,2)
		assert(layer._walking_position("walker",Vector2(2.5,2.5)).is_equal_approx(layer.map_to_local(Vector2i(2,2)).lerp(layer.map_to_local(Vector2i(3,3)),.5)))
	print("PASS: mountains in depth layer and stationary draw order sorted")
	quit()
