extends ScrollContainer

@onready var root: Control = $Root
@onready var scaler: Control = $Root/Scaler
@onready var indicator: Label = $Root/IndicatorBox/Indicator
@onready var indicator_box: PanelContainer = $Root/IndicatorBox

var current_scale = 1
var drag_root = null
var last_cursor_pos = Vector2(0, 0)

var hover_stack = {}

func update_current_scale(cursor_pos: Vector2, factor: float) -> void:
	var former_scale = current_scale
	current_scale *= factor
	if 0.91 <= current_scale and current_scale <= 1.09:
		current_scale = 1
	# rescale scroll position
	var current_scroll = Vector2(scroll_horizontal, scroll_vertical)
	var new_scroll = (cursor_pos + current_scroll) * current_scale / former_scale - cursor_pos
	root.custom_minimum_size = scaler.size * current_scale
	scaler.scale = Vector2(current_scale, current_scale)
	scroll_horizontal = new_scroll.x
	scroll_vertical = new_scroll.y


func register_region(region: Region) -> void:
	var area = Area2D.new()
	var collider = CollisionPolygon2D.new()
	collider.polygon = region.polygon
	area.add_child(collider)
	area.monitoring = false
	area.input_pickable = true
	var stack_key = "1R %s" % region.name
	area.connect("mouse_entered", func(): hover_stack[region] = stack_key)
	area.connect("mouse_exited", func(): hover_stack.erase(region))
	region.add_child(area)
	
func register_logical(logical: LogicalBase, stack_key: String) -> void:
	var area = Area2D.new()
	var collider = CollisionShape2D.new()
	collider.shape = RectangleShape2D.new()
	area.add_child(collider)
	area.monitoring = false
	area.input_pickable = true
	area.connect("mouse_entered", func(): hover_stack[logical] = stack_key)
	area.connect("mouse_exited", func(): hover_stack.erase(logical))
	logical.add_child(area)
	
func _ready() -> void:
	for region in get_tree().get_nodes_in_group("Regions"):
		register_region(region)
	for connection in get_tree().get_nodes_in_group("Connections"):
		register_logical(connection, "2C To%s" % connection.connects_to)
	for event in get_tree().get_nodes_in_group("Events"):
		register_logical(event, "3E %s" % event.name)
	for location in get_tree().get_nodes_in_group("Locations"):
		register_logical(location, "4L %s" % location.location_name)
		
func _process(_delta: float) -> void:
	var hovered = hover_stack.values()
	hovered.sort()
	var hover_text = "\n".join(hovered.map(func(entry): return entry.substr(1)))
	indicator.text = hover_text
	indicator_box.position = last_cursor_pos + Vector2(scroll_horizontal, scroll_vertical - indicator.size.y)
	indicator_box.size = Vector2(0, 0)
	indicator_box.visible = not hover_text.is_empty()

func _gui_input(input: InputEvent) -> void:
	#print("gui ", input)
	if input is InputEventMouseButton:
		match [input.button_index, input.pressed]:
			[MOUSE_BUTTON_MIDDLE, true], [MOUSE_BUTTON_RIGHT, true]:
				drag_root = input.position
			[MOUSE_BUTTON_MIDDLE, false], [MOUSE_BUTTON_RIGHT, false]:
				drag_root = null
			[MOUSE_BUTTON_WHEEL_DOWN, true]:
				update_current_scale(input.position, 0.9)
			[MOUSE_BUTTON_WHEEL_UP, true]:
				update_current_scale(input.position, 1.1)
			[MOUSE_BUTTON_LEFT, true]:
				# selection options:
				# - one C/E/L, optional R
				# - one R
				print("select")
		accept_event()
	elif input is InputEventMouseMotion:
		if drag_root != null:
			var scroll = input.position - drag_root
			drag_root = input.position
			scroll_horizontal -= scroll.x
			scroll_vertical -= scroll.y
			accept_event()
		last_cursor_pos = input.position
		
