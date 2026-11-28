@icon("res://connection.png")
class_name Connection
extends LogicalBase

@export var connection_name: String
@export var connects_to: Region

func to_json() -> Dictionary:
	return {
		"name": connection_name if connection_name else name,
		# man
		"connects": connects_to.name if connects_to else &"UNDEFINED",
		"rule": rule.to_json()
	}
