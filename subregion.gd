class_name Region
extends Polygon2D

var center: Vector2

func _ready():
	if polygon.is_empty():
		return
	var bounds_min = Vector2(INF, INF)
	var bounds_max = Vector2(-INF, -INF)
	for vertex in polygon:
		bounds_min.x = min(bounds_min.x, vertex.x)
		bounds_min.y = min(bounds_min.y, vertex.y)
		bounds_max.x = max(bounds_max.x, vertex.x)
		bounds_max.y = max(bounds_max.y, vertex.y)
	center = (bounds_max + bounds_min) / 2 + offset + position + get_parent().position

func to_json() -> Dictionary:
	var data = {
		"connections": [],
		"locations": [],
		"events": []
	}
	
	if has_node("Spawnpoint"):
		var spawn: Spawnpoint = get_node("Spawnpoint")
		data["spawnpoint"] = {
			"pos": [roundi(spawn.game_position.x), roundi(spawn.game_position.y)]
		}
	else:
		data["spawnpoint"] = null
	
	for c in get_children():
		if c is Location:
			data["locations"].append(c.to_json())
		elif c is Event:
			data["events"].append(c.to_json())
		elif c is Connection:
			data["connections"].append(c.to_json())
	
	return data
