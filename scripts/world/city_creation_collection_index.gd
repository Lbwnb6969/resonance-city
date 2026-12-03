extends RefCounted
## Keep only verified card data. Files may be replaced outside the game.
var _rows: Dictionary = {}
var _seen: Dictionary = {}
var _directory := ""

func begin(directory: String) -> void:
	if directory != _directory:
		_rows.clear()
		_directory = directory
	_seen.clear()

static func capture(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"stamp":[-1] if FileAccess.file_exists(path) else [],"bytes":PackedByteArray()}
	var size := file.get_length()
	var bytes := file.get_buffer(size)
	file.close()
	# Hash the exact bytes handed to the validator. Seconds and length alone
	# would miss a same-length replacement or a restored timestamp.
	return {"stamp":[FileAccess.get_modified_time(path),size,digest(bytes)],"bytes":bytes}

static func digest(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()

func lookup(filename: String, fingerprint: Array) -> Dictionary:
	_seen[filename] = true
	var row: Dictionary = _rows.get(filename, {})
	if row.get("fingerprint") != fingerprint: return {}
	return row.item.duplicate(true)

func remember(filename: String, fingerprint: Array, item: Dictionary) -> void:
	_rows[filename] = {"fingerprint": fingerprint, "item": item.duplicate(true)}

func finish() -> void:
	for filename: String in _rows.keys():
		if not _seen.has(filename): _rows.erase(filename)
