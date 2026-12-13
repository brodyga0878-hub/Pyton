extends SceneTree
# Run from orbit-relay with godot --headless --path . --script ../validation/elite-0.149.0/measure.gd
const D := preload("res://scripts/sector_density.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")

func _initialize() -> void:
	var hashes := [HashingContext.new(), HashingContext.new(), HashingContext.new()]
	for h: HashingContext in hashes:
		h.start(HashingContext.HASH_SHA256)
	var original := PackedByteArray()
	var streamed := PackedByteArray()
	var campaign := PackedByteArray()
	for data: PackedByteArray in [original, streamed, campaign]:
		data.resize(8192)
	var total := 0
	var stream_count := 0
	var empty := 0
	var changes := 0
	var peak := 0
	var errors := 0
	var previous := 0
	for y in range(8192):
		for x in range(8192):
			var key := x + (y << 13)
			if not (key & 63) and D._prefix[key >> 6] != stream_count:
				errors += 1
			var coord := Vector2i(x, y) - D.OFFSET
			var base := D.original_count(coord)
			var n := D.sector_count(coord)
			var m := Catalog.campaign_sector_count(coord)
			original[x] = base
			streamed[x] = n
			campaign[x] = m
			stream_count += n
			total += m
			peak = maxi(peak, m)
			empty += int(m == 0)
			changes += int(base != m)
		hashes[0].update(original)
		hashes[1].update(streamed)
		hashes[2].update(campaign)
		if (y + 1) % 1024 == 0:
			print("Rows verified ", y + 1)
	var result := {"sha256_original": hashes[0].finish().hex_encode(), "sha256_streamed": hashes[1].finish().hex_encode(),
		"sha256_campaign": hashes[2].finish().hex_encode(), "empty": empty, "systems": total, "streamed": stream_count,
		"changed_counts": changes, "peak": peak, "prefix_errors": errors, "prefix_end":D._prefix[-1], "godot":Engine.get_version_info().string}
	print(JSON.stringify(result))
	quit(int(errors > 0 or stream_count != D._prefix[-1] or total != 513933476))
