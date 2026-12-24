class_name Main extends Control

const Item = preload("res://_items.gd").Item
const DEBUG = false
const OUTPUT_LOCATION_NAMES = false
const PRINT_SPAWN_REACHABLE_LOCATIONS = false

static var parser := Parser.new()

var used_rule_ids: Dictionary[int, Node] = {}
var all_locations: Array[int] = []

var falses := 0
var todos := 0

func _parse_rule(ast: Parser.AST) -> Array[String]:
	if ast is Parser.ASTItem:
		return [ast.word]
	if ast is Parser.ASTEvent:
		return [ast.word]
	if ast is Parser.And or ast is Parser.Or:
		return _parse_rule(ast.left) + _parse_rule(ast.right)
	if ast is Parser.Parenthesis:
		return _parse_rule(ast.contained)
	return []

func compress_rule(rule: String) -> Array[String]:
	var ast = parser.parse_ast(rule)
	return _parse_rule(ast)

func debug(...msg: Array):
	if DEBUG:
		print(" ".join(msg))

func verify() -> bool:
	var _verified := true
	
	var subregions = []
	for node: Region in get_tree().get_nodes_in_group(&"Regions"):
		if node.name in subregions:
			push_error("Duplicate subregion name '%s'" % node.name)
			_verified = false
		else:
			subregions.append(node.name)
	
	debug("Detected", subregions.size(), "regions")
	
	var events = []
	for node: Event in get_tree().get_nodes_in_group(&"Events"):
		var n = node.name
		if n in events:
			push_error("Duplicate event name '%s'" % n)
			_verified = false
		else:
			events.append(n)
	
	var locations = {}
	var location_names = {}
	for region in get_tree().get_nodes_in_group(&"Regions"):
		for child in region.get_children():
			if child is Location:
				if not child.location_name.begins_with(region.get_parent().name):
					debug("Unmatched: %s/%s" % [region.get_parent().name, child.location_name])
					
				if child.location_name.begins_with("Checkpoint"):
					var new_name = region.get_parent().name + " " + child.location_name
					push_warning("Appended region name to checkpoint location %s -> %s. This is not intended behaviour and should be rectified manually!" % [child.location_name, new_name])
					child.location_name = new_name
				
				if child.location_name == "":
					push_error("%s: location_name is blank" % child.get_path())
					_verified = false
				
				if child.location_id < 1000:
					push_error("%s: location_id must be greater or equal to 1000, not '%d'" % [child.get_path(), child.location_id])
					_verified = false
				
				if child.location_id in locations:
					push_error("%s shares a location ID '%d' with %s" % [child.get_path(), child.location_id, locations[child.location_id].get_path()])
					_verified = false
				else:
					locations[child.location_id] = child
				if child.location_name in location_names:
					push_error("%s shares a location name '%s' with %s" % [child.get_path(), child.location_name, locations[child.location_id].get_path()])
					_verified = false
				else:
					location_names[child.location_name] = child
	
	debug("Detected", events.size(), "events")
	
	var connections = []
	var connected_regions = get_tree().get_nodes_in_group(&"Regions").duplicate().map(func(r): return String(r.name))
	for region: Region in get_tree().get_nodes_in_group(&"Regions"):
		for child in region.get_children():
			if child is Location:
				if child.location_id in all_locations:
					push_error("Duplicate location id")
					_verified = false
					continue
				all_locations.append(child.location_id)
			if child is LogicalBase:
				if child.todo:
					push_warning("%s: TODO '%s'" % [child.get_path(), child.editor_description if child.editor_description else "No reason provided."])
					todos += 1
					continue
				
				if child.rule.strip_edges().is_empty():
					push_error("Invalid rule syntax: %s" % child.get_path())
					_verified = false
					continue
				
				parser.current_node = child
				var items = compress_rule(child.rule)
				debug(child.get_path(), "Rule:", items)
				if not items.is_empty():
					for i in items:
						if i in Item: continue
						if i in events: continue
						push_error("%s: Unknown item or event '%s'" % [child.get_path(), i])
						_verified = false
				if child.rule.strip_edges().is_empty():
					push_error("%s: Rule is blank, defaulting to False" % child.get_path())
					child.rule = "False"
				if child.rule.strip_edges() == "False":
					falses += 1
					if not child.todo:
						push_error("%s: False rule" % child.get_path())
						_verified = false
			if child is Connection:
				connected_regions.erase(child.connects_to)
				if child.connects_to == null or child.connects_to == '':
					push_error("%s: Connection is null" % child.get_path())
					_verified = false
				elif child.connects_to not in subregions:
					push_error("%s: Unknown region '%s'" % [child.get_path(), child.connects_to])
					_verified = false
				elif child.name != "To" + child.connects_to:
					child.name = "To" + child.connects_to
				if child.connection_name in connections:
					push_error("%s: Duplicate connection '%s'" % [child.get_path(), child.connection_name])
					_verified = false
				else:
					connections.append(child.connection_name)
				if child.bidirectional:
					# GladeEast
					var parent = get_tree().root.find_child(child.connects_to, true, false)
					if not parent:
						push_error("Invalid Connects To (%s -> %s)" % [child.get_parent().name, child.connects_to])
						_verified = false
						continue
					
					var b = false
					for c in parent.get_children():
						if c is Connection and c.connects_to == child.get_parent().name:
							b = true
					if b:
						push_error("Attempted bidirectional connection with existing connections (%s -> %s)" % [child.get_parent().name, child.connects_to])
						_verified = false
						continue
					
					var sibling = child.duplicate()
					var n = "To" + child.get_parent().name
					if parent.has_node(n):
						var i = 1
						while parent.has_node("To%s%d" % [child.get_parent().name, i]):
							i += 1
						n = "To%s%d" % [child.get_parent().name, i]
						prints("NOTICE: Bidirectional connection using numbered node name", n)
					sibling.name = n
					sibling.bidirectional = false
					sibling.connects_to = child.get_parent().name
					parent.add_child(sibling)
					prints("Created bidirectional connection %s -> %s" % [parent.name, sibling.connects_to])
					connected_regions.erase(sibling.connects_to)
	
	if not connected_regions.is_empty():
		prints("NOTICE: Detected", connected_regions.size(), "regions with seemingly no incoming connections:", ", ".join(connected_regions))
	
	if not _verified: return _verified
	
	_verified = _validate_spawnpoints()
	
	return _verified

func _compress_for_events(r: Parser.AST) -> Array[Parser.AST]:
	if r is Parser.ASTEvent: return [r]
	if r is Parser.ASTItem: return [r]
	if r is Parser.Or: return _compress_for_events(r.left) + _compress_for_events(r.right)
	if r is Parser.And: return _compress_for_events(r.left) + _compress_for_events(r.right)
	return []

func _get_events_list(rule: String) -> Dictionary[String, Variant]:
	if rule.strip_edges() == "True": return {}
	
	var parsed = parser.parse_ast(rule)
	var result: Dictionary[String, Variant] = {}
	for item: Parser.AST in _compress_for_events(parsed):
		if item is Parser.ASTEvent:
			result[item.word] = null
		else:
			result["INVALID_EVENT_DO_NOT_USE"] = null
	return result

func _validate_spawnpoints() -> bool:
	var regions: Dictionary[String, Region] = {}
	var allowed_events: Dictionary[String, Variant] = {}
	
	var _valid := true
	
	for r in get_tree().get_nodes_in_group(&"Regions"):
		regions[String(r.name)] = r
	
	for spawn: Spawnpoint in get_tree().get_nodes_in_group(&"Spawnpoints"):
		var reachable: Array[String] = []
		debug("Validating spawn %s" % spawn.get_path())
		if spawn.game_position == Vector2.ZERO:
			push_error("%s: Spawn point game position is not set" % spawn.get_path())
			_valid = false
			continue
		var traversal: Array[Region] = [spawn.get_parent()]
		debug("Traversal regions: %s" % [traversal])
		var location_count := 0
		for region in traversal:
			debug("Confirming region %s" % region.name)
			for child in region.get_children():
				if child is Event:
					debug("Checking event %s (%s)" % [child.get_path(), child.rule])
					if child.rule.strip_edges() == "True":
						allowed_events[child.name] = null
						debug("SHORTCUT: Event was marked as True")
						continue
					
					if child.todo:
						debug("SKIPPING DUE TO MARKED TODO")
						continue
					
					var rule = _get_events_list(child.rule)
					if rule.is_empty() or allowed_events.has_all(rule.keys()):
						debug("Event rule passed with list of allowed events")
						allowed_events[child.name] = null
				if child is Location:
					debug("Checking location %s (%s)" % [child.get_path(), child.rule])
					if child.rule.strip_edges() == "True":
						debug("SHORTCUT: Location was marked as True")
						location_count += 1
						reachable.append(child.get_path())
						continue
					
					if child.todo:
						debug("SKIPPING DUE TO MARKED TODO")
						continue
						
					var rule = _get_events_list(child.rule)
					if rule.is_empty() or allowed_events.has_all(rule.keys()):
						debug("Location rule passed with list of allowed events")
						location_count += 1
						reachable.append(child.get_path())
				if child is Connection:
					if regions[child.connects_to] in traversal: continue
					
					debug("Checking location %s (%s)" % [child.get_path(), child.rule])
					if child.rule.strip_edges() == "True":
						debug("SHORTCUT: Connection was marked as True")
						traversal.append(regions[child.connects_to])
						continue
						
					if child.todo:
						debug("SKIPPING DUE TO MARKED TODO")
						continue
					
					var rule = _get_events_list(child.rule)
					if rule.is_empty() or allowed_events.has_all(rule.keys()):
						debug("Connection rule passed with list of allowed events")
						traversal.append(regions[child.connects_to])
		if location_count < 2:
			push_error("%s: Not enough sphere 1 locations (%d/2)" % [spawn.get_path(), location_count])
			_valid = false
		else:
			prints("%s: %d reachable locations in sphere 1" % [spawn.get_path(), location_count])
			if PRINT_SPAWN_REACHABLE_LOCATIONS:
				for loc in reachable:
					prints("- " + loc)
	
	return _valid

func old_ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	
	if not verify():
		prints("Verification failed, not outputting")
		return
	
	var data: Dictionary = {}
	
	var location_names: PackedStringArray = []
	
	for subregion: Region in get_tree().get_nodes_in_group(&"Regions"):
		data[subregion.name] = subregion.to_json()
		for child in subregion.get_children():
			if child is Location:
				if child.location_name in location_names:
					push_error("DUPLICATE LOCATION NAME, THIS SHOULD NOT BE POSSIBLE")
					await get_tree().process_frame
					get_tree().quit(1)
				else:
					location_names.append(child.location_name)
	
	if FileAccess.file_exists("res://output.json.bak"):
		DirAccess.remove_absolute("res://output.json.bak")
	
	if FileAccess.file_exists("res://output.json"):
		DirAccess.rename_absolute("res://output.json", "res://output.json.bak")
	
	var file := FileAccess.open("res://output.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "    ", false))
	file.close()
	
	if OUTPUT_LOCATION_NAMES:
		file = FileAccess.open("res://location_names.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(location_names))
		file.close()
	
	all_locations.sort()
	prints("Done.")
	prints(falses, "False rules, and", todos, "TODOs.")
	prints("Final locations (%d):" % all_locations.size())
	prints(all_locations)
	await get_tree().process_frame
	get_tree().quit(0)
