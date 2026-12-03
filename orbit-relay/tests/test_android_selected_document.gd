extends SceneTree

const Document := preload("res://scripts/android_selected_document.gd")
const URI := "content://com.example.provider/document/553"

var checks := 0
var failures: Array[String] = []


class SequentialProvider:
	var data: PackedByteArray
	var offset := 0
	var calls: Array[String] = []
	var requested: Array[int] = []
	var capacity := 0
	var max_read := Document.CHUNK_BYTES
	var fail := ""

	func _init(bytes: PackedByteArray) -> void:
		data = bytes

	func available() -> bool:
		calls.append("available")
		return fail != "bridge"

	func open(path: String) -> Variant:
		calls.append("open:" + path)
		return null if fail == "open" else self

	func allocate(size: int) -> Variant:
		calls.append("allocate")
		capacity = size
		return null if fail == "allocate" else RefCounted.new()

	func read_chunk(_channel: Variant, _buffer: Variant, size: int) -> Variant:
		calls.append("read")
		requested.append(size)
		if fail == "read" and offset > 0:
			return null
		if fail == "overflow":
			return "x".repeat(size + 1).to_utf8_buffer()
		var end := mini(data.size(), offset + mini(size, max_read))
		var chunk := data.slice(offset, end)
		offset = end
		return chunk

	func close(_channel: Variant) -> bool:
		calls.append("close")
		return fail != "close"


class JavaBuffer:
	var bytes := PackedByteArray()
	var capacity := 0

	func allocate(size: int) -> Variant:
		bytes.resize(size)
		return self

	func clear() -> Variant:
		capacity = bytes.size()
		return self

	func limit(size: int) -> Variant:
		capacity = size
		return self

	func array() -> PackedByteArray:
		return bytes


class JavaStream:
	var payload := PackedByteArray([0xff, 0x11, 0x00, 0x30])
	var offset := 0
	var closes := 0

	func read(buffer: JavaBuffer) -> int:
		if offset == payload.size():
			return -1
		var count := mini(buffer.capacity, mini(2, payload.size() - offset))
		for i in range(count):
			buffer.bytes[i] = payload[offset + i]
		offset += count
		return count

	func close() -> void:
		closes += 1


class JavaBridge:
	var content_uri := ""
	var fail_channel := false
	var stream := JavaStream.new()
	var buffer := JavaBuffer.new()

	func wrap(name: String) -> Variant:
		return buffer if name == "java.nio.ByteBuffer" else self

	func get_exception() -> Variant:
		return null

	func parse(path: String) -> Variant:
		content_uri = path
		return self

	func getScheme() -> String:
		return "content"

	func openInputStream(_uri: Variant) -> Variant:
		return stream

	func newChannel(input: Variant) -> Variant:
		return null if fail_channel else input


class DesktopJNIReader extends Document.AndroidReader:
	var fake := JavaBridge.new()

	func available() -> bool:
		bridge = fake
		resolver = fake
		return true


func _initialize() -> void:
	var source := "stream from a picker with no size metadata".to_utf8_buffer()
	var provider := SequentialProvider.new(source)
	var result := Document.read("file:///storage/Downloads/import.zip", 100, provider)
	_expect(result.error == ERR_INVALID_PARAMETER and provider.calls.is_empty(),
		"An ordinary file cannot reach the Android content bridge")
	for limit in [0, Document.MAX_BYTES + 1]:
		result = Document.read(URI, limit, provider)
		_expect(result.error == ERR_INVALID_PARAMETER and provider.calls.is_empty(),
			"An invalid byte limit cannot reach the content provider")
	if not OS.has_feature("android"):
		_expect(Document.read(URI, 100).error == ERR_UNAVAILABLE, "Desktop reports no native content resolver")
	provider.max_read = 5
	result = Document.read(URI, source.size(), provider)
	_expect(result.error == OK and result.bytes == source, "A non-seekable stream can return exact bytes through multiple short reads")
	_expect(provider.calls.count("open:" + URI) == 1 and provider.calls.count("close") == 1
		and provider.requested[-1] == 1, "A stream exactly at the limit is opened once and tests one-byte EOF")
	var large := PackedByteArray()
	large.resize(Document.CHUNK_BYTES * 2 + 19)
	large.fill(0x71)
	large[Document.CHUNK_BYTES + 1] = 0xff
	provider = SequentialProvider.new(large)
	result = Document.read(URI, large.size() + 1, provider)
	_expect(result.error == OK and result.bytes == large and provider.capacity == Document.CHUNK_BYTES,
		"Large documents reuse one bounded buffer while preserving binary bytes")
	provider = SequentialProvider.new(large)
	result = Document.read(URI, 9, provider)
	_expect(result.error == ERR_FILE_CORRUPT and result.bytes.is_empty() and provider.offset == 10
		and provider.requested == [10] and provider.calls[-1] == "close",
		"Oversized selections expose no partial bytes and stop after one extra byte")
	provider = SequentialProvider.new(PackedByteArray())
	result = Document.read(URI, 100, provider)
	_expect(result.error == OK and result.bytes.is_empty() and provider.calls[-1] == "close",
		"An empty selection signals clean EOF for the format parser")
	for case in [["bridge", ERR_UNAVAILABLE], ["open", ERR_FILE_CANT_OPEN], ["allocate", ERR_FILE_CANT_READ],
			["read", ERR_FILE_CANT_READ], ["close", ERR_FILE_CANT_READ], ["overflow", ERR_FILE_CANT_READ]]:
		provider = SequentialProvider.new(source)
		provider.fail = case[0]
		provider.max_read = 4
		result = Document.read(URI, 100, provider)
		_expect(result.error == case[1] and result.bytes.is_empty(),
			"An interrupted or malformed provider never returns partial data: " + case[0])
		_expect(provider.calls.count("close") == (0 if case[0] in ["open", "bridge"] else 1),
			"Opened streams close once even on failure: " + case[0])
	var native := DesktopJNIReader.new()
	result = Document.read(URI, native.fake.stream.payload.size(), native)
	_expect(result.error == OK and result.bytes == native.fake.stream.payload
		and native.fake.content_uri == URI and native.fake.stream.closes == 1,
		"The Android adapter follows the Java channel and ByteBuffer contract using the selected URI")
	native = DesktopJNIReader.new()
	native.fake.fail_channel = true
	result = Document.read(URI, 100, native)
	_expect(result.error == ERR_FILE_CANT_OPEN and native.fake.stream.closes == 1,
		"A Java channel creation failure closes the underlying InputStream")
	print("Android selected document: %d checks, %d failures" % [checks, failures.size()])
	for failure: String in failures:
		printerr(failure)
	quit(int(not failures.is_empty()))


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
