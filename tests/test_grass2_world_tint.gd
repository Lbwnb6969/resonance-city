extends SceneTree
## GPU colour-space contract for the actual production palette include.
var failures: Array[String] = []
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	root.size = Vector2i(320,80)
	var scene := Node3D.new()
	root.add_child(scene)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.0
	camera.position = Vector3(0,0,2)
	scene.add_child(camera)
	var shader := Shader.new()
	shader.code = 'shader_type spatial;\nrender_mode unshaded;\n#include "res://scripts/visual/shaders/creation_meadow_palette.gdshaderinc"\nuniform vec3 local_color;\nvoid fragment() { vec3 tint=meadow_world_tint_linear(vec2(0.0),local_color); ALBEDO=OUTPUT_IS_SRGB ? meadow_linear_to_srgb(tint) : tint; }'
	var local := Color(0.23,0.36,0.19)
	var mean := Color(0.3385393622,0.3378297793,0.3377306064)
	var samples: Array[Color] = [mean.linear_to_srgb(),Color(0.46,0.62,0.57),Color(0.71,0.64,0.75)]
	var expected: Array[Color] = [local]
	var linear := local.srgb_to_linear()
	for index in range(4):
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("local_color",Vector3(linear.r,linear.g,linear.b))
		if index > 0:
			var image := Image.create(1,1,false,Image.FORMAT_RGBA8)
			image.fill(samples[index-1])
			material.set_shader_parameter("grass2_world_tint",ImageTexture.create_from_image(image))
			material.set_shader_parameter("grass2_world_tint_enabled",true)
			# Use the actual quantized texel and independent Color conversions.
			var tint := image.get_pixel(0,0).srgb_to_linear()
			var relative := Vector3(tint.r/mean.r,tint.g/mean.g,tint.b/mean.b)
			var level := maxf(relative.dot(Vector3(0.2126,0.7152,0.0722)),0.001)
			var chroma := (relative/level).clampf(0.88,1.12)
			var gain := Vector3.ONE.lerp(chroma,0.30)*(1.0+clampf(log(level)/log(2.0),-1.0,1.0)*0.14)
			expected.append(Color(linear.r*gain.x,linear.g*gain.y,linear.b*gain.z).linear_to_srgb())
		var quad := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = Vector2(0.99,0.99)
		quad.mesh = mesh
		quad.material_override = material
		quad.position.x = float(index)-1.5
		scene.add_child(quad)
	for frame in range(6): await process_frame
	var frame := root.get_texture().get_image()
	var measured: Array = []
	for index in range(4):
		var actual := frame.get_pixel(40+index*80,40)
		measured.append([actual.r,actual.g,actual.b])
		var target := expected[index]
		if maxf(absf(actual.r-target.r),maxf(absf(actual.g-target.g),absf(actual.b-target.b)))>0.012:
			failures.append("GPU sample %d disagrees with linear multiplicative field" % index)
	print("GRASS2_WORLD_TINT_RESULT ",JSON.stringify({"ok":failures.is_empty(),"failures":failures,"display":DisplayServer.get_name(),"measured":measured,"expected":expected}))
	scene.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
