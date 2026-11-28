@icon("res://ap_marker.png")
class_name Location
extends LogicalBase

@export var location_name: String
@export var location_id: int

func to_json() -> Dictionary:
	return {
		"name": location_name or name,
		"id": location_id,
		"rule": rule.to_json()
	}
