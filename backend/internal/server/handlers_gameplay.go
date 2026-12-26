package server

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"galatama/backend/internal/auth"
	"galatama/backend/internal/chat"
	"galatama/backend/internal/database"
	"galatama/backend/internal/inventory"
	"galatama/backend/internal/rules"
	"galatama/backend/internal/shop"
	"galatama/backend/internal/websocket"
)

func (inst *Instance) handleGetPublicProfile(w http.ResponseWriter, r *http.Request) {
	targetID := strings.TrimSpace(r.PathValue("id"))
	if targetID == "" {
		writeError(w, http.StatusBadRequest, "ERR_MISSING_ID", "player id is required")
		return
	}
	prof, _, err := inst.Store.GetProfileAndCurrencies(r.Context(), targetID)
	if err != nil {
		writeError(w, http.StatusNotFound, "ERR_NOT_FOUND", "player not found")
		return
	}
	catches, _ := inst.Store.ListRecentCatches(r.Context(), targetID, 10)
	achs, _ := inst.Store.ListAchievements(r.Context(), targetID)
	writeJSON(w, http.StatusOK, map[string]any{
		"profile":        prof,
		"online":         inst.Gateway.IsPlayerOnline(targetID),
		"recent_catches": catches,
		"achievements":   achs,
	})
}

func (inst *Instance) handleGetMyCatches(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	catches, err := inst.Store.ListRecentCatches(r.Context(), claims.Subject, 25)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_DB", err.Error())
		return
	}
	achs, _ := inst.Store.ListAchievements(r.Context(), claims.Subject)
	writeJSON(w, http.StatusOK, map[string]any{
		"catches":      catches,
		"achievements": achs,
	})
}

func (inst *Instance) handleGetPondRecords(w http.ResponseWriter, r *http.Request) {
	var recs any
	if inst.Matchmaking != nil && inst.Matchmaking.HallOfFame() != nil {
		recs = inst.Matchmaking.HallOfFame().ListRecords()
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"records": recs,
	})
}

func (inst *Instance) handleGetInventory(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	view, err := inst.Inventory.GetPlayerInventoryView(r.Context(), claims.Subject)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_INVENTORY", err.Error())
		return
	}
	prof, curr, _ := inst.Store.GetProfileAndCurrencies(r.Context(), claims.Subject)
	writeJSON(w, http.StatusOK, map[string]any{
		"inventory":  view,
		"profile":    prof,
		"currencies": curr,
	})
}

func (inst *Instance) handleEquipGear(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		EquipmentID string `json:"equipment_id"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	prof, err := inst.Inventory.EquipGear(r.Context(), claims.Subject, req.EquipmentID)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_EQUIP_FAILED", err.Error())
		return
	}
	inst.Matchmaking.SyncPlayerProfileInRoom(claims.Subject, prof)
	writeJSON(w, http.StatusOK, map[string]any{"profile": prof})
}

func (inst *Instance) handleEquipBait(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		BaitID string `json:"bait_id"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	prof, err := inst.Inventory.EquipBait(r.Context(), claims.Subject, req.BaitID)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_EQUIP_BAIT", err.Error())
		return
	}
	inst.Matchmaking.SyncPlayerProfileInRoom(claims.Subject, prof)
	writeJSON(w, http.StatusOK, map[string]any{"profile": prof})
}

func (inst *Instance) handleTestBaitRecipe(w http.ResponseWriter, r *http.Request) {
	var req struct {
		PondID      string         `json:"pond_id"`
		Ingredients map[string]int `json:"ingredients"`
		LiquidRatio float64        `json:"liquid_ratio"`
		KneadLevel  float64        `json:"knead_level"`
		BaitSize    string         `json:"bait_size"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	catalog, err := inst.Store.ListBaitIngredients(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_CATALOG", err.Error())
		return
	}
	prof, err := inventory.EvaluateBaitRecipe(catalog, req.Ingredients, req.LiquidRatio, req.KneadLevel, req.BaitSize)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_INVALID_RECIPE", err.Error())
		return
	}
	pr := rules.ForPond(req.PondID)
	verdict := pr.ValidateEquipmentAndBait(
		1,
		database.EquipmentItem{ID: "rod_bamboo_starter"},
		database.EquipmentItem{ID: "line_mono_6lb", MaxTensionKg: 5.8},
		database.EquipmentItem{ID: "hook_carbon_s6", Stats: map[string]string{"hook_type": "single_barbless", "hook_size": "6", "barbless": "true", "max_hooks": "1"}},
		prof.IngredientIDs,
		0,
	)
	writeJSON(w, http.StatusOK, map[string]any{
		"physics_profile": prof,
		"rule_compliant":  !verdict.Violated,
		"rule_verdict":    verdict,
	})
}

func (inst *Instance) handleCraftBait(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		RecipeName    string         `json:"recipe_name"`
		Ingredients   map[string]int `json:"ingredients"`
		LiquidRatio   float64        `json:"liquid_ratio"`
		KneadLevel    float64        `json:"knead_level"`
		BaitSize      string         `json:"bait_size"`
		TargetSpecies string         `json:"target_species"`
		SaveRecipe    bool           `json:"save_recipe"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	stack, recipe, profile, err := inst.Inventory.CraftOplosanWithParams(r.Context(), claims.Subject, inventory.CraftParams{
		RecipeName:    req.RecipeName,
		Ingredients:   req.Ingredients,
		LiquidRatio:   req.LiquidRatio,
		KneadLevel:    req.KneadLevel,
		BaitSize:      req.BaitSize,
		TargetSpecies: req.TargetSpecies,
		SaveRecipe:    req.SaveRecipe,
	})
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_CRAFT_BAIT", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"crafted_bait":    stack,
		"recipe":          recipe,
		"physics_profile": profile,
	})
}

func (inst *Instance) handleGetShopCatalog(w http.ResponseWriter, r *http.Request) {
	eq, _ := inst.Store.ListEquipmentCatalog(r.Context())
	ings, _ := inst.Store.ListBaitIngredients(r.Context())
	iaps := make([]shop.IAPProduct, 0, len(shop.GooglePlayCatalog))
	for _, p := range shop.GooglePlayCatalog {
		iaps = append(iaps, p)
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"equipment":            eq,
		"bait_ingredients":     ings,
		"ticket_gold_price":    shop.TicketGoldPrice,
		"ticket_diamond_price": shop.TicketDiamondPrice,
		"vip_7d_diamonds":      shop.VIP7DayDiamonds,
		"vip_30d_diamonds":     shop.VIP30DayDiamonds,
		"iap_products":         iaps,
	})
}

func (inst *Instance) handleBuyEquipment(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		EquipmentID    string `json:"equipment_id"`
		Currency       string `json:"currency"` // "gold" | "diamond"
		IdempotencyKey string `json:"idempotency_key"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	currType := database.CurrencyType(strings.ToLower(strings.TrimSpace(req.Currency)))
	if currType == "" {
		currType = database.CurrencyGold
	}
	curr, err := inst.Shop.BuyEquipment(r.Context(), claims.Subject, req.EquipmentID, currType, req.IdempotencyKey)
	if err != nil {
		status := http.StatusBadRequest
		if errors.Is(err, database.ErrInsufficientFunds) {
			status = http.StatusPaymentRequired
		} else if errors.Is(err, shop.ErrAlreadyOwned) {
			status = http.StatusConflict
		}
		writeError(w, status, "ERR_BUY_EQUIPMENT", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"currencies": curr})
}

func (inst *Instance) handleBuyIngredient(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		IngredientID   string `json:"ingredient_id"`
		Quantity       int    `json:"quantity"`
		IdempotencyKey string `json:"idempotency_key"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	st, curr, err := inst.Shop.BuyBaitIngredient(r.Context(), claims.Subject, req.IngredientID, req.Quantity, req.IdempotencyKey)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BUY_INGREDIENT", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"item":       st,
		"currencies": curr,
	})
}

func (inst *Instance) handleBuyTickets(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		Count          int    `json:"count"`
		Currency       string `json:"currency"`
		IdempotencyKey string `json:"idempotency_key"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	currType := database.CurrencyType(strings.ToLower(strings.TrimSpace(req.Currency)))
	if currType == "" {
		currType = database.CurrencyGold
	}
	curr, err := inst.Shop.BuyTickets(r.Context(), claims.Subject, req.Count, currType, req.IdempotencyKey)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BUY_TICKETS", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"currencies": curr})
}

func (inst *Instance) handleBuyVIP(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		Days           int    `json:"days"`
		IdempotencyKey string `json:"idempotency_key"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	prof, curr, err := inst.Shop.BuyVIPPass(r.Context(), claims.Subject, req.Days, req.IdempotencyKey)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BUY_VIP", err.Error())
		return
	}
	inst.Matchmaking.SyncPlayerProfileInRoom(claims.Subject, prof)
	writeJSON(w, http.StatusOK, map[string]any{
		"profile":    prof,
		"currencies": curr,
	})
}

func (inst *Instance) handleListFriends(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	list, err := inst.Friends.ListWithPresence(
		r.Context(),
		claims.Subject,
		inst.Gateway.IsPlayerOnline,
		inst.Matchmaking.ResumableRoomForPlayer,
	)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_FRIENDS", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"friends": list})
}

func (inst *Instance) handleFriendRequest(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		TargetUserID string `json:"target_user_id"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	if err := inst.Friends.SendRequest(r.Context(), claims.Subject, req.TargetUserID); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_FRIEND_REQUEST", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"status": "pending"})
}

func (inst *Instance) handleFriendAccept(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		RequesterUserID string `json:"requester_user_id"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	if err := inst.Friends.AcceptRequest(r.Context(), claims.Subject, req.RequesterUserID); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_FRIEND_ACCEPT", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"status": "accepted"})
}

func (inst *Instance) handleFriendBlock(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		TargetUserID string `json:"target_user_id"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	if err := inst.Friends.BlockPlayer(r.Context(), claims.Subject, req.TargetUserID); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_FRIEND_BLOCK", err.Error())
		return
	}
	inst.Matchmaking.NotifyPlayersBlocked(claims.Subject, strings.TrimSpace(req.TargetUserID))
	writeJSON(w, http.StatusOK, map[string]any{"status": "blocked"})
}

func (inst *Instance) handleFriendRoomInvite(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		FriendUserID string `json:"friend_user_id"`
		RoomID       string `json:"room_id"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	blocked, _ := inst.Store.IsBlockedBetween(r.Context(), claims.Subject, req.FriendUserID)
	if blocked {
		writeError(w, http.StatusForbidden, "ERR_BLOCKED", "cannot invite this player")
		return
	}
	roomID := strings.TrimSpace(req.RoomID)
	if roomID == "" {
		roomID = inst.Matchmaking.ResumableRoomForPlayer(claims.Subject)
	}
	rm, ok := inst.Matchmaking.GetRoom(roomID)
	if !ok {
		writeError(w, http.StatusNotFound, "ERR_ROOM_NOT_FOUND", "active room not found")
		return
	}
	prof, _, _ := inst.Store.GetProfileAndCurrencies(r.Context(), claims.Subject)
	senderName := claims.Subject
	if prof != nil {
		senderName = prof.DisplayName
	}
	sum := rm.GetSummary()
	delivered := inst.Gateway.PushToPlayer(req.FriendUserID, websocket.MsgInvitationRecv, map[string]any{
		"from_player_id": claims.Subject,
		"from_name":      senderName,
		"room_id":        sum.RoomID,
		"pond_id":        sum.PondID,
		"room_type":      sum.RoomType,
		"invite_code":    sum.InviteCode,
		"sent_at":        time.Now().UnixMilli(),
	})
	writeJSON(w, http.StatusOK, map[string]any{"delivered_realtime": delivered})
}

func (inst *Instance) handleListClans(w http.ResponseWriter, r *http.Request) {
	list, err := inst.Clan.List(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_CLANS", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"clans": list})
}

func (inst *Instance) handleCreateClan(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		Tag         string `json:"tag"`
		Name        string `json:"name"`
		Description string `json:"description"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	cl, err := inst.Clan.Create(r.Context(), claims.Subject, req.Tag, req.Name, req.Description)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_CREATE_CLAN", err.Error())
		return
	}
	if prof, _, errP := inst.Store.GetProfileAndCurrencies(r.Context(), claims.Subject); errP == nil {
		inst.Matchmaking.SyncPlayerProfileInRoom(claims.Subject, prof)
	}
	writeJSON(w, http.StatusCreated, map[string]any{"clan": cl})
}

func (inst *Instance) handleJoinClan(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		ClanID string `json:"clan_id"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	cl, err := inst.Clan.Join(r.Context(), claims.Subject, req.ClanID)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_JOIN_CLAN", err.Error())
		return
	}
	if prof, _, errP := inst.Store.GetProfileAndCurrencies(r.Context(), claims.Subject); errP == nil {
		inst.Matchmaking.SyncPlayerProfileInRoom(claims.Subject, prof)
	}
	writeJSON(w, http.StatusOK, map[string]any{"clan": cl})
}

func (inst *Instance) handleLeaveClan(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	if err := inst.Clan.Leave(r.Context(), claims.Subject); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_LEAVE_CLAN", err.Error())
		return
	}
	if prof, _, errP := inst.Store.GetProfileAndCurrencies(r.Context(), claims.Subject); errP == nil {
		inst.Matchmaking.SyncPlayerProfileInRoom(claims.Subject, prof)
	}
	writeJSON(w, http.StatusOK, map[string]any{"status": "left"})
}

func (inst *Instance) handleChatReport(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		ReportedUserID string `json:"reported_user_id"`
		RoomID         string `json:"room_id"`
		MessageExcerpt string `json:"message_excerpt"`
		Reason         string `json:"reason"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	if err := chat.ReportPlayerMessage(r.Context(), inst.Store, inst.Auditor, claims.Subject, req.ReportedUserID, req.RoomID, req.MessageExcerpt, req.Reason); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_REPORT", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"status": "recorded"})
}

func (inst *Instance) handleGooglePlayVerify(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		ProductSKU    string `json:"product_sku"`
		PurchaseToken string `json:"purchase_token"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	pur, curr, prof, err := inst.Monetization.VerifyAndFulfillGooglePlay(r.Context(), claims.Subject, req.ProductSKU, req.PurchaseToken)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BILLING_VERIFY", err.Error())
		return
	}
	if prof != nil {
		inst.Matchmaking.SyncPlayerProfileInRoom(claims.Subject, prof)
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"purchase":   pur,
		"currencies": curr,
		"profile":    prof,
	})
}

func (inst *Instance) handleAdMobSSV(w http.ResponseWriter, r *http.Request) {
	var req struct {
		UserID        string `json:"user_id"`
		TransactionID string `json:"transaction_id"`
		RewardType    string `json:"reward_type"`
		Signature     string `json:"signature"`
	}
	q := r.URL.Query()
	if q.Get("transaction_id") != "" && q.Get("signature") != "" {
		req.UserID = q.Get("user_id")
		req.TransactionID = q.Get("transaction_id")
		req.RewardType = q.Get("reward_item")
		if req.RewardType == "" {
			req.RewardType = q.Get("reward_type")
		}
		req.Signature = q.Get("signature")
	} else if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	pur, curr, err := inst.Monetization.VerifyAndFulfillAdMobSSVWithQuery(r.Context(), req.UserID, req.TransactionID, req.RewardType, req.Signature, r.URL.RawQuery)
	if err != nil {
		writeError(w, http.StatusUnauthorized, "ERR_ADMOB_SSV", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"purchase":   pur,
		"currencies": curr,
	})
}

func (inst *Instance) handleSecurityAuditEvents(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{
		"events": inst.Auditor.RecentEvents(),
	})
}
