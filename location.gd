@icon("res://ap_marker.png")
class_name Location
extends LogicalBase

@export var location_name: String
@export var location_id: int

func to_json() -> Dictionary:
	Main.parser.current_node = self
	var r = Main.parser.parse(rule)
	if r.is_empty():
		push_error(get_path())
	return {
		"name": location_name,
		"id": location_id,
		"access_rule": r,
		"pos": [global_position.x, global_position.y]
	}
