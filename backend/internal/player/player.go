package player

import (
	"math"
	"time"
)

const MaxStationsPerPond = 50

type AnimState string

const (
	AnimIdle      AnimState = "idle"
	AnimWalk      AnimState = "walk"
	AnimSit       AnimState = "sit"
	AnimEquipRod  AnimState = "equip_rod"
	AnimCast      AnimState = "cast"
	AnimReel      AnimState = "reel"
	AnimFight     AnimState = "fight"
	AnimLand      AnimState = "land"
	AnimCelebrate AnimState = "celebrate"
	AnimEmote     AnimState = "emote"
)

type FishingState string

const (
	FishingIdle     FishingState = "idle"
	FishingSeated   FishingState = "seated"
	FishingCasting  FishingState = "casting"
	FishingWaiting  FishingState = "waiting_bite"
	FishingBiting   FishingState = "biting"
	FishingFighting FishingState = "fighting"
	FishingLanding  FishingState = "landing"
)

type Appearance struct {
	AvatarID          string `json:"avatar_id"`
	CharacterSkin     string `json:"character_skin"`
	HatCosmetic       string `json:"hat_cosmetic"`
	StarlightCosmetic string `json:"starlight_cosmetic,omitempty"`
	Gender            string `json:"gender,omitempty"`
	Hairstyle         string `json:"hairstyle,omitempty"`
	HairColor         string `json:"hair_color,omitempty"`
	SkinTone          string `json:"skin_tone,omitempty"`
	WearCap           *bool  `json:"wear_cap,omitempty"`
}

type EquipmentConfig struct {
	RodID  string `json:"rod_id"`
	ReelID string `json:"reel_id"`
	LineID string `json:"line_id"`
	HookID string `json:"hook_id"`
	BaitID string `json:"bait_id,omitempty"`
}

type Transform struct {
	X   float64 `json:"x"`
	Y   float64 `json:"y"`
	Z   float64 `json:"z"`
	Yaw float64 `json:"yaw"`
}

// RoomPlayer holds authoritative runtime state of a connected (or grace-period disconnected) player in a pond room.
type RoomPlayer struct {
	PlayerID          string          `json:"player_id"`
	DisplayName       string          `json:"display_name"`
	ClanTag           string          `json:"clan_tag,omitempty"`
	VIPTier           int             `json:"vip_tier,omitempty"`
	VIPActive         bool            `json:"vip_active,omitempty"`
	Appearance        Appearance      `json:"appearance"`
	Equipment         EquipmentConfig `json:"equipment"`
	StationID         int             `json:"station_id"` // 0 = walking free; 1..50 = assigned lapak
	Transform         Transform       `json:"transform"`
	AnimState         AnimState       `json:"anim_state"`
	FishingState      FishingState    `json:"fishing_state"`
	RodEquipped       bool            `json:"rod_equipped"`
	HookBaited        bool            `json:"hook_baited"`
	BaitedItemID      string          `json:"baited_item_id,omitempty"`
	BaitedSize        string          `json:"baited_size,omitempty"`
	RuleStrikes       int             `json:"rule_strikes,omitempty"`
	Disqualified      bool            `json:"disqualified,omitempty"`
	StandingCast      bool            `json:"standing_cast,omitempty"`
	RigType           string          `json:"rig_type,omitempty"`
	DepthSetting      string          `json:"depth_setting,omitempty"`
	HasActiveBobber   bool            `json:"has_bobber,omitempty"`
	BobberX           float64         `json:"bobber_x,omitempty"`
	BobberZ           float64         `json:"bobber_z,omitempty"`
	LastSpotX         float64         `json:"-"`
	LastSpotZ         float64         `json:"-"`
	HasLastSpot       bool            `json:"-"`
	ScentPlume        float64         `json:"scent_plume,omitempty"`
	ChumUsedCount     int             `json:"chum_used_count,omitempty"`
	LastCatchSpecies  string          `json:"last_catch_species,omitempty"`
	LastCatchWeightKg float64         `json:"last_catch_weight_kg,omitempty"`
	SessionCatchCount int             `json:"session_catch_count,omitempty"`
	Connected         bool            `json:"connected"`
	LastInputSeq      uint64          `json:"last_input_seq"`
	JoinedAt          time.Time       `json:"joined_at"`
	LastMoveAt        time.Time       `json:"-"`
	LastChumAt        time.Time       `json:"-"`
	LastEmoteAt       time.Time       `json:"-"`
	LastChatAt        time.Time       `json:"-"`
	DisconnectedAt    time.Time       `json:"-"`
	ResumeTokenHash   string          `json:"-"`
}

// PublicSnapshot produces a compact network representation without internal tokens or private fields.
type PublicSnapshot struct {
	PlayerID          string          `json:"player_id"`
	DisplayName       string          `json:"display_name"`
	ClanTag           string          `json:"clan_tag,omitempty"`
	VIPTier           int             `json:"vip_tier,omitempty"`
	Appearance        Appearance      `json:"appearance"`
	Equipment         EquipmentConfig `json:"equipment"`
	StationID         int             `json:"station_id"`
	X                 float64         `json:"x"`
	Y                 float64         `json:"y"`
	Z                 float64         `json:"z"`
	Yaw               float64         `json:"yaw"`
	AnimState         AnimState       `json:"anim_state"`
	FishingState      FishingState    `json:"fishing_state"`
	RodEquipped       bool            `json:"rod_equipped"`
	HookBaited        bool            `json:"hook_baited"`
	BaitedItemID      string          `json:"baited_item_id,omitempty"`
	Disqualified      bool            `json:"disqualified,omitempty"`
	StandingCast      bool            `json:"standing_cast,omitempty"`
	RigType           string          `json:"rig_type,omitempty"`
	DepthSetting      string          `json:"depth_setting,omitempty"`
	HasActiveBobber   bool            `json:"has_bobber,omitempty"`
	BobberX           float64         `json:"bobber_x,omitempty"`
	BobberZ           float64         `json:"bobber_z,omitempty"`
	ScentPlume        float64         `json:"scent_plume,omitempty"`
	ChumUsedCount     int             `json:"chum_used_count,omitempty"`
	LastCatchSpecies  string          `json:"last_catch_species,omitempty"`
	LastCatchWeightKg float64         `json:"last_catch_weight_kg,omitempty"`
	SessionCatchCount int             `json:"session_catch_count,omitempty"`
	Connected         bool            `json:"connected"`
}

func (p *RoomPlayer) Snapshot() PublicSnapshot {
	return PublicSnapshot{
		PlayerID:          p.PlayerID,
		DisplayName:       p.DisplayName,
		ClanTag:           p.ClanTag,
		VIPTier:           p.VIPTier,
		Appearance:        p.Appearance,
		Equipment:         p.Equipment,
		StationID:         p.StationID,
		X:                 round3(p.Transform.X),
		Y:                 round3(p.Transform.Y),
		Z:                 round3(p.Transform.Z),
		Yaw:               round3(p.Transform.Yaw),
		AnimState:         p.AnimState,
		FishingState:      p.FishingState,
		RodEquipped:       p.RodEquipped,
		HookBaited:        p.HookBaited,
		BaitedItemID:      p.BaitedItemID,
		Disqualified:      p.Disqualified,
		StandingCast:      p.StandingCast,
		RigType:           p.RigType,
		DepthSetting:      p.DepthSetting,
		HasActiveBobber:   p.HasActiveBobber,
		BobberX:           round3(p.BobberX),
		BobberZ:           round3(p.BobberZ),
		ScentPlume:        round3(p.ScentPlume),
		ChumUsedCount:     p.ChumUsedCount,
		LastCatchSpecies:  p.LastCatchSpecies,
		LastCatchWeightKg: round3(p.LastCatchWeightKg),
		SessionCatchCount: p.SessionCatchCount,
		Connected:         p.Connected,
	}
}

// StationTransform returns the authoritative 3D position and water-facing Yaw for Lapak 1..50.
// Lapak 1..25 sit along the North bank (Z = -13.4, facing South +Z => Yaw = 0).
// Lapak 26..50 sit along the South bank (Z = +13.4, facing North -Z => Yaw = pi).
func StationTransform(stationID int) (Transform, bool) {
	if stationID < 1 || stationID > MaxStationsPerPond {
		return Transform{}, false
	}
	const spacing = 2.2 // 25 stations spanning [-26.4 .. +26.4]
	if stationID <= 25 {
		idx := float64(stationID - 1)
		x := -26.4 + idx*spacing
		return Transform{X: round3(x), Y: 0, Z: -13.4, Yaw: 0.0}, true
	}
	idx := float64(stationID - 26)
	x := 26.4 - idx*spacing
	return Transform{X: round3(x), Y: 0, Z: 13.4, Yaw: round3(math.Pi)}, true
}

// SpawnWalkwayTransform assigns an unobstructed walkway spawn coordinate along the West/South promenade.
func SpawnWalkwayTransform(slotIndex int) Transform {
	offset := float64(slotIndex%25) * 2.1
	if (slotIndex/25)%2 == 0 {
		return Transform{X: round3(-25.0 + offset), Y: 0, Z: -16.8, Yaw: 0.0}
	}
	return Transform{X: round3(-25.0 + offset), Y: 0, Z: 16.8, Yaw: round3(math.Pi)}
}

var allowedAnims = map[AnimState]bool{
	AnimIdle:      true,
	AnimWalk:      true,
	AnimSit:       true,
	AnimEquipRod:  true,
	AnimCelebrate: true,
	AnimEmote:     true,
}

func SanitizeClientAnim(a string, seated bool) AnimState {
	if seated {
		return AnimSit
	}
	st := AnimState(a)
	if allowedAnims[st] && st != AnimSit {
		return st
	}
	return AnimIdle
}

func round3(v float64) float64 {
	return math.Round(v*1000) / 1000
}
