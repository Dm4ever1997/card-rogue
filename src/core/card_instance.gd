class_name CardInstance
extends RefCounted

var instance_id: int = 0
var card_id: String = ""
var mutations: Array[String] = []
var retain_turns: int = 0
var temp_cost_delta: int = 0


func _init(p_instance_id: int = 0, p_card_id: String = "", p_mutations: Array[String] = []) -> void:
	instance_id = p_instance_id
	card_id = p_card_id
	mutations = []
	for m: String in p_mutations:
		mutations.append(m)


func has_mutation(mut_id: String) -> bool:
	return mutations.has(mut_id)


func to_canonical_dict() -> Dictionary:
	var sorted_muts: Array[String] = []
	for m: String in mutations:
		sorted_muts.append(m)
	sorted_muts.sort()
	return {
		"id": instance_id,
		"card_id": card_id,
		"mutations": sorted_muts,
		"retain": retain_turns,
		"temp_cost": temp_cost_delta,
	}
