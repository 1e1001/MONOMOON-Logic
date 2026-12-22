class_name VisualMap
extends ScrollContainer

@onready var root: Control = $Root
@onready var scaler: Control = $Root/Scaler
@onready var indicator: RichTextLabel = $Root/IndicatorBox/Indicator
@onready var indicator_box: PanelContainer = $Root/IndicatorBox

var selected_start = null
var selected_end = null
signal selection_changed()

var current_scale = 1
var drag_root = null
var last_cursor_pos = Vector2(0, 0)
var last_clicked_region = null
var last_clicked_timer = 0

var hover_stack: Dictionary[String, String]

func update_current_scale(cursor_pos: Vector2, factor: float) -> void:
	var former_scale = current_scale
	current_scale *= factor
	if 0.91 <= current_scale and current_scale <= 1.09:
		current_scale = 1
	# rescale scroll position
	var current_scroll = Vector2(scroll_horizontal, scroll_vertical)
	var new_scroll = (cursor_pos + current_scroll) * current_scale / former_scale - cursor_pos
	root.custom_minimum_size = scaler.size * current_scale * 2
	scaler.scale = Vector2(current_scale, current_scale)
	scaler.position = root.custom_minimum_size / 4
	scroll_horizontal = new_scroll.x
	scroll_vertical = new_scroll.y

func register_region(region: Region) -> void:
	var area = Area2D.new()
	var collider = CollisionPolygon2D.new()
	collider.polygon = region.polygon
	area.add_child(collider)
	area.monitoring = false
	area.input_pickable = true
	area.position = region.offset
	var ident_key = region.name
	var stack_key = "1%s" % region.name
	area.mouse_entered.connect(func(): hover_stack[ident_key] = stack_key)
	area.mouse_exited.connect(func(): hover_stack.erase(ident_key))
	region.add_child(area)
	
func register_logical(logical: LogicalBase, ident_key: String, stack_key: String) -> void:
	var area = Area2D.new()
	var collider = CollisionShape2D.new()
	collider.shape = RectangleShape2D.new()
	area.add_child(collider)
	area.monitoring = false
	area.input_pickable = true
	area.mouse_entered.connect(func(): hover_stack[ident_key] = stack_key)
	area.mouse_exited.connect(func(): hover_stack.erase(ident_key))
	logical.add_child(area)

func do_select() -> void:
	var active_region = false
	var active_object = false
	for hovered in hover_stack:
		var kind = hover_stack[hovered]
		if kind[0] == "1":
			if active_region is not bool:
				active_region = true
			else:
				active_region = hovered
		else:
			if active_object is not bool:
				active_object = true
			else:
				active_object = hovered
	if active_object is bool and active_object == false:
		active_object = active_region
	if active_region is bool:
		active_region = null
	if active_object is bool:
		active_object = null
	if active_region == last_clicked_region and last_clicked_timer < 0.5:
		selected_start = active_region
		print("start = ", selected_start)
	else:
		selected_end = active_object
		print("end = ", selected_end)
	selection_changed.emit()
	last_clicked_region = active_region
	last_clicked_timer = 0

func _ready() -> void:
	for region in get_tree().get_nodes_in_group("Regions"):
		register_region(region)
	for connection in get_tree().get_nodes_in_group("Connections"):
		register_logical(connection, "%s>%s" % [connection.get_parent().name, connection.connects_to], ("2%s <-> %s" % [connection.get_parent().name, connection.connects_to]) if connection.bidirectional else ("2 -> %s" % connection.connects_to))
	for event in get_tree().get_nodes_in_group("Events"):
		register_logical(event, "%s/%s" % [event.get_parent().name, event.name], "3%s" % event.name)
	for location in get_tree().get_nodes_in_group("Locations"):
		register_logical(location, "%s/%s" % [location.get_parent().name, location.location_name], "4%s" % location.location_name)
	update_current_scale(Vector2(0, 0), 1)
	await get_tree().process_frame
	scroll_horizontal = 3848
	scroll_vertical = 1510
		
func _process(delta: float) -> void:
	last_clicked_timer += delta
	var hovered = hover_stack.values()
	if hovered.is_empty():
		indicator_box.visible = false
	else:
		hovered.sort()
		indicator.clear()
		for entry in hovered:
			match entry[0]:
				"1":
					indicator.push_color(Color.YELLOW)
				"2":
					indicator.push_color(Color.CYAN)
				"3", "4":
					indicator.push_color(Color.MAGENTA)
			indicator.add_text(entry.substr(1))
			indicator.pop()
			indicator.newline()
		indicator_box.size = Vector2(0, 0)
		indicator_box.visible = true
		indicator_box.position = last_cursor_pos + Vector2(scroll_horizontal, scroll_vertical - indicator.size.y)

func _gui_input(input: InputEvent) -> void:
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
				do_select()
		accept_event()
	elif input is InputEventMouseMotion:
		if drag_root != null:
			var scroll = input.position - drag_root
			drag_root = input.position
			scroll_horizontal -= scroll.x
			scroll_vertical -= scroll.y
			accept_event()
		last_cursor_pos = input.position
		
