package websocket

import (
	"encoding/json"
	"time"
)

const (
	ProtocolVersion    = 1
	MaxFrameBytes      = 8192
	SendQueueCapacity  = 256
	WriteWaitTimeout   = 10 * time.Second
	PongReadTimeout    = 45 * time.Second
	PingTickerInterval = 20 * time.Second
)

// Whitelisted Client -> Server message types (arbitrary client event names are rejected).
const (
	MsgAuthenticate   = "AUTHENTICATE"
	MsgJoinRoom       = "JOIN_ROOM"
	MsgLeaveRoom      = "LEAVE_ROOM"
	MsgRoomReady      = "ROOM_READY"
	MsgStationAction  = "STATION_ACTION"
	MsgPlayerMove     = "PLAYER_MOVE"
	MsgPlayerRotate   = "PLAYER_ROTATE"
	MsgEquipState     = "EQUIP_STATE"
	MsgAttachBait     = "ATTACH_BAIT"
	MsgChumRequest    = "CHUM_REQUEST"
	MsgPlayerEmote    = "PLAYER_EMOTE"
	MsgCastRequest    = "CAST_REQUEST"
	MsgTwitchRequest  = "TWITCH_REQUEST"
	MsgCastCancel     = "CAST_CANCEL"
	MsgHookRequest    = "HOOK_REQUEST"
	MsgReelAction     = "REEL_ACTION"
	MsgDragUpdate     = "DRAG_UPDATE"
	MsgLandingRequest = "LANDING_REQUEST"
	MsgChatMessage    = "CHAT_MESSAGE"
	MsgPing           = "PING"
)

// Whitelisted Server -> Client message types.
const (
	MsgAuthenticated     = "AUTHENTICATED"
	MsgRoomJoined        = "ROOM_JOINED"
	MsgRoomSnapshot      = "ROOM_SNAPSHOT"
	MsgPlayerJoined      = "PLAYER_JOINED"
	MsgPlayerLeft        = "PLAYER_LEFT"
	MsgPlayerMoved       = "PLAYER_MOVED"
	MsgStationUpdated    = "STATION_UPDATED"
	MsgPlayerEmoted      = "PLAYER_EMOTED"
	MsgBaitAttached      = "BAIT_ATTACHED"
	MsgChumAccepted      = "CHUM_ACCEPTED"
	MsgCastAccepted      = "CAST_ACCEPTED"
	MsgTwitchAccepted    = "TWITCH_ACCEPTED"
	MsgFeedingCue        = "FEEDING_CUE"
	MsgBiteEvent         = "BITE_EVENT"
	MsgHookResult        = "HOOK_RESULT"
	MsgFightState        = "FIGHT_STATE"
	MsgFightEvent        = "FIGHT_EVENT"
	MsgLandingResult     = "LANDING_RESULT"
	MsgRuleViolation     = "RULE_VIOLATION"
	MsgPondAtmosphere    = "POND_ATMOSPHERE"
	MsgCatchAnnouncement = "CATCH_ANNOUNCEMENT"
	MsgLeaderboardUpdate = "LEADERBOARD_UPDATE"
	MsgTournamentState   = "TOURNAMENT_STATE"
	MsgChatReceived      = "CHAT_RECEIVED"
	MsgInvitationRecv    = "INVITATION_RECEIVED"
	MsgError             = "ERROR"
	MsgPong              = "PONG"
)

var allowedClientMessages = map[string]bool{
	MsgAuthenticate:   true,
	MsgJoinRoom:       true,
	MsgLeaveRoom:      true,
	MsgRoomReady:      true,
	MsgStationAction:  true,
	MsgPlayerMove:     true,
	MsgPlayerRotate:   true,
	MsgEquipState:     true,
	MsgAttachBait:     true,
	MsgChumRequest:    true,
	MsgPlayerEmote:    true,
	MsgCastRequest:    true,
	MsgCastCancel:     true,
	MsgHookRequest:    true,
	MsgReelAction:     true,
	MsgDragUpdate:     true,
	MsgLandingRequest: true,
	MsgChatMessage:    true,
	MsgPing:           true,
}

func IsAllowedClientMessage(msgType string) bool {
	return allowedClientMessages[msgType]
}

type InboundEnvelope struct {
	Version  int             `json:"v"`
	Type     string          `json:"type"`
	ReqID    string          `json:"req_id,omitempty"`
	RoomID   string          `json:"room_id,omitempty"`
	PlayerID string          `json:"player_id,omitempty"` // Ignored/overwritten by server authority
	Seq      uint64          `json:"seq,omitempty"`
	TS       int64           `json:"ts"`
	Payload  json.RawMessage `json:"payload"`
}

type OutboundEnvelope struct {
	Version  int    `json:"v"`
	Type     string `json:"type"`
	ReqID    string `json:"req_id,omitempty"`
	RoomID   string `json:"room_id,omitempty"`
	PlayerID string `json:"player_id,omitempty"`
	Seq      uint64 `json:"seq,omitempty"`
	TS       int64  `json:"ts"`
	Payload  any    `json:"payload"`
}

type AuthenticatePayload struct {
	Token         string `json:"token"`
	ClientVersion string `json:"client_version"`
	ResumeToken   string `json:"resume_token,omitempty"`
}

type JoinRoomPayload struct {
	Mode        string `json:"mode"`      // "quickplay" | "direct" | "code"
	RoomType    string `json:"room_type"` // "public" | "private" | "tournament" | "casual"
	PondID      string `json:"pond_id"`   // e.g. "pond_subang"
	RoomID      string `json:"room_id"`   // for mode == "direct"
	EventID     string `json:"event_id,omitempty"`
	InviteCode  string `json:"invite_code"`
	Password    string `json:"password"`
	ResumeToken string `json:"resume_token,omitempty"`
}

type StationActionPayload struct {
	Action    string `json:"action"` // "sit" | "stand" | "draw" | "set_time" | "rotate_lapaks"
	StationID int    `json:"station_id"`
	TimeOfDay string `json:"time_of_day,omitempty"` // "day" | "dusk" | "night"
}

type PlayerMovePayload struct {
	X    float64 `json:"x"`
	Y    float64 `json:"y"`
	Z    float64 `json:"z"`
	Yaw  float64 `json:"yaw"`
	Anim string  `json:"anim"`
	DT   float64 `json:"dt"`
}

type PlayerRotatePayload struct {
	Yaw  float64 `json:"yaw"`
	Anim string  `json:"anim"`
}

type EquipStatePayload struct {
	RodEquipped       bool   `json:"rod_equipped"`
	RodID             string `json:"rod_id,omitempty"`
	CharacterSkin     string `json:"character_skin,omitempty"`
	HatCosmetic       string `json:"hat_cosmetic,omitempty"`
	StarlightCosmetic string `json:"starlight_cosmetic,omitempty"`
}

type AttachBaitPayload struct {
	BaitID   string `json:"bait_id"`
	BaitSize string `json:"bait_size,omitempty"` // "small" | "medium" | "large"
}

type ChumRequestPayload struct {
	Power float64 `json:"power"`
	DirX  float64 `json:"dir_x"`
	DirZ  float64 `json:"dir_z"`
}

type PlayerEmotePayload struct {
	EmoteID string `json:"emote_id"`
}

type CastRequestPayload struct {
	StandingCast bool    `json:"standing_cast,omitempty"`
	RigType      string  `json:"rig_type,omitempty"`      // "float" | "glosor"
	DepthSetting string  `json:"depth_setting,omitempty"` // "shallow" | "mid" | "bottom"
	Power        float64 `json:"power"`
	DirX         float64 `json:"dir_x"`
	DirZ         float64 `json:"dir_z"`
	Distance     float64 `json:"distance"`
	AngleDeg     float64 `json:"angle_deg,omitempty"`
}

type HookRequestPayload struct {
	EncounterID string `json:"encounter_id"`
}

type ReelActionPayload struct {
	EncounterID string  `json:"encounter_id"`
	ReelRate    float64 `json:"reel_rate"`
	RodAngle    float64 `json:"rod_angle"`
	RodSteer    float64 `json:"rod_steer,omitempty"` // -1.0 (left) .. +1.0 (right) counter-steer
}

type DragUpdatePayload struct {
	EncounterID string  `json:"encounter_id"`
	Drag        float64 `json:"drag"`
}

type LandingRequestPayload struct {
	EncounterID string `json:"encounter_id"`
}

type ChatMessagePayload struct {
	Channel        string `json:"channel"` // "room" | "whisper"
	TargetPlayerID string `json:"target_player_id,omitempty"`
	Message        string `json:"message"`
}

type PingPayload struct {
	ClientTS int64 `json:"client_ts"`
}
