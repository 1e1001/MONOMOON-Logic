@icon("res://ap_marker.png")
class_name Location
extends LogicalBase

@export var location_name: String
@export var location_id: int

func to_json() -> Dictionary:
	return {
		"name": location_name if location_name else name,
		"id": location_id,
		"access_rule": Main.parser.parse(rule),
		"pos": [global_position.x, global_position.y]
	}
