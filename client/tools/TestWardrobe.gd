extends SceneTree

const Art = preload("res://scripts/world/CitizenVisuals.gd")
const Kit = preload("res://scripts/world/Wardrobe.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1260,460)
	var count := 0
	for row in range(2):
		var avatar := "adult_female" if row else "adult_male"
		var col := 0
		for action in Art.profile(avatar).actions:
			var sheet := Art.texture(avatar,action)
			var node := Sprite2D.new()
			root.add_child(node)
			node.texture = sheet
			node.region_enabled = true
			node.position = Vector2(70+col*140,120+row*220)
			node.scale = Vector2.ONE*Art.scale_for(avatar,action)*3.3
			for f in Art.action_frames(avatar,action):
				node.region_rect = Rect2(f[0],f[1],f[2],f[3])
				Kit.apply(node,sheet,node.region_rect,{"hair":"long" if row else "short","clothing":"dress" if row else "workwear","clothing_color":"#924b39" if row else "#355d6c"},"WINTER","builder","basket")
				if node.material == null:
					quit(1)
					return
				count += 1
			col += 1
	print("Validated ",count," frame bindings")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../.local-build/outfits.png")
	quit()
