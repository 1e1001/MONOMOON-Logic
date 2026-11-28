@abstract
class_name RuleBase
extends Resource

const Item = preload("res://_items.gd").Item

@export var options: Array[RuleOption]

@abstract func to_json() -> Dictionary
