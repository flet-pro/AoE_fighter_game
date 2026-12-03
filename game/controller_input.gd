extends Node

const KICK = 1
const BACKSTEP = 2
const DODGE = 4
const PUNCH = 8
const JUMP = 16
const BUTTONS = 15
const TIMEOUT_MS = 250
const MAX_PACKETS_PER_TICK = 64

var receiver = PacketPeerUDP.new()
var last_packet_ms = -1
var sender_port = -1
var last_sequence = -1
var ready_players = [false, false]
var directions = [0, 0]
var held_actions = [0, 0]
var pressed_actions = [0, 0]

func _ready() -> void:
	if receiver.listen(42424, "127.0.0.1", 4096) != OK:
		push_warning("Could not open the local Uno controller input port.")
		set_physics_process(false)

func _physics_process(_delta: float) -> void:
	pressed_actions = [0, 0]
	var now = OS.get_ticks_msec()
	if last_packet_ms >= 0 and now - last_packet_ms >= TIMEOUT_MS:
		_reset_stream()

	for _index in range(MAX_PACKETS_PER_TICK):
		if receiver.get_available_packet_count() == 0:
			break
		var packet = receiver.get_packet()
		if packet.size() != 9 or packet[0] != 1 or packet[8] > 3:
			continue
		if packet[4] > BUTTONS or packet[7] > BUTTONS:
			continue
		var port = receiver.get_packet_port()
		if port != sender_port:
			_reset_stream()
			sender_port = port
		var sequence = packet[1]
		if last_sequence >= 0:
			var step = (sequence - last_sequence + 256) % 256
			if step == 0 or step >= 128:
				continue
		last_sequence = sequence
		last_packet_ms = now
		_update_player(0, packet[2], packet[3], packet[4], (packet[8] & 1) != 0)
		_update_player(1, packet[5], packet[6], packet[7], (packet[8] & 2) != 0)

func _update_player(player: int, x: int, y: int, buttons: int, connected: bool) -> void:
	if not connected:
		_clear_player(player)
		return
	if not ready_players[player]:
		ready_players[player] = _axis(x) == 0 and _axis(y) == 0 and buttons == 0
		return
	var actions = buttons | (JUMP if _axis(y) < 0 else 0)
	directions[player] = _axis(x)
	pressed_actions[player] |= actions & ~held_actions[player]
	held_actions[player] = actions

func _axis(value: int) -> int:
	if value < 96:
		return -1
	return 1 if value > 160 else 0

func _clear_player(player: int) -> void:
	ready_players[player] = false
	directions[player] = 0
	held_actions[player] = 0
	pressed_actions[player] = 0

func _reset_stream() -> void:
	last_packet_ms = -1
	last_sequence = -1
	sender_port = -1
	_clear_player(0)
	_clear_player(1)

func horizontal(player: int) -> int:
	return directions[player] if player in [0, 1] else 0

func just_pressed(player: int, action: int) -> bool:
	return player in [0, 1] and (pressed_actions[player] & action) != 0

func clear_presses() -> void:
	pressed_actions = [0, 0]
