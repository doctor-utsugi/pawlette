extends SceneTree

## Saving and loading must never lose a drawing. A check of its own, apart from tests/run.gd:
##   godot --headless --path . --script tests/save_safety.gd
## Prints one line a case and SAVE_SAFETY passed=N failed=M; exits 1 on a failure.

var failed := 0
var passed := 0


func check(what: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if ok:
		passed += 1
	else:
		failed += 1


func page(mask: Variant) -> Dictionary:
	var s := Stroke.new()
	s.add_sample(Vector2(10, 10), 1.0)
	s.add_sample(Vector2(90, 90), 1.0)
	var strokes: Array[Stroke] = [s]
	return {"page_size": Vector2(100, 100), "extra": {},
			"layers": [{"title": "Layer 1", "visible": true, "kind": "vector", "strokes": strokes, "mask": mask}]}


func _init() -> void:
	var dir := OS.get_user_data_dir().path_join("save_safety")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("drawing.can")

	# A page never shown keeps "mask": null (Main._blank_page): it saves, and comes back whole.
	var err := Document.save_pages(path, [page(null), page([])])
	check("a page whose layer has a null mask saves", err == OK)
	var back := Document.load(path)
	check("and both pages load back, strokes and all", back.get("pages", []).size() == 2
			and back["pages"][0]["layers"][0]["strokes"].size() == 1 and back["pages"][1]["layers"][0]["strokes"].size() == 1)

	# A page that cannot be packed: nothing is written, the file on disk stays as it was.
	var before := FileAccess.get_file_as_bytes(path)
	err = Document.save_pages(path, [page(null), {}])
	check("a save with a page that cannot be packed fails", err != OK)
	check("and leaves the file as it was", FileAccess.get_file_as_bytes(path) == before)
	err = Document.save_pages(path, [{"page_size": Vector2(100, 100)}])
	check("a page without layers is refused too", err != OK and FileAccess.get_file_as_bytes(path) == before)

	# A file with a damaged page (as a failed save once wrote): the rest of it loads.
	var damaged := {"format": Document.FORMAT, "version": Document.VERSION,
			"pages": [Document._pack_page(Vector2(100, 100), page([])["layers"], {}), {}]}
	var dgc := dir.path_join("damaged.dgc")
	var f := FileAccess.open_compressed(dgc, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_var(damaged)
	f.close()
	back = Document.load(dgc)
	check("a damaged page is left out and the good one loads", back.get("pages", []).size() == 1)

	# A file that cannot be read at all: the app never saves over it.
	var junk := dir.path_join("unreadable.can")
	f = FileAccess.open(junk, FileAccess.WRITE)
	f.store_string("not a drawing")
	f.close()
	var junk_bytes := FileAccess.get_file_as_bytes(junk)
	check("an unreadable file loads as nothing", Document.load(junk).is_empty())
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.doc_path = junk
	var loaded: bool = main._load_document(junk)
	check("the app says it could not open it", not loaded)
	check("and moves on to a new file, not that one", main.doc_path != junk)
	main._autosave()
	check("so a save afterwards leaves the unreadable file alone", FileAccess.get_file_as_bytes(junk) == junk_bytes)
	if main.doc_path != junk and FileAccess.file_exists(main.doc_path):
		DirAccess.remove_absolute(main.doc_path)

	# Several rulers on a page, one hidden and on its own layer: they save, load and undo whole.
	main._make_ruler("linear", 0)
	main._make_ruler("concentric", 0)
	main._toggle_ruler_shown()
	main._toggle_ruler_layer()
	var rulers_page: Dictionary = main._live_page()
	err = Document.save_pages(path, [rulers_page])
	back = Document.load(path)
	var kept: Array = back.get("pages", [{}])[0].get("extra", {}).get("rulers", [])
	check("two rulers save and load back", err == OK and kept.size() == 2)
	check("with the hidden one hidden and on its own layer", kept.size() == 2 and not kept[1]["shown"]
			and not kept[1]["everywhere"] and int(kept[1]["layer_uid"]) == main.current.uid and kept[0]["shown"])
	main._apply_page_settings(back["pages"][0])
	check("and the page puts both back on the canvas", main.rulers.size() == 2 and main.ruler == main.rulers[1])
	main._undo()
	check("undo takes back the last ruler change only", main.rulers.size() == 2 and main.rulers[1].everywhere and not main.rulers[1].shown)

	# A folder blending as a group (multiply) next to one passing through: both save, load and undo.
	main._add_folder()
	var grouped: Layer = main.current
	main._set_blend("multiply")
	main._add_folder()
	var through: Layer = main.current
	err = Document.save_pages(path, [main._live_page()])
	back = Document.load(path)
	var saved_folders: Array = back.get("pages", [{}])[0].get("layers", []).filter(func(d: Dictionary) -> bool: return d["kind"] == "folder")
	check("a group folder and a through one save and load back", err == OK and saved_folders.size() == 2
			and saved_folders.any(func(d: Dictionary) -> bool: return d["group"] and d["blend"] == "multiply")
			and saved_folders.any(func(d: Dictionary) -> bool: return not d["group"]))
	check("the group folder gets a view of its own on screen", main._groups.has(grouped) and not main._groups.has(through))
	main.current = grouped
	main._set_blend("through")
	check("set to Through it passes through again", not grouped.group_blend and not main._groups.has(grouped))
	main._undo()
	check("and undo makes it a multiply group again", grouped.group_blend and grouped.blend == "multiply" and main._groups.has(grouped))
	main._load_document(path)
	check("opened again, the folder is a multiply group", main.layers.any(func(l: Layer) -> bool: return l.kind == "folder" and l.group_blend and l.blend == "multiply")
			and main._groups.size() == 1)

	# A fill layer and a gradient layer: their one item, colours and points, through save, load and undo.
	main.pen_color = Color(0.8, 0.2, 0.1)
	main._add_layer("fill")
	var fill_layer: Layer = main.current
	main._add_layer("gradient")
	var grad: Layer = main.current
	var grad_item: Gradient2DItem = grad.strokes[0]
	err = Document.save_pages(path, [main._live_page()])
	back = Document.load(path)
	var made: Array = back.get("pages", [{}])[0].get("layers", [])
	var fill_back: Array = made.filter(func(d: Dictionary) -> bool: return d["kind"] == "fill")
	var grad_back: Array = made.filter(func(d: Dictionary) -> bool: return d["kind"] == "gradient")
	check("a fill layer saves and loads with its colour", err == OK and fill_back.size() == 1 and fill_back[0]["strokes"].size() == 1
			and fill_back[0]["strokes"][0] is Gradient2DItem and fill_back[0]["strokes"][0].color.is_equal_approx(main.pen_color)
			and fill_back[0]["strokes"][0].end_color.is_equal_approx(main.pen_color))
	check("a gradient layer saves and loads with its points", grad_back.size() == 1 and grad_back[0]["strokes"].size() == 1
			and grad_back[0]["strokes"][0] is Gradient2DItem and grad_back[0]["strokes"][0].points == grad_item.points)
	main.current = grad
	main._regenerate(main._generated_item("gradient", Vector2(0, 0), Vector2(50, 50)))
	check("a gradient made again on its layer replaces the one there", grad.strokes.size() == 1 and grad.strokes[0].points[1] == Vector2(50, 50))
	main._undo()
	check("and undo brings the first one back", grad.strokes.size() == 1 and grad.strokes[0] == grad_item)
	main._undo()
	check("undo again takes the gradient layer away, the fill layer stays", not main.layers.has(grad) and main.layers.has(fill_layer))
	main._load_document(path)
	check("opened again, both layers are there as they were", main.layers.filter(func(l: Layer) -> bool: return l.kind in ["fill", "gradient"]).size() == 2)

	# An adjustment layer's gradient map stops and per-channel curves save and load whole.
	main._add_adjust_layer()
	if main.modal:
		main.modal.close()
	var stops := [[0.0, Color.BLACK], [0.4, Color(0.9, 0.1, 0.2)], [1.0, Color.WHITE]]
	main.current.set_adjust({"kind": "gradient_map", "map_stops": stops, "curve_g": "0,0;0.5,0.8;1,1;"})
	err = Document.save_pages(path, [main._live_page()])
	back = Document.load(path)
	var adj: Array = back.get("pages", [{}])[0].get("layers", []).filter(func(d: Dictionary) -> bool: return d["kind"] == "adjust")
	check("a gradient map's stops and a channel's curve save and load", err == OK and adj.size() == 1
			and adj[0]["adjust"]["map_stops"] == stops and adj[0]["adjust"]["curve_g"] == "0,0;0.5,0.8;1,1;")
	var lut := Layer.map_image(adj[0]["adjust"]) if adj.size() == 1 else Image.create(1, 1, false, Image.FORMAT_RGBA8)
	check("and the map runs through the middle stop", lut.get_width() == 256 and lut.get_pixel(102, 0).r > 0.8 and lut.get_pixel(102, 0).g < 0.2)

	# An elliptical gradient keeps its shape.
	var ell := page([])
	var ell_item := Gradient2DItem.make(Vector2(50, 50), Vector2(90, 60), Color.RED, "ellipse")
	ell["layers"][0]["strokes"] = [ell_item] as Array[Stroke]
	err = Document.save_pages(path, [ell])
	back = Document.load(path)
	var ell_back: Array = back.get("pages", [{}])[0].get("layers", [{}])[0].get("strokes", [])
	check("an elliptical gradient saves and loads as one", err == OK and ell_back.size() == 1 and ell_back[0] is Gradient2DItem
			and ell_back[0].shape == "ellipse" and ell_back[0].points == ell_item.points)

	# An adjustment layer with a mask, clipped to the layer under it (as .clip correction layers come).
	main._add_adjust_layer()
	if main.modal:
		main.modal.close()
	var masked: Layer = main.current
	masked.clipped = true
	masked.mask = Layer.new("mask", main.view.page_size, "raster")
	masked.mask.attach_hidden(main)
	var dab := Stroke.new()
	dab.add_sample(Vector2(20, 20), 1.0)
	dab.add_sample(Vector2(60, 60), 1.0)
	masked.mask.set_strokes([dab] as Array[Stroke])
	err = Document.save_pages(path, [main._live_page()])
	back = Document.load(path)
	var adj_back: Array = back.get("pages", [{}])[0].get("layers", []).filter(func(d: Dictionary) -> bool: return d["kind"] == "adjust" and d["clipped"])
	check("an adjustment layer keeps its mask and its clipping", err == OK and adj_back.size() == 1
			and adj_back[0]["mask"] != null and adj_back[0]["mask"].size() == 1)

	# A layer's watercolour edge, tone position and cel names, the timeline's labels and loop: saved and loaded.
	main._add_layer("raster")
	main.current.watercolor = 8.0
	main.current.watercolor_opts = {"darkness": 0.7, "blur": 0.3}
	main.current.tone_offset = Vector2(3, 5)
	main.current.cel_names = {0: "key A"}
	main.anim_labels = {0: "start"}
	main.anim_loop = false
	err = Document.save_pages(path, [main._live_page()])
	back = Document.load(path)
	var layer_back := false
	for d: Dictionary in back.get("pages", [{}])[0].get("layers", []):
		if d.get("watercolor", 0.0) == 8.0 and d.get("watercolor_opts", {}) == {"darkness": 0.7, "blur": 0.3} and d.get("tone_offset", Vector2.ZERO) == Vector2(3, 5) \
				and d.get("cel_names", {}) == {0: "key A"}:
			layer_back = true
	var anim_back: Dictionary = back.get("pages", [{}])[0].get("extra", {}).get("anim", {})
	check("a layer's watercolour edge saves and loads", err == OK and layer_back and anim_back.get("labels", {}) == {0: "start"} and anim_back.get("loop", true) == false)

	# An image layer keeps its picture whole: transformed down and back up it is the same, and it
	# saves and loads with its place and tiling.
	var pic := Image.create(64, 48, false, Image.FORMAT_RGBA8)
	pic.fill(Color.ORANGE)
	pic.set_pixel(3, 5, Color.BLUE)
	var pic_item := Fill.new()
	pic_item.setup_kept(pic, Transform2D(0.0, Vector2(2, 2), 0.3, Vector2(100, 80)), true)
	var there: Fill = pic_item.transformed(Transform2D().scaled(Vector2(0.25, 0.25))).transformed(Transform2D().scaled(Vector2(4, 4)))
	check("an image layer's picture is not resampled by transforms", there.image == pic and there.place.is_equal_approx(pic_item.place))
	var img_page := page([])
	img_page["layers"][0]["kind"] = "image"
	img_page["layers"][0]["strokes"] = [pic_item] as Array[Stroke]
	err = Document.save_pages(path, [img_page])
	back = Document.load(path)
	var got_items: Array = back.get("pages", [{}])[0].get("layers", [{}])[0].get("strokes", [])
	check("an image layer saves and loads with its place and tiling", err == OK and got_items.size() == 1 and got_items[0] is Fill
			and got_items[0].kept and got_items[0].tile and got_items[0].place.is_equal_approx(pic_item.place)
			and got_items[0].image.get_pixel(3, 5).is_equal_approx(Color.BLUE))

	# The drawing's colour mode saves with the page and undoes.
	main._cycle_color_mode()
	main._cycle_color_mode()
	err = Document.save_pages(path, [main._live_page()])
	back = Document.load(path)
	check("a monochrome colour mode saves and loads", err == OK
			and back.get("pages", [{}])[0].get("extra", {}).get("manuscript", {}).get("color_mode", "") == "mono")
	main._undo()
	check("and undo takes it back to grey", main.manuscript.get("color_mode", "") == "grey")
	main._undo()
	check("and to colour", not main.manuscript.has("color_mode"))

	# A colour-mixing stroke keeps the paint's colour at each sample.
	var mixed_page := page([])
	var mixing: Stroke = mixed_page["layers"][0]["strokes"][0]
	mixing.mixed = PackedColorArray([Color.RED, Color.GREEN])
	err = Document.save_pages(path, [mixed_page])
	back = Document.load(path)
	var mixed_back: Stroke = back.get("pages", [{}])[0].get("layers", [{}])[0].get("strokes", [null])[0]
	check("a mixing stroke saves and loads its colour at each sample", err == OK and mixed_back != null
			and mixed_back.mixed.size() == 2 and mixed_back.color_at(1).is_equal_approx(Color(0, 1, 0, mixing.color.a)))

	# Wrapped, justified text keeps its wrap and alignment.
	var wrap_page := page([])
	wrap_page["layers"][0]["strokes"] = [TextItem.make("one two three four five six seven", Vector2(10, 10), 20.0, Color.BLACK, "", 0.0, Color.WHITE, false,
			{"wrap": 6.0, "align": "justify"})] as Array[Stroke]
	err = Document.save_pages(path, [wrap_page])
	back = Document.load(path)
	var wrapped_back: Array = back.get("pages", [{}])[0].get("layers", [{}])[0].get("strokes", [])
	check("wrapped, justified text saves and loads as set", err == OK and wrapped_back.size() == 1 and wrapped_back[0] is TextItem
			and wrapped_back[0].wrap == 6.0 and wrapped_back[0].align == "justify" and wrapped_back[0]._set_text() == wrap_page["layers"][0]["strokes"][0]._set_text())
	# Narrowed letters, a background, struck-through and kerned runs, numbers across, a brush texture's and tip's settings, a dithered and a freeform gradient: back as set.
	var styled_page := page([])
	var narrow := TextItem.make("narrow text", Vector2(10, 10), 20.0, Color.BLACK, "", 0.0, Color.WHITE, false,
			{"squeeze": 0.75, "arc": 90.0, "background": Color.WHITE, "spans": [[0, 6, {"strike": true, "kern": 0.1}]]})
	var upright := TextItem.make("12時", Vector2(200, 10), 20.0, Color.BLACK, "", 0.0, Color.WHITE, true, {"across": 2})
	var grainy := Stroke.new()
	grainy.add_sample(Vector2(10, 300), 1.0)
	grainy.add_sample(Vector2(200, 300), 1.0)
	grainy.grain = 0.5
	grainy.texture_opts = {"invert": true, "contrast": 2.0, "angle": 30.0, "mode": "compare"}
	grainy.tip_opts = {"thickness": 0.4, "direction": 20.0, "tips": ["star", "leaf"], "flip": "random"}
	var smooth := Gradient2DItem.make(Vector2(0, 0), Vector2(100, 0), Color.BLACK, "linear", Color.WHITE).dithered(true)
	var free := Gradient2DItem.make_free(Vector2(10, 10), Color.RED).with_point(Vector2(90, 40), Color.BLUE)
	styled_page["layers"][0]["strokes"] = [narrow, upright, grainy, smooth, free] as Array[Stroke]
	err = Document.save_pages(path, [styled_page])
	back = Document.load(path)
	var styled_back: Array = back.get("pages", [{}])[0].get("layers", [{}])[0].get("strokes", [])
	check("narrowed text with a background and styled runs saves and loads as set", err == OK and styled_back.size() == 5 and styled_back[3] is Gradient2DItem and styled_back[3].dither and
			styled_back[4].shape == "free" and styled_back[4].points == free.points and styled_back[4].free_colors == free.free_colors and styled_back[0] is TextItem and styled_back[1].across == 2
			and styled_back[2].texture_opts == grainy.texture_opts and styled_back[2].tip_opts == grainy.tip_opts
			and styled_back[1].measure(20.0).is_equal_approx(upright.measure(20.0)) and upright.measure(20.0).y < 50.0
			and styled_back[0].squeeze == 0.75 and styled_back[0].arc == 90.0 and styled_back[0].background == Color.WHITE and styled_back[0].style_at(2)["strike"]
			and is_equal_approx(styled_back[0].style_at(2)["kern"], 0.1) and styled_back[0].measure(20.0).is_equal_approx(narrow.measure(20.0)))

	# Pages: one added before this one, this one made a cover, a page from a template.
	var pages_before: int = main.doc_pages.size()
	var strokes_here: int = main.current.strokes.size()
	main._add_page_before()
	main._goto_page(main.page_index + 1)
	check("a page added before this one leaves this one as it was", main.doc_pages.size() == pages_before + 1
			and main.page_index == 1 and main.current.strokes.size() == strokes_here)
	main._toggle_cover()
	main._sync_page()
	err = Document.save_pages(path, main.doc_pages)
	back = Document.load(path)
	check("a cover saves and loads as one", err == OK and back.get("pages", []).size() == pages_before + 1
			and back["pages"][1]["extra"].get("cover", false) and not back["pages"][0]["extra"].get("cover", false))
	check("and page numbers leave it out", main._folio_slot(2) == 1)
	var tpl := dir.path_join("page.dgpage")
	f = FileAccess.open_compressed(tpl, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_var(Document._pack_page(Vector2(100, 100), page([])["layers"], {"cover": true}))
	f.close()
	var count: int = main.doc_pages.size()
	main._add_page_from(tpl)
	check("a template becomes a page after this one, not a cover", main.doc_pages.size() == count + 1
			and main.current.strokes.size() == 1 and not main._is_cover(main.page_index))
	f = FileAccess.open(tpl, FileAccess.WRITE)
	f.store_string("junk")
	f.close()
	main._add_page_from(tpl)
	check("a template that does not read adds nothing", main.doc_pages.size() == count + 1)
	DirAccess.remove_absolute(tpl)

	for name in ["drawing.can", "damaged.dgc", "unreadable.can"]:
		DirAccess.remove_absolute(dir.path_join(name))
	print("SAVE_SAFETY passed=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)
