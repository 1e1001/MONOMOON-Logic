extends HSplitContainer

# path tab
@onready var path_list: RichTextLabel = $Tabs/Path
# locations tab
@onready var location_list: ItemList = $Tabs/Locations/ItemList
# items tab
@onready var items_grid: GridContainer = $Tabs/Items/GridContainer
# config tab
@onready var shuffle_abilities: CheckButton = $Tabs/Config/VBoxContainer/shuffle_abilities
@onready var shuffle_mechanisms: CheckButton = $Tabs/Config/VBoxContainer/shuffle_mechanisms
@onready var shuffle_creatures: CheckButton = $Tabs/Config/VBoxContainer/shuffle_creatures
@onready var split_crystal_tiles: CheckButton = $Tabs/Config/VBoxContainer/split_crystal_tiles
@onready var progressive_roll: CheckButton = $Tabs/Config/VBoxContainer/progressive_roll
@onready var start_region: OptionButton = $Tabs/Config/VBoxContainer/start_region
@onready var logic_filter: CheckButton = $Tabs/Config/VBoxContainer/LogicFilter
@onready var event_filter: CheckButton = $Tabs/Config/VBoxContainer/EventFilter
@onready var connection_filter: CheckButton = $Tabs/Config/VBoxContainer/ConnectionFilter
@onready var checked_filter: CheckButton = $Tabs/Config/VBoxContainer/CheckedFilter
# server tab
@onready var ap_address: LineEdit = $Tabs/Server/VBoxContainer/Address
@onready var ap_slot: LineEdit = $Tabs/Server/VBoxContainer/Slot
@onready var ap_password: LineEdit = $Tabs/Server/VBoxContainer/Password
@onready var ap_connect: Button = $Tabs/Server/VBoxContainer/Connect
@onready var ap_disconnect: Button = $Tabs/Server/VBoxContainer/Disconnect
@onready var ap_status: RichTextLabel = $Tabs/Server/VBoxContainer/RichTextLabel
@onready var ap: ArchipelagoWS = $Tabs/Server/VBoxContainer/AP
# map
@onready var map: VisualMap = $PanelContainer/Map
@onready var map_arrow: Line2D = $PanelContainer/Map/Root/Scaler/Arrow

const Item = preload("res://_items.gd").Item
static var parser := Parser.new()

func item_quantity(item: Item) -> int:
	if item in [Item.OrbBlue, Item.OrbGreen, Item.OrbRed, Item.OrbYellow]:
		return 7
	if item == Item.GoldenQuill:
		return 5
	if item == Item.MoonFragment:
		return 4
	if item == Item.DragonEggCrack or item == Item.AbilityProgressiveRoll:
		return 3
	if item == Item.ProgressiveAcornsSquirrels:
		return 2
	return 1
	
func item_enabled(item: Item) -> bool:
	if item in [Item.BlueCrystalTiles, Item.GreenCrystalTiles, Item.YellowCrystalTiles]:
		return shuffle_mechanisms.button_pressed and split_crystal_tiles.button_pressed
	if item == Item.CrystalTiles:
		return shuffle_mechanisms.button_pressed and not split_crystal_tiles.button_pressed
	if item >= Item.Pulleys and item <= Item.Mech:
		return shuffle_mechanisms.button_pressed
	if item >= Item.WindBlowers and item <= Item.Worms:
		return shuffle_creatures.button_pressed
	if item == Item.AbilityRoll:
		return shuffle_abilities.button_pressed and not progressive_roll.button_pressed
	if item == Item.AbilityProgressiveRoll:
		return shuffle_abilities.button_pressed and progressive_roll.button_pressed
	if item >= Item.AbilityDizzy and item <= Item.AbilitySoulBond:
		return shuffle_abilities.button_pressed
	return true

var item_boxes: Dictionary[Item, SpinBox]
var item_labels: Dictionary[Item, Label]
var spawnpoint_indices: Dictionary[String, int]
var name_to_item: Dictionary[String, Item]

var need_refresh = false
var selected_start = null
var selected_end = null

# "constants"
var visuals: Dictionary[String, Node2D]
# dict[region, dict[target, rule]]
var connections: Dictionary
# dict[region, dict[name, rule]]
var locations: Dictionary
var events: Dictionary[String, String]
var location_id_to_name: Dictionary[int, String]
var location_name_to_path: Dictionary[String, String]

var checked_locations: Dictionary[String, bool]
var visible_locations: Dictionary[String, bool]
var region_parents: Dictionary[String, String]
var collected_events: Dictionary[String, bool]
var incomplete_regions: Dictionary[String, bool]

func test_option_filter(option) -> bool:
	assert(option["operator"] == "eq", "invalid option operator %s" % option["operator"])
	var value = option["value"]
	match option["option"]:
		"worlds.monomoon.options.ShuffleAbilities":
			return value == int(shuffle_abilities.button_pressed)
		"worlds.monomoon.options.ShuffleMechanisms":
			return value == int(shuffle_mechanisms.button_pressed)
		"worlds.monomoon.options.ShuffleCreatures":
			return value == int(shuffle_creatures.button_pressed)
		"worlds.monomoon.options.SplitCrystalTiles":
			return value == int(split_crystal_tiles.button_pressed)
		"worlds.monomoon.options.ProgressiveRoll":
			return value == int(progressive_roll.button_pressed)
		_:
			print("TODO option: ", option)
			return false

func test_rule(rule: Dictionary) -> bool:
	for option in rule["options"]:
		if not test_option_filter(option):
			return rule["filtered_resolution"]
	match rule["rule"]:
		"True_":
			return true
		"Or":
			for child in rule["children"]:
				if test_rule(child):
					return true
			return false
		"And":
			for child in rule["children"]:
				if not test_rule(child):
					return false
			return true
		"Has":
			var item_name = rule["args"]["item_name"]
			var item_count = rule["args"]["count"]
			assert(item_count > 0, "rule with zero count? %s" % rule)
			if events.has(item_name):
				assert(item_count == 1, "event with non-zero count? %s" % rule)
				if collected_events.has(item_name):
					return true
				return false
			else:
				var item_box = item_boxes.get(name_to_item.get(item_name, Item.Junk))
				return item_box != null and item_box.value >= item_count
		_:
			print("TODO: ", rule)
			return false

func resolved_rule_ast(rule: Dictionary) -> Array:
	for option in rule["options"]:
		if not test_option_filter(option):
			return ["const", rule["filtered_resolution"]]
	match rule["rule"]:
		"True_":
			return ["const", true]
		"Or":
			var children = ["or", false]
			for child in rule["children"]:
				var resolved = resolved_rule_ast(child)
				children[1] = children[1] or resolved[1]
				if resolved[0] == "or":
					children.append_array(resolved.slice(2))
				elif resolved[0] == "const":
					if resolved[1]:
						return resolved
					else:
						continue
				else:
					children.append(resolved)
			if children.size() == 2:
				return ["const", false]
			if children.size() == 3:
				return children[2]
			return children
		"And":
			var children = ["and", true]
			for child in rule["children"]:
				var resolved = resolved_rule_ast(child)
				children[1] = children[1] and resolved[1]
				if resolved[0] == "and":
					children.append_array(resolved.slice(2))
				elif resolved[0] == "const":
					if resolved[1]:
						continue
					else:
						return resolved
				else:
					children.append(resolved)
			if children.size() == 2:
				return ["const", true]
			if children.size() == 3:
				return children[2]
			return children
		"Has":
			var item_name = rule["args"]["item_name"]
			var item_count = rule["args"]["count"]
			assert(item_count > 0, "rule with zero count? %s" % rule)
			if events.has(item_name):
				assert(item_count == 1, "event with non-zero count? %s" % rule)
				return ["event", collected_events.has(item_name), item_name]
			else:
				var item = name_to_item.get(item_name, Item.Junk)
				var item_box = item_boxes.get(item)
				if item_box == null:
					return ["const", false]
				if item_quantity(item) == 1:
					return ["item", item_box.value >= 1, item_name]
				else:
					return ["items", item_box.value >= item_count, item_name, item_box.value, item_count]
		_:
			print("TODO resolve: ", rule)
			return ["const", false]

func draw_arrowhead(line: Line2D) -> void:
	if line.points.size() >= 2:
		var arrow_tip = line.points[line.points.size() - 1]
		var arrow_normal = (arrow_tip - line.points[line.points.size() - 2]).normalized()
		line.add_point(arrow_tip + arrow_normal.rotated(TAU * 0.375) * 10)
		line.add_point(arrow_tip)
		line.add_point(arrow_tip + arrow_normal.rotated(TAU * -0.375) * 10)

func path_rule(resolved: Array, arrow_target: Vector2, nested: bool = false) -> void:
	var color = Color.GREEN if resolved[1] else Color.RED
	match resolved[0]:
		"const":
			if resolved[1]:
				if nested:
					path_list.push_color(Color.GREEN)
					path_list.add_text("True")
					path_list.pop()
			else:
				if not nested:
					path_list.add_text(": ")
				path_list.push_color(Color.RED)
				path_list.add_text("False")
				path_list.pop()
		"or":
			if nested:
				path_list.push_color(color)
				path_list.add_text("(")
				path_list.pop()
			else:
				path_list.add_text(": ")
			var not_first = false
			for term in resolved.slice(2):
				if not_first:
					path_list.push_color(color)
					path_list.add_text(" | ")
					path_list.pop()
				path_rule(term, arrow_target, true)
				not_first = true
			if nested:
				path_list.push_color(color)
				path_list.add_text(")")
				path_list.pop()
		"and":
			if nested:
				path_list.push_color(color)
				path_list.add_text("(")
				path_list.pop()
			else:
				path_list.add_text(": ")
			var not_first = false
			for term in resolved.slice(2):
				if not_first:
					path_list.push_color(color)
					path_list.add_text(" & ")
					path_list.pop()
				path_rule(term, arrow_target, true)
				not_first = true
			if nested:
				path_list.push_color(color)
				path_list.add_text(")")
				path_list.pop()
		"event":
			# this is a weird place to draw arrows but whatever
			var line = Line2D.new()
			line.width = 2
			line.default_color = color
			line.add_point(visuals["%s/%s" % [events[resolved[2]], resolved[2]]].full_map_position)
			line.add_point(arrow_target)
			draw_arrowhead(line)
			map_arrow.add_child(line)
			if not nested:
				path_list.add_text(": ")
			path_list.push_color(color)
			path_list.add_text(resolved[2])
			path_list.pop()
		"item":
			if not nested:
				path_list.add_text(": ")
			path_list.push_color(color)
			path_list.add_text(resolved[2])
			path_list.pop()
		"items":
			if not nested:
				path_list.add_text(": ")
			path_list.push_color(color)
			path_list.add_text("%d/%d %s" % [resolved[3], resolved[4], resolved[2]])
			path_list.pop()
		_:
			path_list.add("<bad rule>")

# start from a location guaranteed to be in-logic
func sweep_from(sweep_root: String) -> void:
	region_parents[sweep_root] = "!"
	var queue = [sweep_root]
	var another_sphere = false
	print("sweeping from ", sweep_root)
	while true:
		if queue.is_empty():
			if another_sphere:
				print("doing another sphere")
				queue.append_array(incomplete_regions.keys())
				another_sphere = false
			else:
				return
		var region = queue.pop_front()
		var region_visual = visuals.get(region)
		if region_visual != null:
			region_visual.self_modulate = Color.WHITE
		incomplete_regions.erase(region)
		var region_locations = locations.get(region, {})
		for location in region_locations:
			if test_rule(region_locations[location]):
				visuals["%s/%s" % [region, location]].self_modulate = Color.WHITE
				if events.has(location):
					if not collected_events.has(location):
						print("found event ", location)
						collected_events[location] = true
						another_sphere = true
				elif not checked_locations.has(location):
					visible_locations[location] = true
			else:
				incomplete_regions[region] = true
		var region_connections = connections.get(region, {})
		for target in region_connections:
			var visual = visuals.get("%s>%s" % [region, target])
			if test_rule(region_connections[target]):
				if visual != null:
					visual.self_modulate = Color.WHITE
				if not region_parents.has(target):
					region_parents[target] = region
					queue.push_back(target)
			else:
				incomplete_regions[region] = true

func target_parts(target: String) -> Array[String]:
	var slash = target.find("/")
	if slash >= 0:
		return [target.substr(0, slash), "/", target.substr(slash + 1)]
	var arrow = target.find(">")
	if arrow >= 0:
		return [target.substr(0, arrow), ">", target.substr(arrow + 1)]
	return [target]

func do_refresh() -> void:
	need_refresh = false
	print("refreshing")
	for item in item_labels:
		if item_enabled(item):
			item_labels[item].remove_theme_color_override("font_color")
		else:
			item_labels[item].add_theme_color_override("font_color", Color.GRAY)
	var start_region_name = start_region.get_item_text(start_region.selected)
	for spawnpoint in get_tree().get_nodes_in_group("Spawnpoints"):
		spawnpoint.visible = start_region_name == spawnpoint.get_parent().name
	var base_color = Color(1, 1, 1, 0.3 if logic_filter.button_pressed else 1)
	for visual in visuals.values():
		visual.self_modulate = base_color
	# FIXME: do an incremental sweep
	region_parents.clear()
	collected_events.clear()
	incomplete_regions.clear()
	visible_locations.clear()
	if selected_start != null:
		sweep_from(selected_start)
	if not region_parents.has(start_region_name):
		sweep_from(start_region_name)
	# logical path
	path_list.clear()
	map_arrow.clear_points()
	for node in map_arrow.get_children():
		node.queue_free()
	if selected_start != null:
		path_list.add_text("From: %s" % selected_start)
		path_list.newline()
	if selected_end != null:
		var target = target_parts(selected_end)
		var search_next_region = target[0]
		var region_path = [search_next_region]
		var last_region_point = null
		while region_parents.get(search_next_region, "!") != "!":
			search_next_region = region_parents[search_next_region]
			region_path.append(search_next_region)
		if not region_parents.has(search_next_region):
			path_list.add_text("No path to target")
			path_list.newline()
		else:
			var at_region = region_path.pop_back()
			map_arrow.add_point(visuals[at_region].center)
			path_list.push_color(Color.YELLOW)
			path_list.add_text(at_region)
			path_list.pop()
			path_list.newline()
			region_path.reverse()
			for next_region in region_path:
				var connection_visual = visuals.get("%s>%s" % [at_region, next_region])
				if connection_visual == null:
					connection_visual = visuals.get("%s>%s" % [next_region, at_region])
				last_region_point = visuals[next_region].center
				# FIXME: does this always pass?
				var path_point = connection_visual.full_map_position if connection_visual != null else last_region_point
				map_arrow.add_point(path_point)
				path_list.push_color(Color.CYAN)
				path_list.add_text("-> ")
				path_list.add_text(next_region)
				path_list.pop()
				path_rule(resolved_rule_ast(connections[at_region][next_region]), path_point)
				path_list.newline()
				at_region = next_region
		if target.size() > 1:
			var path_point = visuals[selected_end].full_map_position
			map_arrow.add_point(path_point)
			if target[1] == ">":
				path_list.push_color(Color.CYAN)
				path_list.add_text("-> ")
			else:
				path_list.push_color(Color.MAGENTA)
			path_list.add_text(target[2])
			path_list.pop()
			path_rule(resolved_rule_ast(connections[target[0]][target[2]] if target[1] == ">" else locations[target[0]][target[2]]), path_point)
			path_list.newline()
		elif last_region_point != null:
			map_arrow.add_point(last_region_point)
		var visual = visuals.get(selected_end)
		if visual is LogicalBase:
			path_list.add_text("Raw rule: %s" % visual.rule)
			path_list.newline()
		draw_arrowhead(map_arrow)
	else:
		path_list.add_text("No target")
	for region in locations:
		var region_locations = locations[region]
		for location in region_locations:
			var visual = visuals["%s/%s" % [region, location]]
			if events.has(location):
				if event_filter.button_pressed:
					visual.self_modulate = Color.TRANSPARENT
			else:
				if checked_filter.button_pressed and checked_locations.has(location):
					visual.self_modulate = Color.TRANSPARENT
	if connection_filter.button_pressed:
		for region in connections:
			var region_connections = connections[region]
			for connection in region_connections:
				var visual = visuals.get("%s>%s" % [region, connection])
				if visual != null:
					visual.self_modulate = Color.TRANSPARENT
	location_list.clear()
	var visible_locations_list = visible_locations.keys()
	visible_locations_list.sort()
	for location in visible_locations_list:
		location_list.add_item(location)

func refresh(_ignore = null) -> void:
	need_refresh = true
	
func _process(_delta: float) -> void:
	if need_refresh:
		do_refresh()

func _ready() -> void:
	for id in Item:
		var item = Item[id]
		if id == "Junk":
			continue
		name_to_item[parser.item_to_name[item]] = item
		var spinbox = SpinBox.new()
		spinbox.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		spinbox.max_value = item_quantity(item)
		spinbox.rounded = true
		var label = Label.new()
		label.text = id
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spinbox.value_changed.connect(refresh)
		item_boxes[item] = spinbox
		item_labels[item] = label
		items_grid.add_child(spinbox)
		items_grid.add_child(label)
	for spawnpoint in get_tree().get_nodes_in_group("Spawnpoints"):
		var region = spawnpoint.get_parent().name
		spawnpoint_indices[region] = start_region.item_count
		start_region.add_item(region)
	for connection in get_tree().get_nodes_in_group("Connections"):
		var start = connection.get_parent().name
		var end = connection.connects_to
		var rule = parser.parse(connection.rule)
		connections.get_or_add(start, {})[end] = rule
		visuals["%s>%s" % [start, end]] = connection
		if connection.bidirectional:
			connections.get_or_add(end, {})[start] = rule
	for location in get_tree().get_nodes_in_group("Locations"):
		var region = location.get_parent().name
		locations.get_or_add(region, {})[location.location_name] = parser.parse(location.rule)
		visuals["%s/%s" % [region, location.location_name]] = location
		location_id_to_name[location.location_id] = location.location_name
		#location_name_to_id[location.location_name] = location.location_id
		location_name_to_path[location.location_name] = "%s/%s" % [region, location.location_name]
	for event in get_tree().get_nodes_in_group("Events"):
		var region = event.get_parent().name
		locations.get_or_add(region, {})[event.name] = parser.parse(event.rule)
		events[event.name] = region
		visuals["%s/%s" % [region, event.name]] = event
	for region in get_tree().get_nodes_in_group("Regions"):
		visuals[region.name] = region
	
	refresh()
	shuffle_abilities.toggled.connect(refresh)
	shuffle_mechanisms.toggled.connect(refresh)
	shuffle_creatures.toggled.connect(refresh)
	split_crystal_tiles.toggled.connect(refresh)
	progressive_roll.toggled.connect(refresh)
	start_region.item_selected.connect(refresh)
	logic_filter.toggled.connect(refresh)
	event_filter.toggled.connect(refresh)
	connection_filter.toggled.connect(refresh)
	checked_filter.toggled.connect(refresh)
	
	map.selection_start.connect(func(selection_name):
		selected_start = selection_name
		refresh()
	)
	map.selection_end.connect(func(selection_name):
		selected_end = selection_name
		refresh()
	)
	location_list.item_selected.connect(func(index):
		selected_end = location_name_to_path[location_list.get_item_text(index)]
		refresh()
	)
	
	ap_connect.pressed.connect(func():
		ap_status.text = "Connecting..."
		ap.address = ap_address.text
		ap.slot = ap_slot.text
		ap.password = ap_password.text
		ap.connect_to_ap()
	)
	ap_disconnect.pressed.connect(func():
		ap.disconnect_from_ap()
		ap_disconnect.visible = false
		ap_connect.visible = true
	)
	ap.packet_connected.connect(func(packet):
		ap_status.text = "Connected to AP!"
		shuffle_abilities.button_pressed = packet.slot_data["shuffle_abilities"]
		shuffle_mechanisms.button_pressed = false
		shuffle_creatures.button_pressed = false
		progressive_roll.button_pressed = packet.slot_data["progressive_roll"]
		start_region.select(spawnpoint_indices[packet.slot_data["start_region"]])
		ap_connect.visible = false
		ap_disconnect.visible = true
		for item in item_boxes:
			item_boxes[item].value = 0
		checked_locations.clear()
		for location in packet.checked_locations:
			checked_locations[location_id_to_name[location]] = true
		refresh()
	)
	ap.packet_received_items.connect(func(packet):
		for item in packet.items:
			var box = item_boxes.get(item.item)
			print("got item ", item.item, " ", Item.find_key(item.item), " ", box)
			if box != null:
				box.value += 1
		refresh()
	)
	ap.packet_room_update.connect(func(packet):
		for location in packet.checked_locations:
			checked_locations[location_id_to_name[location]] = true
		refresh()
	)
	ap.packet_connection_refused.connect(func(packet):
		ap_status.text = "Errors:\n" + "\n".join(packet.errors)
	)
