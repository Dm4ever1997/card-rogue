class_name BattleRng
extends RefCounted

var seed_value: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func init_seed(seed_val: int) -> void:
	seed_value = seed_val
	_rng.seed = seed_val


func get_state() -> int:
	return _rng.state


func set_state(s: int) -> void:
	_rng.state = s


func randi_range(from_val: int, to_val: int) -> int:
	return _rng.randi_range(from_val, to_val)


func shuffle_array(arr: Array) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func pick_weighted(weights: Dictionary) -> String:
	var keys: Array[String] = []
	for k_var: Variant in weights.keys():
		keys.append(str(k_var))
	keys.sort()
	var total: int = 0
	for k: String in keys:
		var w: int = int(roundf(float(weights[k])))
		if w > 0:
			total += w
	if total <= 0:
		return keys[0] if not keys.is_empty() else ""
	var roll: int = _rng.randi_range(1, total)
	var acc: int = 0
	for k: String in keys:
		var w: int = int(roundf(float(weights[k])))
		if w <= 0:
			continue
		acc += w
		if roll <= acc:
			return k
	return keys[keys.size() - 1]
