extends RefCounted

const OPTIONS = {
	"hair":["short","cropped","tied","long","bald"],
	"clothing":["tunic","workwear","dress"],
	"skin":["medium","fair","light","tan","brown","deep"],
	"face":["oval","round","angular"],
	"eyes":["brown","hazel","green","blue","grey"],
	"facial_hair":["none","stubble","beard"],
	"footwear":["boots","shoes","sandals"]
}
const COLORS = {"hair_color":"#493629","clothing_color":"#526d61"}

static var frames: Dictionary = {}
const TRIM = {"forager":"78934f","woodcutter":"9a6036","miner":"647481","builder":"c49954","crafter":"963f39","explorer":"386d71"}

static func apply(target: CanvasItem, texture: Texture2D, region: Rect2, look: Variant, season := "", role := "", gear := "") -> void:
	if not look is Dictionary or look.is_empty():
		target.material = null
		return
	var mat := target.material as ShaderMaterial
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = preload("res://scripts/world/wardrobe.gdshader")
		target.material = mat
	if frames.is_empty():
		frames = JSON.parse_string(FileAccess.get_file_as_string("res://config/wardrobe.json"))
	var frame_key := texture.resource_path.get_file()+":%d:%d" % [region.position.x,region.position.y]
	var a: Array = frames.get(frame_key,[])
	if a.is_empty():
		target.material = null
		return
	var size := texture.get_size()
	var uniform_state := season+role+gear
	if mat.get_meta("frame","") != frame_key:
		mat.set_meta("frame",frame_key)
		mat.set_shader_parameter("bounds",Vector4(region.position.x/size.x,region.position.y/size.y,region.size.x/size.x,region.size.y/size.y))
		mat.set_shader_parameter("anchor",Vector4(a[0],a[1],a[2],a[3]))
		mat.set_shader_parameter("sheet_size",size)
		mat.set_shader_parameter("back",a[4])
		mat.set_shader_parameter("bent",a[5])
		mat.set_shader_parameter("loaded",a[6])
	if mat.get_meta("state","-") != uniform_state:
		mat.set_meta("state",uniform_state)
		mat.set_shader_parameter("winter",season=="WINTER")
		mat.set_shader_parameter("summer",season=="SUMMER")
		mat.set_shader_parameter("autumn",season=="AUTUMN")
		mat.set_shader_parameter("trade",TRIM.has(role))
		mat.set_shader_parameter("trim",Color(TRIM.get(role,"93734b")))
		mat.set_shader_parameter("equipment",maxi(0,["","basket","stone_pickaxe","stone_axe"].find(gear)))

	if mat.get_meta("recipe",{}) == look:
		return
	mat.set_meta("recipe",look.duplicate())
	for key: String in COLORS:
		mat.set_shader_parameter(key,Color(look.get(key,COLORS[key])))
	for key: String in OPTIONS:
		mat.set_shader_parameter(key,maxi(0,OPTIONS[key].find(look.get(key,""))))
