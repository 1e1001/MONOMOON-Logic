class_name RuleOption
extends Resource

@export_enum(
	"worlds.monomoon.options.ShuffleAbilities",
	"worlds.monomoon.options.CheckpointSanity",
	"worlds.monomoon.options.StartWithMap",
	"worlds.monomoon.options.ProgressiveRoll"
) var option: String
@export var value: int
@export_enum(
	"eq", "ne", "gt", "ge", "lt", "le"
) var operator: String

func to_json() -> Dictionary:
	return {
		"option": option,
		"value": value,
		"operator": operator
	}

static func make_json(options: Array[RuleOption]) -> Array:
	return options.map(func(o): return o.to_json())
