extends Node
## Synchronizes active fish fight state snapshots (FIGHT_STATE / FIGHT_EVENT) and transmits throttled REEL_ACTION & DRAG_UPDATE inputs.

signal fight_state_updated(state_payload: Dictionary)
signal fight_event_triggered(event_name: String, payload: Dictionary)

const REEL_SEND_INTERVAL_SEC: float = 0.10 # 10 Hz controlled fight action send rate

var active_encounter_id: String = ""
var current_tension: float = 0.0
var current_stamina_ratio: float = 1.0
var current_distance_m: float = 15.0
var current_drag: float = 0.50
var current_rod_angle: float = 48.0
var current_rod_steer: float = 0.0 # -1.0 (left) .. +1.0 (right) counter-steer
var current_reel_rate: float = 0.0
var current_phase: String = "pump_and_reel"
var current_line_out_speed: float = 0.0
var current_rod_load_ratio: float = 0.3
var current_headshake: float = 0.0
var current_fish_pull_dir: float = 0.0
var current_counter_steer_good: bool = false
var current_tangle_risk: bool = false
var current_tackle_hint: String = ""
var can_land: bool = false
var is_fighting: bool = false

var _send_accum: float = 0.0
var _last_sent_reel: float = -1.0
var _last_sent_angle: float = -1.0
var _last_sent_steer: float = -9.0
var _last_sent_drag: float = -1.0


func _ready() -> void:
	NetworkManager.message_received.connect(_on_ws_message)
	RoomManager.room_left.connect(func(_r): reset_fight_state())


func reset_fight_state() -> void:
	is_fighting = false
	can_land = false
	active_encounter_id = ""
	current_tension = 0.0
	current_stamina_ratio = 1.0
	current_reel_rate = 0.0
	current_rod_angle = 48.0
	current_rod_steer = 0.0
	current_line_out_speed = 0.0
	current_headshake = 0.0
	current_fish_pull_dir = 0.0
	current_tangle_risk = false
	current_tackle_hint = ""
	_last_sent_reel = -1.0
	_last_sent_angle = -1.0
	_last_sent_steer = -9.0
	_last_sent_drag = -1.0
	HapticManager.reset_fight()


func set_local_fight_controls(reel_rate: float, rod_angle_deg: float, rod_steer: float = 0.0) -> void:
	current_reel_rate = clampf(reel_rate, 0.0, 1.0)
	current_rod_angle = clampf(rod_angle_deg, 12.0, 82.0)
	current_rod_steer = clampf(rod_steer, -1.0, 1.0)


func set_rod_steer(steer_axis: float) -> void:
	current_rod_steer = clampf(steer_axis, -1.0, 1.0)


func adjust_drag(delta_drag: float) -> void:
	set_drag(current_drag + delta_drag)


func set_drag(new_drag: float) -> void:
	current_drag = clampf(new_drag, 0.12, 0.95)
	if is_fighting and RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER:
		if absf(current_drag - _last_sent_drag) >= 0.025:
			_last_sent_drag = current_drag
			NetworkManager.send_message("DRAG_UPDATE", {
				"encounter_id": active_encounter_id,
				"drag": snappedf(current_drag, 0.01),
			})


func _process(delta: float) -> void:
	if not is_fighting or RoomManager.current_mode != RoomManager.GameMode.ONLINE_MULTIPLAYER:
		return
	_send_accum += delta
	if _send_accum >= REEL_SEND_INTERVAL_SEC:
		_send_accum = 0.0
		if absf(current_reel_rate - _last_sent_reel) > 0.02 or absf(current_rod_angle - _last_sent_angle) > 1.0 or absf(current_rod_steer - _last_sent_steer) > 0.05:
			NetworkManager.send_message("REEL_ACTION", {
				"encounter_id": active_encounter_id,
				"reel_rate": snappedf(current_reel_rate, 0.01),
				"rod_angle": snappedf(current_rod_angle, 0.5),
				"rod_steer": snappedf(current_rod_steer, 0.05),
			})
			_last_sent_reel = current_reel_rate
			_last_sent_angle = current_rod_angle
			_last_sent_steer = current_rod_steer


func _on_ws_message(msg_type: String, payload: Dictionary, _env: Dictionary) -> void:
	match msg_type:
		"HOOK_RESULT":
			if String(payload.get("player_id", "")) == AuthenticationManager.player_id:
				is_fighting = bool(payload.get("hooked", false))
				active_encounter_id = String(payload.get("encounter_id", ""))
				_last_sent_reel = -1.0
				_last_sent_steer = -9.0
		"FIGHT_STATE":
			is_fighting = true
			active_encounter_id = String(payload.get("encounter_id", active_encounter_id))
			current_tension = float(payload.get("tension", current_tension))
			current_stamina_ratio = float(payload.get("stamina_ratio", current_stamina_ratio))
			current_distance_m = float(payload.get("distance_m", current_distance_m))
			current_drag = float(payload.get("drag", current_drag))
			current_phase = String(payload.get("phase", current_phase))
			current_line_out_speed = float(payload.get("line_out_speed_mps", 0.0))
			current_rod_load_ratio = float(payload.get("rod_load_ratio", current_rod_load_ratio))
			current_headshake = float(payload.get("headshake_pulse", 0.0))
			if payload.has("fish_pull_axis"):
				current_fish_pull_dir = float(payload.get("fish_pull_axis", 0.0))
			else:
				var raw_pd = payload.get("fish_pull_dir", 0.0)
				if typeof(raw_pd) == TYPE_STRING:
					current_fish_pull_dir = -1.0 if String(raw_pd) == "left" else (1.0 if String(raw_pd) == "right" else 0.0)
				else:
					current_fish_pull_dir = float(raw_pd)
			current_counter_steer_good = bool(payload.get("counter_steer_good", false))
			current_tangle_risk = bool(payload.get("tangle_risk", false))
			current_tackle_hint = String(payload.get("tackle_hint", ""))
			can_land = bool(payload.get("can_land", false))
			var weight := float(HapticManager.TIER_KG.get(String(payload.get("size_tier", "medium")), 3.4))
			HapticManager.update_fight(current_tension, current_line_out_speed, current_headshake,
					current_rod_load_ratio, weight, current_phase, current_reel_rate, current_drag)
			fight_state_updated.emit(payload)
		"FIGHT_EVENT":
			var ev := String(payload.get("event", ""))
			if String(payload.get("player_id", "")) == AuthenticationManager.player_id and ev in ["line_snapped", "rod_snapped", "fish_escaped", "bite_missed", "line_retrieved"]:
				is_fighting = false
				can_land = false
				current_line_out_speed = 0.0
				HapticManager.reset_fight()
				if ev == "rod_snapped":
					InventoryController.fetch_inventory()
			fight_event_triggered.emit(ev, payload)
		"LANDING_RESULT":
			if String(payload.get("player_id", "")) == AuthenticationManager.player_id:
				is_fighting = false
				can_land = false
				current_line_out_speed = 0.0
