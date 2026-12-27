extends RefCounted
## Tests only. All scene instances in one process share the same parsed baseline.
static var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/baseline_manifest.json"))


static func count(key: String) -> int:
	return int(manifest.counts[key])


static func hashes(fonts := false, filenames_only := false) -> Dictionary:
	if not fonts:
		return manifest.frozen_files
	var result := {}
	for path: String in manifest.fonts:
		result[path.get_file() if filenames_only else path] = manifest.fonts[path].sha256
	return result


static func cmap(path: String) -> int:
	return int(manifest.fonts[path.trim_prefix("res://")].cmap)


static func crew_ids() -> Array[String]:
	var result: Array[String] = []
	result.assign(manifest.crew_ids)
	return result


static func frozen_subset(paths: Array) -> Dictionary:
	var result := {}
	for path: String in paths:
		result[path] = manifest.frozen_files[path]
	return result
