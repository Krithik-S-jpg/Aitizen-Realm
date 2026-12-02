extends SceneTree
## Offline surface-exposure masks; no pixel scans during gameplay.
func _initialize() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config/cohesive_art.json"))
	for group: String in ["resources", "structures"]:
		var source := Image.load_from_file("res://assets/world/cohesive/"+group+".png")
		var mask := Image.create(source.get_width(), source.get_height(), false, Image.FORMAT_RGBA8)
		for key: String in catalog[group]:
			var r: Array = catalog[group][key]
			for x: int in range(int(r[0]), int(r[0]+r[2])):
				var exposed := 0
				for y: int in range(int(r[1]), int(r[1]+r[3]*.70)):
					var color := source.get_pixel(x,y)
					if color.a < .3:
						exposed = 0
						continue
					exposed += 1
					var edge := clampf(1.0-float(exposed)/maxf(4,r[3]*.045),0,1)
					var light := clampf((color.get_luminance()-.10)*2.0,0,.85)
					mask.set_pixel(x,y,Color(.90,.96,1,maxf(edge,light)*color.a))
		mask.save_png("res://assets/world/cohesive/"+group+"_snow.png")
	quit()
