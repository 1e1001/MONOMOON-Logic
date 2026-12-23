@icon("res://connection.png")
class_name Connection
extends LogicalBase

@export var connects_to: String
## Toggle this for connections that share the same rule to and from.
@export var bidirectional := false

var connection_name: String:
	get:
		return get_parent().name + " -> " + connects_to if connects_to else "UNDEFINED"

func to_json() -> Dictionary:
	Main.parser.current_node = self
	var r = Main.parser.parse(rule)
	if r.is_empty():
		push_error(get_path())
	return {
		"name": connection_name,
		"connects": connects_to if connects_to else "UNDEFINED",
		"access_rule": r
	}
