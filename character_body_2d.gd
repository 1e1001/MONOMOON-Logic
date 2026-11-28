extends CharacterBody2D

@export var speed := 100000.0
@export var camera: Camera2D

var direction := Vector2i.ZERO

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left"):
		direction.x -= 1
	elif event.is_action_released("ui_left"):
		direction.x += 1
	
	if event.is_action_pressed("ui_right"):
		direction.x += 1
	elif event.is_action_released("ui_right"):
		direction.x -= 1
	
	if event.is_action_pressed("ui_up"):
		direction.y -= 1
	elif event.is_action_released("ui_up"):
		direction.y += 1
	
	if event.is_action_pressed("ui_down"):
		direction.y += 1
	elif event.is_action_released("ui_down"):
		direction.y -= 1
	
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			var zoom := camera.zoom + Vector2(0.1, 0.1)
			camera.zoom = zoom.clamp(Vector2(0.1, 0.1), Vector2(2, 2))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var zoom := camera.zoom - Vector2(0.1, 0.1)
			camera.zoom = zoom.clamp(Vector2(0.1, 0.1), Vector2(2, 2))

func _physics_process(delta: float) -> void:
	velocity = direction * speed * delta
	move_and_slide()
	position = position.clamp(Vector2.ZERO, Vector2(3360, 1188))
