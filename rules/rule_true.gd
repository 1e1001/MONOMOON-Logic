class_name RuleTrue
extends RuleBase

func to_json() -> Dictionary:
	return {
		"rule": "True_",
		"options": RuleOption.make_json(options),
		"filtered_resolution": false,
		"args": {}
	}
