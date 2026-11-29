extends SceneTree

func _initialize() -> void:
	var catalog := {}
	for avatar: String in ["adult_male", "adult_female"]:
		var path := "res://assets/pixel_art/citizens/%s_directional_v1.png" % avatar
		if not FileAccess.file_exists(path):
			continue
		var pixels := Image.load_from_file(path)
		var actions := {}
		var scales := {}
		var textures := {}
		var names := ["turn", "move_back", "carry", "carry_back"]
		for row: int in range(4):
			var frames: Array = []
			var height := 1
			for column: int in range(8):
				var left := roundi(column * pixels.get_width() / 8.0)
				var right := roundi((column+1) * pixels.get_width() / 8.0)
				var top := roundi(row * pixels.get_height() / 4.0)
				var bottom := roundi((row+1) * pixels.get_height() / 4.0)
				var bounds := pixels.get_region(Rect2i(left, top, right-left, bottom-top)).get_used_rect()
				assert(bounds.size.y > 0)
				height = maxi(height, bounds.size.y)
				frames.append([left, top+bounds.position.y, right-left, bounds.size.y, -(right-left)/2.0])
			actions[names[row]] = frames
			scales[names[row]] = 48.0/height
			textures[names[row]] = path
		catalog[avatar] = {"actions":actions,"action_scales":scales,"action_textures":textures}
	FileAccess.open("res://config/citizen_directional_actions.json",FileAccess.WRITE).store_string(JSON.stringify(catalog,"\t"))
	quit()
