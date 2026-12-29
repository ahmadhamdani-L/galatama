package server

import (
	"crypto/rand"
	"encoding/hex"
	"errors"
	"net/http"
	"strings"

	"galatama/backend/internal/auth"
	"galatama/backend/internal/database"
	"galatama/backend/internal/matchmaking"
	"galatama/backend/internal/room"
)

func isValidTradeItemType(t string) bool {
	return t == "bait_ingredient" || t == "prepared_bait"
}

func (inst *Instance) canExchangeBaitWith(r *http.Request, userA, userB string) (bool, error) {
	if userA == userB || strings.TrimSpace(userB) == "" {
		return false, nil
	}
	blocked, err := inst.Store.IsBlockedBetween(r.Context(), userA, userB)
	if err != nil || blocked {
		return false, err
	}
	// Allowed if accepted friends
	rels, err := inst.Store.ListFriendRelations(r.Context(), userA)
	if err == nil {
		for _, rel := range rels {
			if rel.FriendUserID == userB && rel.Status == "accepted" {
				return true, nil
			}
		}
	}
	// Or members of the same clan
	clanA, _, errA := inst.Store.GetPlayerClan(r.Context(), userA)
	clanB, _, errB := inst.Store.GetPlayerClan(r.Context(), userB)
	if errA == nil && errB == nil && clanA != nil && clanB != nil && clanA.ID == clanB.ID {
		return true, nil
	}
	return false, nil
}

// POST /api/v1/social/bait-gift
func (inst *Instance) handleGiftBait(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	ts, ok := inst.Store.(database.BaitTradeStore)
	if !ok {
		writeError(w, http.StatusNotImplemented, "ERR_UNSUPPORTED", "bait trade store unavailable")
		return
	}
	var req struct {
		TargetUserID string `json:"target_user_id"`
		ItemType     string `json:"item_type"`
		ItemID       string `json:"item_id"`
		Quantity     int    `json:"quantity"`
		Note         string `json:"note"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	if req.ItemType == "" {
		req.ItemType = "bait_ingredient"
	}
	if !isValidTradeItemType(req.ItemType) || strings.TrimSpace(req.ItemID) == "" || req.Quantity < 1 || req.Quantity > 20 {
		writeError(w, http.StatusBadRequest, "ERR_INVALID_TRADE", "invalid item_type, item_id, or quantity (1-20)")
		return
	}
	allowed, err := inst.canExchangeBaitWith(r, claims.Subject, strings.TrimSpace(req.TargetUserID))
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_DB", err.Error())
		return
	}
	if !allowed {
		writeError(w, http.StatusForbidden, "ERR_NOT_FRIEND_OR_CLAN", "hanya dapat mengirim umpan ke teman atau anggota satu klan")
		return
	}
	rec, err := ts.GiftBaitAtomic(r.Context(), claims.Subject, strings.TrimSpace(req.TargetUserID), req.ItemType, strings.TrimSpace(req.ItemID), req.Quantity, req.Note)
	if err != nil {
		if errors.Is(err, database.ErrInsufficientFunds) {
			writeError(w, http.StatusBadRequest, "ERR_INSUFFICIENT_BAIT", "stok umpan tidak mencukupi untuk dikirim")
			return
		}
		if errors.Is(err, database.ErrNotFound) {
			writeError(w, http.StatusNotFound, "ERR_NOT_FOUND", "penerima tidak ditemukan")
			return
		}
		writeError(w, http.StatusBadRequest, "ERR_GIFT_FAILED", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"trade": rec})
}

// POST /api/v1/social/bait-trade
func (inst *Instance) handleCreateBaitBarter(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	ts, ok := inst.Store.(database.BaitTradeStore)
	if !ok {
		writeError(w, http.StatusNotImplemented, "ERR_UNSUPPORTED", "bait trade store unavailable")
		return
	}
	var req struct {
		TargetUserID    string `json:"target_user_id"`
		OfferItemType   string `json:"offer_item_type"`
		OfferItemID     string `json:"offer_item_id"`
		OfferQty        int    `json:"offer_qty"`
		RequestItemType string `json:"request_item_type"`
		RequestItemID   string `json:"request_item_id"`
		RequestQty      int    `json:"request_qty"`
		Note            string `json:"note"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	if req.OfferItemType == "" {
		req.OfferItemType = "bait_ingredient"
	}
	if req.RequestItemType == "" {
		req.RequestItemType = "bait_ingredient"
	}
	if !isValidTradeItemType(req.OfferItemType) || !isValidTradeItemType(req.RequestItemType) ||
		strings.TrimSpace(req.OfferItemID) == "" || strings.TrimSpace(req.RequestItemID) == "" ||
		req.OfferQty < 1 || req.OfferQty > 20 || req.RequestQty < 1 || req.RequestQty > 20 {
		writeError(w, http.StatusBadRequest, "ERR_INVALID_TRADE", "invalid barter items or quantities (1-20)")
		return
	}
	allowed, err := inst.canExchangeBaitWith(r, claims.Subject, strings.TrimSpace(req.TargetUserID))
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_DB", err.Error())
		return
	}
	if !allowed {
		writeError(w, http.StatusForbidden, "ERR_NOT_FRIEND_OR_CLAN", "barter hanya tersedia untuk teman atau anggota satu klan")
		return
	}
	rec, err := ts.CreateBaitBarterAtomic(
		r.Context(),
		claims.Subject,
		strings.TrimSpace(req.TargetUserID),
		req.OfferItemType, strings.TrimSpace(req.OfferItemID), req.OfferQty,
		req.RequestItemType, strings.TrimSpace(req.RequestItemID), req.RequestQty,
		req.Note,
	)
	if err != nil {
		if errors.Is(err, database.ErrInsufficientFunds) {
			writeError(w, http.StatusBadRequest, "ERR_INSUFFICIENT_BAIT", "stok umpan yang ditawarkan tidak mencukupi")
			return
		}
		writeError(w, http.StatusBadRequest, "ERR_BARTER_FAILED", err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{"trade": rec})
}

// GET /api/v1/social/bait-trades
func (inst *Instance) handleListBaitTrades(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	ts, ok := inst.Store.(database.BaitTradeStore)
	if !ok {
		writeJSON(w, http.StatusOK, map[string]any{"trades": []any{}})
		return
	}
	trades, err := ts.ListBaitTradesForUser(r.Context(), claims.Subject, 30)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_DB", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"trades": trades})
}

// POST /api/v1/social/bait-trade/{id}/accept
func (inst *Instance) handleAcceptBaitBarter(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	ts, ok := inst.Store.(database.BaitTradeStore)
	if !ok {
		writeError(w, http.StatusNotImplemented, "ERR_UNSUPPORTED", "bait trade store unavailable")
		return
	}
	tid := strings.TrimSpace(r.PathValue("id"))
	rec, err := ts.AcceptBaitBarterAtomic(r.Context(), tid, claims.Subject)
	if err != nil {
		if errors.Is(err, database.ErrNotFound) {
			writeError(w, http.StatusNotFound, "ERR_NOT_FOUND", "barter tidak ditemukan")
			return
		}
		if errors.Is(err, database.ErrInsufficientFunds) {
			writeError(w, http.StatusBadRequest, "ERR_INSUFFICIENT_BAIT", "stok umpan yang diminta tidak mencukupi")
			return
		}
		if errors.Is(err, database.ErrConflict) {
			writeError(w, http.StatusConflict, "ERR_TRADE_CONFLICT", "barter sudah diselesaikan atau bukan untuk Anda")
			return
		}
		writeError(w, http.StatusBadRequest, "ERR_BARTER_ACCEPT", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"trade": rec})
}

// POST /api/v1/social/bait-trade/{id}/decline
func (inst *Instance) handleDeclineBaitBarter(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	ts, ok := inst.Store.(database.BaitTradeStore)
	if !ok {
		writeError(w, http.StatusNotImplemented, "ERR_UNSUPPORTED", "bait trade store unavailable")
		return
	}
	tid := strings.TrimSpace(r.PathValue("id"))
	rec, err := ts.DeclineBaitBarterAtomic(r.Context(), tid, claims.Subject)
	if err != nil {
		if errors.Is(err, database.ErrNotFound) {
			writeError(w, http.StatusNotFound, "ERR_NOT_FOUND", "barter tidak ditemukan")
			return
		}
		if errors.Is(err, database.ErrConflict) {
			writeError(w, http.StatusConflict, "ERR_TRADE_CONFLICT", "barter sudah tidak aktif")
			return
		}
		writeError(w, http.StatusBadRequest, "ERR_BARTER_DECLINE", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"trade": rec})
}

// GET /api/v1/clans/war/matches
func (inst *Instance) handleListClanWarMatches(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{
		"matches": inst.Matchmaking.ListClanWarRooms(),
	})
}

// POST /api/v1/clans/war/match
func (inst *Instance) handleCreateClanWarMatch(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	myClan, _, err := inst.Clan.GetPlayerClan(r.Context(), claims.Subject)
	if err != nil || myClan == nil {
		writeError(w, http.StatusForbidden, "ERR_CLAN_REQUIRED", room.ErrClanRequired.Error())
		return
	}
	var req struct {
		PondID          string `json:"pond_id"`
		OpponentClanTag string `json:"opponent_clan_tag"`
		DurationSeconds int    `json:"duration_seconds"`
	}
	_ = decodeJSONBody(r, &req)
	if req.PondID == "" {
		req.PondID = "pond_bogor_vip"
	}
	dur := req.DurationSeconds
	if dur < 30 || dur > 1800 {
		dur = 300
	}
	oppTag := strings.ToUpper(strings.TrimSpace(req.OpponentClanTag))
	if oppTag == myClan.Tag {
		writeError(w, http.StatusBadRequest, "ERR_SAME_CLAN", "tidak dapat menantang klan sendiri")
		return
	}
	var rb [4]byte
	_, _ = rand.Read(rb[:])
	matchID := "cw_" + hex.EncodeToString(rb[:])

	rm, err := inst.Matchmaking.CreateRoom(r.Context(), matchmaking.CreateRoomSpec{
		PondID:        req.PondID,
		RoomType:      room.TypeClanWar,
		OwnerPlayerID: claims.Subject,
		MaxPlayers:    10,
		ClanWar: &room.ClanWarConfig{
			MatchID:         matchID,
			ClanATag:        myClan.Tag,
			ClanAName:       myClan.Name,
			ClanBTag:        oppTag,
			ClanBName:       oppTag,
			DurationSeconds: dur,
		},
	})
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_CREATE_CLAN_WAR", err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{
		"room":     rm.GetSummary(),
		"match_id": matchID,
	})
}
