class_name LogicalBase
extends Sprite2D

@export var rule: RuleBase = preload("res://rules/rule_true.tres")

## Set this to emit an error that the rule for this thing is not complete.
@export var todo := false
