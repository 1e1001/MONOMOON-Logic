class_name RuleHas
extends RuleBase

@export var item: String
@export var count: int = 1

func to_json() -> Dictionary:
	return {
		"rule": "Has",
		"options": RuleOption.make_json(options),
		"filtered_resolution": false,
		"args": {
			"item_name": item,
			"count": count
		}
	}
