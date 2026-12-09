@icon("res://event.png")
class_name Event
extends LogicalBase

func to_json() -> Dictionary:
	return {
		"name": name,
		"access_rule": Main.parser.parse(rule)
	}
