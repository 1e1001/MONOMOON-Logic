class_name RuleAnd
extends RuleBase

@export var children: Array[RuleBase]

func to_json() -> Dictionary:
	var childs: Array = children.map(func(c): return c.to_json())
	return {
		"rule": "And",
		"options": RuleOption.make_json(options),
		"filtered_resolution": false,
		"children": childs
	}
