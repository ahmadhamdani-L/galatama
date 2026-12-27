package websocket

import (
	"encoding/json"
	"testing"
)

func TestProtocolWhitelistAndEnvelope(t *testing.T) {
	allowed := []string{
		MsgAuthenticate, MsgJoinRoom, MsgLeaveRoom, MsgStationAction,
		MsgPlayerMove, MsgAttachBait, MsgChumRequest, MsgCastRequest,
		MsgHookRequest, MsgReelAction, MsgDragUpdate, MsgLandingRequest,
		MsgChatMessage, MsgPing,
	}
	for _, m := range allowed {
		if !IsAllowedClientMessage(m) {
			t.Fatalf("expected %s to be whitelisted", m)
		}
	}
	forbidden := []string{"GIVE_GOLD", "SET_FISH_WEIGHT", "ADMIN_BAN", "TOURNAMENT_STATE", ""}
	for _, f := range forbidden {
		if IsAllowedClientMessage(f) {
			t.Fatalf("arbitrary or server-only event %q must NOT be allowed from client", f)
		}
	}

	raw, err := json.Marshal(OutboundEnvelope{
		Version: ProtocolVersion,
		Type:    MsgAuthenticated,
		Payload: map[string]any{"ok": true},
	})
	if err != nil {
		t.Fatalf("marshal envelope: %v", err)
	}
	var in InboundEnvelope
	if err := json.Unmarshal(raw, &in); err != nil {
		t.Fatalf("unmarshal envelope: %v", err)
	}
	if in.Version != ProtocolVersion || in.Type != MsgAuthenticated {
		t.Fatalf("envelope round-trip mismatch: %+v", in)
	}
}
