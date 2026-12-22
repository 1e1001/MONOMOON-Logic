@icon("res://event.png")
class_name Event
extends LogicalBase

func to_json() -> Dictionary:
	Main.parser.current_node = self
	var r = Main.parser.parse(rule)
	if r.is_empty():
		push_error(get_path())
	return {
		"name": name,
		"access_rule": r
	}
