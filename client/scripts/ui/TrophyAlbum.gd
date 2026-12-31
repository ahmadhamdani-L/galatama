extends RefCounted
## Only filenames relative to the game's own album are trusted, including for old entries.

const DIR := "user://babon_photos"
const INDEX := DIR + "/album_index.json"
const LIMIT := 30


static func path_for(entry: Dictionary) -> String:
	var name := str(entry.get("file", ""))
	var number := name.trim_prefix("galatama_babon_").trim_suffix(".png")
	if not number.is_valid_int() or name != "galatama_babon_%s.png" % number:
		return ""
	return ProjectSettings.globalize_path(DIR.path_join(name))


static func read_entries() -> Variant:
	if not FileAccess.file_exists(INDEX):
		return []
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(INDEX)) != OK or not parser.data is Array:
		return null
	return parser.data.filter(func(item): return item is Dictionary and not path_for(item).is_empty())


static func save(image: Image, meta: Dictionary) -> String:
	if image == null or image.is_empty():
		return ""
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR)) != OK:
		return ""
	var entries: Variant = read_entries()
	if entries == null:
		return "" # Leave a damaged index intact for recovery.
	var entry := meta.duplicate()
	if not entry.has("saved_at"):
		entry["saved_at"] = Time.get_datetime_string_from_system()
	var stamp := int(Time.get_unix_time_from_system() * 1000.0)
	entry["file"] = "galatama_babon_%d.png" % stamp
	while FileAccess.file_exists(path_for(entry)):
		stamp += 1
		entry["file"] = "galatama_babon_%d.png" % stamp
	var path := path_for(entry)
	if image.save_png(path) != OK:
		DirAccess.remove_absolute(path)
		return ""
	entries.push_front(entry)
	var expired: Array = entries.slice(LIMIT)
	entries = entries.slice(0, LIMIT)
	# Replace the index only after the image and the new JSON are both on disk.
	var tmp := ProjectSettings.globalize_path(INDEX + ".tmp")
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	var written := false
	if file != null:
		written = file.store_string(JSON.stringify(entries))
		file.flush()
		written = written and file.get_error() == OK
		file.close()
	if not written or DirAccess.rename_absolute(tmp, ProjectSettings.globalize_path(INDEX)) != OK:
		DirAccess.remove_absolute(tmp)
		DirAccess.remove_absolute(path)
		return ""
	for old in expired:
		var old_path := path_for(old)
		if not entries.any(func(item): return path_for(item) == old_path):
			DirAccess.remove_absolute(old_path)
			if FileAccess.file_exists(old_path + ".thumb.jpg"):
				DirAccess.remove_absolute(old_path + ".thumb.jpg")
	var thumb := Image.create_from_data(image.get_width(), image.get_height(), image.has_mipmaps(), image.get_format(), image.get_data())
	thumb.resize(288, 162, Image.INTERPOLATE_BILINEAR)
	thumb.save_jpg(path + ".thumb.jpg", 0.88)
	return path


static func load_texture(path: String, thumbnail := false) -> ImageTexture:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var image := Image.new()
	# Older screenshots have no thumbnail. Avoid keeping 30 full-size textures in memory.
	if not thumbnail or not FileAccess.file_exists(path + ".thumb.jpg") or image.load(path + ".thumb.jpg") != OK:
		if image.load(path) != OK or image.is_empty():
			return null
		if thumbnail:
			image.resize(288, maxi(1, roundi(288.0 * image.get_height() / image.get_width())), Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(image)


static func species(entry: Dictionary) -> String:
	var raw := str(entry.get("species", ""))
	if LocalizationManager.current_lang == "id" and not raw.is_empty():
		return raw
	var id := str(entry.get("species_id", ""))
	return LocalizationManager.translate_species_name(raw if id.is_empty() else id)


static func location(entry: Dictionary) -> String:
	var pond := str(entry.get("pond", ""))
	var id := str(entry.get("pond_id", ""))
	if not id.is_empty():
		pond = LocalizationManager.translate_pond_name(id, pond)
	var station := int(entry.get("station_id", 0))
	if station > 0:
		pond += "   ·   " + LocalizationManager.t("hud_peg_fmt", [station])
	return pond


static func length_text(cm: float) -> String:
	var value := "%.1f cm" % cm
	return value.replace(".", ",") if LocalizationManager.current_lang in ["id", "pt", "vi"] else value


static func verdict(entry: Dictionary) -> String:
	var status := LocalizationManager.t("album_valid" if entry.get("valid", false) else "album_invalid")
	if entry.get("valid", false) and entry.get("is_babon", false):
		status = LocalizationManager.t("album_babon")
	if entry.get("practice", false):
		status = LocalizationManager.t("badge_offline") + "   ·   " + status
	return status
