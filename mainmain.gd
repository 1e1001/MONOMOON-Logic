extends Control

func _ready() -> void:
	var data: Dictionary = {}
	
	for subregion: Region in $Subregions.get_children():
		data[subregion.name] = subregion.to_json()
	
	if FileAccess.file_exists("res://output.json.bak"):
		DirAccess.remove_absolute("res://output.json.bak")
	
	if FileAccess.file_exists("res://output.json"):
		DirAccess.rename_absolute("res://output.json", "res://output.json.bak")
	
	var file := FileAccess.open("res://output.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "    ", false))
	file.close()
	prints("Done.")
