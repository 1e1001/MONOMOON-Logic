class_name LogicalBase
extends Sprite2D

var full_map_position: Vector2

func _ready():
	if self.get_groups().is_empty():
		print("invalid logical ", get_parent().name, "/", self.name)
	full_map_position = self.position + get_parent().position + get_parent().get_parent().position

##SYNTAX:[br]
##* True[br]
##For places that can always be reached[br]
##* False[br]
##For places that can never be reached. This should only be for places that do not have logic set up yet.[br]
##* <item>[br]
##Put item names without quotes, spaces or non-alpha characters, eg: AbilityRoll & Porcupines[br][br]
##Finally, use & | or () for logic, eg: (Pulleys & Porcupines) | AbilitySelfInfusion[br]
##Refer to _items.gd for a list of item names.
@export_multiline var rule: String = "False"

## Set this to emit an error that the rule for this thing is not complete.
@export var todo := false
