class_name Region
extends Polygon2D

func to_json() -> Dictionary:
	var data = {
		"connections": [],
		"locations": [],
		"events": []
	}
	
	if has_node("Spawnpoint"):
		var spawn: Spawnpoint = get_node("Spawnpoint")
		data["Spawnpoint"] = {
			"pos": [roundi(spawn.global_position.x), roundi(spawn.global_position.y)]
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
