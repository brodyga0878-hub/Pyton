extends RefCounted
## Read a document selected in Android's system picker without requiring a
## seekable file descriptor or asking the provider for a filesystem path.

const Share := preload("res://scripts/android_report_share.gd")
const CHUNK_BYTES := 64 * 1024
const MAX_BYTES := Share.MAX_ZIP_BYTES


class AndroidReader extends Share.AndroidPlatform:
	func open(path: String) -> Variant:
		var uri_class: Variant = _class("android.net.Uri")
		var channels_class: Variant = _class("java.nio.channels.Channels")
		if uri_class == null or channels_class == null:
			return null
		var uri: Variant = _call(uri_class, "parse", [path], "document_uri_failed")
		if uri == null or not is_content_uri(uri):
			return null
		var stream: Variant = _call(resolver, "openInputStream", [uri], "document_open_failed")
		if stream == null:
			return null
		var channel: Variant = _call(channels_class, "newChannel", [stream], "document_channel_failed")
		if channel == null:
			close(stream)
		return channel

	func allocate(size: int) -> Variant:
		var buffer_class: Variant = _class("java.nio.ByteBuffer")
		return _call(buffer_class, "allocate", [size], "document_buffer_failed")

	func read_chunk(channel: Variant, buffer: Variant, size: int) -> Variant:
		if _call(buffer, "clear", [], "document_buffer_failed") == null \
				or _call(buffer, "limit", [size], "document_buffer_failed") == null:
			return null
		var count: Variant = _call(channel, "read", [buffer], "document_read_failed")
		if count == -1:
			return PackedByteArray()
		if not count is int or count < 1 or count > size:
			return null
		# JNI copies a PackedByteArray argument. Java writes into its ByteBuffer
		# and array() returns a fresh copy of the exact region we need to keep.
		var bytes: Variant = _call(buffer, "array", [], "document_buffer_failed")
		return bytes.slice(0, count) if bytes is PackedByteArray and bytes.size() >= count else null


static func read(path: String, limit: int, platform: Variant = null) -> Dictionary:
	var result := {"error": ERR_INVALID_PARAMETER, "bytes": PackedByteArray()}
	if not path.begins_with("content://") or limit < 1 or limit > MAX_BYTES:
		return result
	var reader: Variant = AndroidReader.new() if platform == null else platform
	if not reader.available():
		result.error = ERR_UNAVAILABLE
		return result
	var channel: Variant = reader.open(path)
	if channel == null:
		result.error = ERR_FILE_CANT_OPEN
		return result
	var capacity := mini(CHUNK_BYTES, limit + 1)
	var buffer: Variant = reader.allocate(capacity)
	var error := OK if buffer != null else ERR_FILE_CANT_READ
	var bytes := PackedByteArray()
	while error == OK:
		# Read at most one byte past the limit to distinguish EOF at the limit
		# from a longer stream. Some providers publish no size metadata at all.
		var size := mini(capacity, limit + 1 - bytes.size())
		var chunk: Variant = reader.read_chunk(channel, buffer, size)
		if not chunk is PackedByteArray or chunk.size() > size:
			error = ERR_FILE_CANT_READ
			break
		if chunk.is_empty():
			break
		if bytes.size() + chunk.size() > limit:
			error = ERR_FILE_CORRUPT
			break
		bytes.append_array(chunk)
	if not reader.close(channel) and error == OK:
		error = ERR_FILE_CANT_READ
	return {"error": error, "bytes": bytes if error == OK else PackedByteArray()}
