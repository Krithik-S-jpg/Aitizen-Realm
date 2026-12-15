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

static func apply(target: CanvasItem, texture: Texture2D, region: Rect2, look: Variant) -> void:
	if not look is Dictionary or look.is_empty():
		target.material = null
		return
	var mat := target.material as ShaderMaterial
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = preload("res://scripts/world/wardrobe.gdshader")
		target.material = mat
	var size := texture.get_size()
	mat.set_shader_parameter("bounds",Vector4(region.position.x/size.x,region.position.y/size.y,region.size.x/size.x,region.size.y/size.y))
	if mat.get_meta("recipe",{}) == look:
		return
	mat.set_meta("recipe",look.duplicate())
	for key: String in COLORS:
		mat.set_shader_parameter(key,Color(look.get(key,COLORS[key])))
	for key: String in OPTIONS:
		mat.set_shader_parameter(key,maxi(0,OPTIONS[key].find(look.get(key,""))))
