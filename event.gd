@icon("res://event.png")
class_name Event
extends LogicalBase

@export var event_name: String

func to_json() -> Dictionary:
	return {
		"name": event_name if event_name else name,
		"access_rule": Main.parser.parse(rule)
	}
