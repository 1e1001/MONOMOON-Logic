## Handles the websocket connection to Archipelago.
## Use [ArchipelagoManager] to handle item send/receive instead of this class.
class_name ArchipelagoWS
extends Node

const UUID_CHARS: String = "0123456789abcdef"
const WS_TIMEOUT_MS: int = 10 * 1000 # 10s

class Version extends RefCounted:
	var major: int
	var minor: int
	var patch: int
	
	func _init(i: int, j: int, k: int) -> void:
		major = i
		minor = j
		patch = k
	
	static func string(s: String) -> Version:
		s = s.lstrip("v")
		var nums: Array = s.split(".")
		return Version.new(int(nums[0]), int(nums[1]), int(nums[2]))
	
	func ge(other: Version) -> bool:
		if major >= other.major: return true
		if major < other.major: return false
		if minor >= other.minor: return true
		if minor < other.minor: return false
		return patch >= other.patch
	
	func lt(other: Version) -> bool:
		if major < other.major: return true
		if major > other.major: return false
		if minor < other.minor: return true
		if minor > other.minor: return false
		return patch < other.patch

var lower_compatible: Version = Version.new(0, 2, 0)
var upper_compatible: Version = Version.new(0, 3, 0)

var address: String
var slot: String
var password: String

var seed_name: String = ""

var _socket: WebSocketPeer = WebSocketPeer.new()
var _checked_insecure: bool = false

var _connect_start_time: int = -1
var _connecting: bool = false
var _connected: bool = false
var _datapackage_checksums: Dictionary[String, String] = {}
var _player_id: int = 0
var _players: Array[APWSClasses.NetworkPlayer] = []

signal connection_updated(success: bool)

signal packet_room_info(packet: APWSClasses.RoomInfo)
signal packet_connection_refused(packet: APWSClasses.ConnectionRefused)
signal packet_connected(packet: APWSClasses.Connected)
signal packet_location_info(packet: APWSClasses.LocationInfo)
signal packet_received_items(packet: APWSClasses.ReceivedItems)
signal packet_room_update(packet: APWSClasses.RoomUpdate)
#signal packet_bounced(packet: APWSClasses.Bounced)
# NOTICE: Use THIS one for reading cached packets as well as received ones
#signal packet_data_package(packet: APWSClasses.DataPackage)
# NOTICE: THIS one handles receiving packages ONLY via the websocket, don't use this one
#signal packet_data_package_received(packet: APWSClasses.DataPackage)

func is_connected_to_ap() -> bool:
	return _connected

func _init() -> void:
	packet_connection_refused.connect(_on_packet_connection_refused)
	packet_connected.connect(_on_packet_connected)
	
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	# I swear to FUCK if a game bypasses this limit I'm going to throw my monitor out my window
	_socket.inbound_buffer_size = 2 ** 23

func _create_url() -> String:
	if not _checked_insecure:
		_checked_insecure = true
		return "ws://%s" % address
	_checked_insecure = false
	return "wss://%s" % address

func connect_to_ap() -> void:
	print("Begin connection to Archipelago")
	if address == "":
		print("Address empty")
		#ArchipelagoMod.instance.ap_ws_connection_failure.emit("Address must not be blank.")
		return
	if slot == "":
		print("Slot empty")
		#ArchipelagoMod.instance.ap_ws_connection_failure.emit("Slot must not be blank.")
		return
	print("Connecting to Archipelago...")
	
	# loop twice; first is connecting to ws://, second is wss://
	for i: int in 2:
		var url: String = _create_url()
		print("Connecting to %s" % url)
		_connect_start_time = Time.get_ticks_msec()
		var err: Error = _socket.connect_to_url(url)
		if err != OK:
			if i == 1:
				#ArchipelagoMod.instance.ap_ws_connection_failure.emit("Errno %d" % err)
				_socket.close()
				return
			continue
		_connecting = true
		var success: bool = await connection_updated
		if success:
			break
	
	if not _connected:
		#ArchipelagoMod.instance.ap_ws_connection_failure.emit("Timed out")
		_socket.close()
		return
	
	var roominfo: APWSClasses.RoomInfo = await packet_room_info
	
	_datapackage_checksums.assign(roominfo.datapackage_checksums)
	seed_name = roominfo.seed_name
	
	if roominfo.password and password == "":
		_connected = false
		_socket.close()
		#ArchipelagoMod.instance.ap_ws_connection_failure.emit("Password is required to join.")
		return
	
	_send_connect()

func disconnect_from_ap() -> void:
	print("Disconnecting from Archipelago")
	_socket.close(1000)

func _get_cached_uuid() -> String:
	if FileAccess.file_exists("user://ap_uuid.txt"):
		print("Using cached uuid")
		return FileAccess.get_file_as_string("user://ap_uuid.txt")
	print("Generating new uuid")
	var n: String = ""
	for i: int in 32:
		if i in [8, 12, 16, 20]:
			n += "-"
		if i == 12:
			n += "4"
		elif i == 16:
			var r: int = (randi() % 16 & 0x3) | 0x8
			n += UUID_CHARS[r]
		else:
			n += UUID_CHARS[randi() % 16]
	var f: FileAccess = FileAccess.open("user://ap_uuid.txt", FileAccess.WRITE)
	print("Saved uuid to user://ap_uuid.txt")
	f.store_string(n)
	f.close()
	return n

func _send_connect() -> void:
	print("Sending Connect packet")
	var c: APWSClasses.Connect = APWSClasses.Connect.new()
	c.name = slot
	c.uuid = _get_cached_uuid()
	c.password = password
	c.slot_data = true
	c.tags.append_array(["Tracker", "NoText"])
	var packet: String = JSON.stringify([c.to_json()])
	print("Sending connect packet (len: %d)" % packet.length())
	var err: Error = _socket.send_text(packet)
	if err != OK:
		print("Failed to send connect packet (errno %d)" % err)

func _process(_delta: float) -> void:
	if not _connecting: return
	
	_socket.poll()
	
	var state: WebSocketPeer.State = _socket.get_ready_state()
	
	if state == WebSocketPeer.STATE_CONNECTING:
		if Time.get_ticks_msec() - _connect_start_time > WS_TIMEOUT_MS:
			print("Connection timed out.")
			_socket.close()
			_connecting = false
			connection_updated.emit(false)
	elif state == WebSocketPeer.STATE_OPEN:
		if not _connected:
			_connected = true
			connection_updated.emit(true)
		
		while _socket.get_available_packet_count() > 0:
			var packet: PackedByteArray = _socket.get_packet()
			if _socket.was_string_packet():
				var text: String = packet.get_string_from_utf8()
				if text.length() < 1000:
					print("Received data: %s" % text)
				else:
					print("Received data (len: %d)" % text.length())
				_process_packet(text)
			else:
				print("Received bytes data of size %d" % packet.size())
		
	elif state == WebSocketPeer.STATE_CLOSING:
		#ModLoaderLog.debug("Socket state closing", ArchipelagoMod.LOG_NAME)
		pass
	elif state == WebSocketPeer.STATE_CLOSED:
		print("Socket closed: errno %d: %s" % [_socket.get_close_code(), _socket.get_close_reason()])
		_connected = false
		_connecting = false
		connection_updated.emit(false)

func _process_packet(packet: String) -> void:
	var data: Array = JSON.parse_string(packet)
	for pack: Dictionary in data:
		match pack['cmd']:
			"RoomInfo":
				var r: APWSClasses.RoomInfo = APWSClasses.RoomInfo.from_json(pack)
				packet_room_info.emit(r)
			"ConnectionRefused":
				var r: APWSClasses.ConnectionRefused = APWSClasses.ConnectionRefused.new(pack)
				packet_connection_refused.emit(r)
			"Connected":
				var r: APWSClasses.Connected = APWSClasses.Connected.new(pack)
				packet_connected.emit(r)
			"LocationInfo":
				var r: APWSClasses.LocationInfo = APWSClasses.LocationInfo.new(pack)
				packet_location_info.emit(r)
			"ReceivedItems":
				var r: APWSClasses.ReceivedItems = APWSClasses.ReceivedItems.new(pack)
				packet_received_items.emit(r)
			#"DataPackage":
			#	var r: APWSClasses.DataPackage = APWSClasses.DataPackage.new(pack)
			#	packet_data_package_received.emit(r)
			"RoomUpdate":
				var r: APWSClasses.RoomUpdate = APWSClasses.RoomUpdate.new(pack)
				packet_room_update.emit(r)

func _on_packet_connection_refused(packet: APWSClasses.ConnectionRefused) -> void:
	var reason: String = "\n".join(packet.errors)
	print("Connection refused: %s" % reason)
	_socket.close()
	_connected = false
	#ArchipelagoMod.instance.ap_ws_connection_failure.emit(reason)

func _on_packet_connected(packet: APWSClasses.Connected) -> void:
	_player_id = packet.slot
	_players.assign(packet.players)
	_players.sort_custom(func(a:APWSClasses.NetworkPlayer,b:APWSClasses.NetworkPlayer) -> bool: return a.slot<b.slot)
	
	# NOTICE: 'packet.checked_locations' contains a list of location ids that we already collected
	# We can use this to skip over locations, or we can use a custom save file
	# Either one works
	
	#GetDataPackage
	#_send_get_datapackage(packet.slot_info)
	
	var cur_version: Version = Version.string(packet.slot_data['apworld_version'])
	
	if not cur_version.ge(lower_compatible) or not cur_version.lt(upper_compatible):
		#ArchipelagoMod.instance.ap_ws_connection_failure.emit("APWorld version '%s' is incompatible with current mod version." % packet.slot_data['apworld_version'])
		_socket.close()
		_connected = false
		return
	
	#ArchipelagoMod.instance.ap_ws_connected.emit()

func _manager_abort_connection(_reason: String) -> void:
	_socket.close(1008)
