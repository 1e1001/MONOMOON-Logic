class_name RuleHasAny
extends RuleBase

@export var item_names: Array[String]

func to_json() -> Dictionary:
	return {
		"rule": "HasAny",
		"options": RuleOption.make_json(options),
		"filtered_resolution": false,
		"args": {
			"item_names": item_names
		}
	}
