class_name SimulationRng
extends RefCounted

## Central random number service. Every stochastic decision goes through
## one of the named streams so a fixed seed reproduces a full run.

const STREAM_NAMES: Array[String] = [
	"arrivals",
	"guests",
	"seating",
	"service",
	"orders",
	"economy",
	"dj",
	"feedback",
	"misc",
]

var base_seed: int = 12345
var streams: Dictionary[String, RandomNumberGenerator] = {}


func _init(seed_value: int = 12345) -> void:
	reseed(seed_value)


func reseed(seed_value: int) -> void:
	base_seed = seed_value
	streams.clear()
	for stream_name in STREAM_NAMES:
		_make_stream(stream_name)


func get_stream(stream_name: String) -> RandomNumberGenerator:
	if not streams.has(stream_name):
		_make_stream(stream_name)
	return streams[stream_name]


func _make_stream(stream_name: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%s" % [base_seed, stream_name])
	streams[stream_name] = rng


static func pick_weighted_index(weights: Array[float], rng: RandomNumberGenerator) -> int:
	var total := 0.0
	for weight in weights:
		total += maxf(0.0, weight)
	if total <= 0.0:
		return -1
	var roll := rng.randf() * total
	var cursor := 0.0
	for i in weights.size():
		cursor += maxf(0.0, weights[i])
		if roll <= cursor:
			return i
	return weights.size() - 1


static func pick_weighted(items: Array, weights: Array[float], rng: RandomNumberGenerator) -> Variant:
	var index := pick_weighted_index(weights, rng)
	if index < 0 or index >= items.size():
		return null
	return items[index]
