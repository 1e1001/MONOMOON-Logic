class_name RuleOption
extends Resource

@export var option: String
@export var value: String
@export var operator: String

func to_json() -> Dictionary:
	return {
		"option": option,
		"value": value,
		"operator": operator
	}

static func make_json(options: Array[RuleOption]) -> Array:
	return options.map(func(o): return o.to_json())
