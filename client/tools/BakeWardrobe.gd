extends SceneTree

const Art = preload("res://scripts/world/CitizenVisuals.gd")

func _initialize() -> void:
	var anchors := {}
	var images := {}
	for avatar in ["adult_female","adult_male"]:
		for action in Art.profile(avatar).actions:
			var texture := Art.texture(avatar,action)
			if not images.has(texture):
				images[texture] = texture.get_image()
			var sheet: Image = images[texture]
			for f in Art.action_frames(avatar,action):
				var rect := Rect2i(f[0],f[1],f[2],f[3])
				var frame := sheet.get_region(rect)
				var top := 0
				for y in range(rect.size.y):
					var count := 0
					for x in range(rect.size.x):
						if frame.get_pixel(x,y).a > .65:
							count += 1
					if count >= 6:
						top = y
						break
				var unit := 48.0 / Art.scale_for(avatar,action)
				var head := middle(frame,top+int(unit*.056))
				var waist := middle(frame,top+int(unit*.39))
				if action in ["build","gather"]:
					waist = head - unit*.18
				elif action.begins_with("carry"):
					waist = head - unit*.085
				var key := texture.resource_path.get_file()+":%d:%d" % [rect.position.x,rect.position.y]
				anchors[key] = [head,top,waist,roundi(unit),action.ends_with("_back"),action in ["build","gather","sleep"],action.begins_with("carry")]
	var out := FileAccess.open("res://config/wardrobe.json",FileAccess.WRITE)
	out.store_string(JSON.stringify(anchors,"\t"))
	out.close()
	print("Baked ",anchors.size()," wardrobe frames")
	quit()

func middle(frame: Image,y: int) -> float:
	var xs := []
	for x in range(frame.get_width()):
		if frame.get_pixel(x,mini(y,frame.get_height()-1)).a > .65:
			xs.append(x)
	assert(not xs.is_empty())
	return xs[xs.size()/2]
