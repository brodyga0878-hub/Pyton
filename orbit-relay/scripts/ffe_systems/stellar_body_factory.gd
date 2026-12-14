extends RefCounted
# Mobile subset of scripts/stellar_body_factory.gd. Keep numerical operations in source order.
const SOURCE_SHA:="d919566140abfc298bc9929bc9141d92526586821f017be1336253a04bca1e72"
const DATA_PATH:="res://data/ffe_systems/ffe_stellar_factory.json"
const MASK:=0xffffffff
const MIN_MASS:=0x01036640
const MAX_MASS:=0xfffffffe
static func _signed32(value:int)->int:
	var word:=value&MASK
	return word-0x100000000 if word>=0x80000000 else word

static func rng_step(seed_a:int,seed_b:int)->PackedInt64Array:
	# F894. All intermediate additions and rotations have register32 width.
	var a:=seed_a&MASK
	var sum:=(seed_b+a)&MASK
	var rotated_a:=((a<<3)|(a>>29))&MASK
	var rotated_b:=((sum<<5)|(sum>>27))&MASK
	return PackedInt64Array([(rotated_a+sum+rotated_b)&MASK,rotated_b])
