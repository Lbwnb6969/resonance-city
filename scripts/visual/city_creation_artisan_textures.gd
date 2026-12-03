extends RefCounted
## Cached loader for seamless handcrafted material textures in 资源/材质纹理/.
## Works both in editor/CLI runs (before .import generation) and exported builds.

const PATHS := {
	"plaster": "res://资源/材质纹理/暖灰泥手绘墙面.png",
	"timber": "res://资源/材质纹理/手作木纹板材.png",
	"terracotta": "res://资源/材质纹理/陶瓦微釉肌理.png",
	"parchment": "res://资源/材质纹理/羊皮水彩纸纹.png",
	"stone": "res://资源/材质纹理/手凿暖石墙面.png",
	"slate": "res://资源/材质纹理/青黛石板肌理.png",
	"cobble": "res://资源/材质纹理/古道石砖铺装.png",
	"linen": "res://资源/材质纹理/亚麻织布帐篷.png",
	"bronze": "res://资源/材质纹理/锻铁古铜肌理.png",
	"mosaic": "res://资源/材质纹理/彩釉花砖肌理.png",
}

static var _cache: Dictionary = {}


static func get_texture(key: String) -> Texture2D:
	if _cache.has(key):
		return _cache[key] as Texture2D
	var path := str(PATHS.get(key, ""))
	if path.is_empty():
		return null
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var loaded: Variant = ResourceLoader.load(path)
		if loaded is Texture2D:
			tex = loaded
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				img.generate_mipmaps()
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_cache[key] = tex
	return tex
