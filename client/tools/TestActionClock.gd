extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var renderer := WorldRenderer.new()
	root.add_child(renderer)
	var citizen := {"id":"worker","kind":"agent","x":2,"y":2,"action":"build"}
	renderer.update_entities([citizen])
	var layer = renderer._dynamic_layer
	layer._visual_seconds = 3.0
	renderer.update_entities([citizen])
	assert(layer._action_clocks.worker.started == 0.0,"Repeated updates must not restart work")
	citizen.action = "gather"
	renderer.update_entities([citizen])
	assert(layer._action_clocks.worker.started == 3.0,"New action starts a fresh cycle")
	renderer.update_entities([])
	assert(not layer._action_clocks.has("worker"),"Removed citizens release their clocks")
	print("PASS: action continuity, transition, and cleanup")
	quit()
