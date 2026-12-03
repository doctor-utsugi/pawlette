# Compiles every shader the app draws with, on a real renderer:
#   xvfb-run -a godot --rendering-driver opengl3 --path . -s tests/shaders.gd
# Shader errors print as SHADER ERROR; headless runs never compile shaders.
extends SceneTree


func _init() -> void:
	# The layer shader: tones in every pattern, a blend mode, clipping, a mask.
	var layer := Layer.new("x", Vector2(64, 64), "vector")
	root.add_child(layer.ink)
	root.add_child(layer.sprite)
	for pattern in Layer.TONE_PATTERNS:
		layer.tone_lpi = 60
		layer.tone_pattern = pattern
		layer.blend = "multiply"
		layer.clipped = true
		layer.mask = Layer.new("m", Vector2(64, 64), "raster")
		await process_frame

	# The adjustment shader, in each kind.
	var adjust := Layer.new("a", Vector2(64, 64), "adjust")
	root.add_child(adjust.ink)
	root.add_child(adjust.sprite)
	for kind in Layer.ADJUSTS:
		adjust.set_adjust({"kind": kind})
		await process_frame

	# The painters' materials: erase, grain, watercolour, each drawn with.
	var tex := PlaceholderTexture2D.new()
	tex.size = Vector2(32, 32)
	for mode in ["erase", "grain5", "watercolor"]:
		var s := Sprite2D.new()
		s.texture = tex
		s.material = RunPainter._material(mode)
		root.add_child(s)
	# The onion skin's tint.
	var onion := Shader.new()
	onion.code = preload("res://main.gd").ONION_SHADER
	var o := Sprite2D.new()
	o.texture = tex
	o.material = ShaderMaterial.new()
	o.material.shader = onion
	root.add_child(o)
	await process_frame
	await process_frame
	print("SHADERCHECK done")
	quit()
