extends Node
## Multiplayer local (Wi-Fi / LAN): ENet + descoberta de salas por broadcast UDP (autoload "Net").

signal lobby_changed
signal hosts_changed
signal joined
signal failed(msg: String)
signal peer_left(peer_id: int)

const PORT := 24680
const DISCOVERY_PORT := 24681
const MAX_CLIENTS := 9
const MAGIC := "strikego"

var lobby := {}  # peer_id -> {"name": String, "team": int}
var found_hosts := {}  # ip -> {"name": String, "players": int, "t": float}
var ready_peers: Array[int] = []
var in_match := false
var room_settings := {"team_size": 5, "difficulty": 1, "rounds_to_win": 5, "map": 0}

var _bcast: PacketPeerUDP
var _listen: PacketPeerUDP
var _bcast_t := 0.0
var _clock := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func is_online() -> bool:
	var p := multiplayer.multiplayer_peer
	return p != null and not (p is OfflineMultiplayerPeer)


func is_host() -> bool:
	return is_online() and multiplayer.is_server()


func local_ips() -> Array:
	var out := []
	for ip in IP.get_local_addresses():
		var s := str(ip)
		if s.begins_with("192.168.") or s.begins_with("10.") or s.begins_with("172."):
			out.append(s)
	return out


# ------------------------------------------------------------------ host / join
func host_room() -> Error:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_CLIENTS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	in_match = false
	ready_peers.clear()
	room_settings = {"team_size": Game.team_size, "difficulty": Game.difficulty, "rounds_to_win": Game.rounds_to_win,
		"map": maxi(MapData.IDS.find(Game.map_id), 0)}
	lobby = {1: {"name": Game.player_name, "team": Game.TEAM_ATK}}
	_bcast = PacketPeerUDP.new()
	_bcast.set_broadcast_enabled(true)
	_bcast.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	lobby_changed.emit()
	return OK


func join_room(ip: String) -> Error:
	close()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	in_match = false
	return OK


func close() -> void:
	stop_discovery()
	if _bcast:
		_bcast.close()
		_bcast = null
	if is_online():
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	lobby.clear()
	ready_peers.clear()
	in_match = false


func start_discovery() -> void:
	stop_discovery()
	found_hosts.clear()
	_listen = PacketPeerUDP.new()
	if _listen.bind(DISCOVERY_PORT) != OK:
		_listen = null


func stop_discovery() -> void:
	if _listen:
		_listen.close()
		_listen = null


func _process(delta: float) -> void:
	_clock += delta
	if _bcast and is_host() and not in_match:
		_bcast_t -= delta
		if _bcast_t <= 0.0:
			_bcast_t = 1.0
			var msg := JSON.stringify({"g": MAGIC, "name": Game.player_name, "players": lobby.size()})
			_bcast.put_packet(msg.to_utf8_buffer())
	if _listen:
		var changed := false
		while _listen.get_available_packet_count() > 0:
			var pkt := _listen.get_packet()
			var ip := _listen.get_packet_ip()
			var data = JSON.parse_string(pkt.get_string_from_utf8())
			if data is Dictionary and data.get("g", "") == MAGIC:
				found_hosts[ip] = {"name": str(data.get("name", "?")), "players": int(data.get("players", 1)), "t": _clock}
				changed = true
		for ip in found_hosts.keys():
			if _clock - float(found_hosts[ip]["t"]) > 4.0:
				found_hosts.erase(ip)
				changed = true
		if changed:
			hosts_changed.emit()


# ------------------------------------------------------------------ callbacks
func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	ready_peers.erase(id)
	if lobby.has(id):
		lobby.erase(id)
		if not in_match:
			_sync_lobby()
	peer_left.emit(id)


func _on_connected() -> void:
	_register.rpc_id(1, Game.player_name)


func _on_connection_failed() -> void:
	close()
	failed.emit("Nao foi possivel conectar a sala.")


func _on_server_disconnected() -> void:
	var was_match := in_match
	close()
	if was_match:
		Game.go_to_menu("O anfitriao saiu da partida.")
	else:
		failed.emit("A sala foi fechada.")


# ------------------------------------------------------------------ lobby RPCs
@rpc("any_peer", "reliable")
func _register(pname: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if in_match:
		_rejected.rpc_id(id, "Partida em andamento.")
		return
	if lobby.size() >= Game.team_size * 2 or lobby.size() >= MAX_CLIENTS + 1:
		_rejected.rpc_id(id, "Sala cheia.")
		return
	var counts := [0, 0]
	for p in lobby.values():
		counts[int(p["team"])] += 1
	var team := 0 if counts[0] <= counts[1] else 1
	lobby[id] = {"name": pname.strip_edges().substr(0, 14), "team": team}
	_sync_lobby()


@rpc("authority", "reliable")
func _rejected(msg: String) -> void:
	close()
	failed.emit(msg)


func _sync_lobby() -> void:
	_lobby_update.rpc(lobby, room_settings)


@rpc("authority", "call_local", "reliable")
func _lobby_update(data: Dictionary, settings: Dictionary) -> void:
	var first := lobby.is_empty() and not multiplayer.is_server()
	lobby = data
	room_settings = settings
	lobby_changed.emit()
	if first:
		joined.emit()


func request_team_swap() -> void:
	if multiplayer.is_server():
		_do_swap(1)
	else:
		_req_swap.rpc_id(1)


@rpc("any_peer", "reliable")
func _req_swap() -> void:
	if multiplayer.is_server():
		_do_swap(multiplayer.get_remote_sender_id())


func _do_swap(id: int) -> void:
	if not lobby.has(id):
		return
	var t := 1 - int(lobby[id]["team"])
	var count := 0
	for p in lobby.values():
		if int(p["team"]) == t:
			count += 1
	if count >= int(room_settings["team_size"]):
		return
	lobby[id]["team"] = t
	_sync_lobby()


func set_room_setting(key: String, value: int) -> void:
	if not is_host():
		return
	room_settings[key] = value
	_sync_lobby()


func host_start_match() -> void:
	if not is_host():
		return
	var humans := []
	var ids := lobby.keys()
	ids.sort()
	for id in ids:
		humans.append({"peer_id": id, "name": lobby[id]["name"], "team": lobby[id]["team"]})
	var cfg := Game.make_config()
	cfg["team_size"] = int(room_settings["team_size"])
	cfg["difficulty"] = int(room_settings["difficulty"])
	cfg["rounds_to_win"] = int(room_settings["rounds_to_win"])
	cfg["map"] = MapData.IDS[clampi(int(room_settings.get("map", 0)), 0, MapData.IDS.size() - 1)]
	var roster := Game.build_roster(humans, int(cfg["team_size"]))
	in_match = true
	ready_peers.clear()
	_start_match.rpc(cfg, roster)


@rpc("authority", "call_local", "reliable")
func _start_match(cfg: Dictionary, roster: Array) -> void:
	in_match = true
	Game.config = cfg
	Game.roster = roster
	get_tree().change_scene_to_file("res://scenes/match.tscn")


func send_ready() -> void:
	if is_online() and not multiplayer.is_server():
		_client_ready.rpc_id(1)


@rpc("any_peer", "reliable")
func _client_ready() -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and not ready_peers.has(id):
		ready_peers.append(id)


## Volta ao lobby (anfitriao) apos o fim da partida.
func back_to_lobby() -> void:
	if not is_host():
		return
	in_match = false
	ready_peers.clear()
	_to_lobby.rpc()


@rpc("authority", "call_local", "reliable")
func _to_lobby() -> void:
	in_match = false
	Game.last_message = "__lobby__"
	get_tree().change_scene_to_file("res://scenes/menu.tscn")
