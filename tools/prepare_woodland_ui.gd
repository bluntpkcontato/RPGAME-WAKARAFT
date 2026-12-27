extends SceneTree
## Texture import preparation: crop only transparent outside pixels and resize
## the generated, text-free source artwork to practical nine-slice dimensions.
func _initialize() -> void:
	prepare("wood_panel_source", "woodland_panel", Vector2i(192, 192))
	prepare("wood_button_source", "woodland_button", Vector2i(232, 48))
	quit()

func prepare(source: String, target: String, dimensions: Vector2i) -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://docs/ui/redesign/%s.png" % source))
	if img == null or img.is_empty():
		push_error("Missing source: " + source)
		return
	var rect := img.get_used_rect()
	if source == "wood_button_source":
		# Ignore isolated alpha speckles above/below the painted button.
		rect = Rect2i(roundi(img.get_width() * 0.007), roundi(img.get_height() * 0.17), roundi(img.get_width() * 0.986), roundi(img.get_height() * 0.66))
	if rect.has_area():
		img = img.get_region(rect)
	img.resize(dimensions.x, dimensions.y, Image.INTERPOLATE_LANCZOS)
	var result := img.save_png(ProjectSettings.globalize_path("res://assets/ui/art/%s.png" % target))
	print("Woodland UI ", target, " ", dimensions, " result=", result)
