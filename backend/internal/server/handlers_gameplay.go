package server

import (
	"context"
	"crypto/subtle"
	"errors"
	"fmt"
	"net/http"
	"strings"
	"time"

	"galatama/backend/internal/auth"
	"galatama/backend/internal/chat"
	"galatama/backend/internal/database"
	"galatama/backend/internal/inventory"
	"galatama/backend/internal/rules"
	"galatama/backend/internal/security"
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
	anns, _ := inst.Store.ListAchievements(r.Context(), targetID)
	// Explicit public profile privacy boundary (S05): expose only public angler display/stats, never private billing/VIP expiry or bait loadouts.
	publicProf := map[string]any{
		"user_id":           prof.UserID,
		"display_name":      prof.DisplayName,
		"avatar_id":         prof.AvatarID,
		"character_skin":    prof.CharacterSkin,
		"level":             prof.Level,
		"xp":                prof.XP,
		"total_catches":     prof.TotalCatches,
		"heaviest_catch_kg": prof.HeaviestCatchKg,
		"tournaments_won":   prof.TournamentsWon,
		"clan_tag":          prof.ClanTag,
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"profile":        publicProf,
		"online":         inst.Gateway.IsPlayerOnline(targetID),
		"recent_catches": catches,
		"achievements":   anns,
	})
}

func (inst *Instance) handleGetMyCatches(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	catches, err := inst.Store.ListRecentCatches(r.Context(), claims.Subject, 25)
	if err != nil {
		inst.Logger.Error("list_recent_catches_failed", "error", err)
		writeError(w, http.StatusInternalServerError, "ERR_DB", "failed to load catch history")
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
		inst.Logger.Error("get_inventory_failed", "error", err)
		writeError(w, http.StatusInternalServerError, "ERR_INVENTORY", "failed to load inventory")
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
		inst.Logger.Error("list_bait_ingredients_failed", "error", err)
		writeError(w, http.StatusInternalServerError, "ERR_CATALOG", "failed to load ingredient catalog")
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
	if inst.Retention != nil {
		inst.Retention.RecordBaitCrafted(claims.Subject)
	}
	recipeResp := any(recipe)
	if recipe == nil && stack != nil {
		bsz := req.BaitSize
		if bsz == "" {
			bsz = "medium"
		}
		recipeResp = map[string]any{
			"bait_item_id":   stack.ItemID,
			"recipe_name":    req.RecipeName,
			"ingredients":    req.Ingredients,
			"liquid_ratio":   profile.LiquidRatio,
			"knead_level":    req.KneadLevel,
			"bait_size":      bsz,
			"target_species": req.TargetSpecies,
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"crafted_bait":    stack,
		"recipe":          recipeResp,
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

func (inst *Instance) handleRepairEquipment(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		EquipmentID    string `json:"equipment_id"`
		IdempotencyKey string `json:"idempotency_key"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	repaired, curr, cost, err := inst.Shop.RepairEquipment(r.Context(), claims.Subject, req.EquipmentID, req.IdempotencyKey)
	if err != nil {
		status := http.StatusBadRequest
		if errors.Is(err, database.ErrInsufficientFunds) {
			status = http.StatusPaymentRequired
		}
		writeError(w, status, "ERR_REPAIR_EQUIPMENT", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"equipment":  repaired,
		"cost_gold":  cost,
		"currencies": curr,
	})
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
		inst.Logger.Error("list_friends_failed", "error", err)
		writeError(w, http.StatusInternalServerError, "ERR_FRIENDS", "failed to load friends list")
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
	targetID := strings.TrimSpace(req.FriendUserID)
	if targetID == "" || targetID == claims.Subject {
		writeError(w, http.StatusBadRequest, "ERR_INVALID_TARGET", "valid friend_user_id is required")
		return
	}
	// Fail-closed block check (S06)
	blocked, errBlk := inst.Store.IsBlockedBetween(r.Context(), claims.Subject, targetID)
	if errBlk != nil {
		inst.Logger.Error("invite_block_check_failed", "error", errBlk)
		writeError(w, http.StatusServiceUnavailable, "ERR_INVITE_AUTH", "unable to verify invitation eligibility")
		return
	}
	if blocked {
		writeError(w, http.StatusForbidden, "ERR_BLOCKED", "cannot invite this player")
		return
	}
	// Require accepted friendship before sending room invitations (S06)
	rels, errRel := inst.Store.ListFriendRelations(r.Context(), claims.Subject)
	if errRel != nil {
		inst.Logger.Error("invite_friend_check_failed", "error", errRel)
		writeError(w, http.StatusServiceUnavailable, "ERR_INVITE_AUTH", "unable to verify friendship")
		return
	}
	isFriend := false
	for _, rel := range rels {
		if rel.FriendUserID == targetID && rel.Status == "accepted" {
			isFriend = true
			break
		}
	}
	if !isFriend {
		writeError(w, http.StatusForbidden, "ERR_NOT_FRIENDS", "only accepted friends can receive room invitations")
		return
	}
	// Require inviter to actually be an active member of the room being invited to (S06)
	activeRoomID := inst.Matchmaking.ResumableRoomForPlayer(claims.Subject)
	roomID := strings.TrimSpace(req.RoomID)
	if roomID == "" {
		roomID = activeRoomID
	}
	if roomID == "" || roomID != activeRoomID {
		writeError(w, http.StatusForbidden, "ERR_NOT_ROOM_MEMBER", "you must be inside the room to invite a friend")
		return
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
	delivered := inst.Gateway.PushToPlayer(targetID, websocket.MsgInvitationRecv, map[string]any{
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
		inst.Logger.Error("list_clans_failed", "error", err)
		writeError(w, http.StatusInternalServerError, "ERR_CLANS", "failed to load clans")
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
	if inst.production && !inst.billingEnabled {
		writeError(w, 503, "ERR_BILLING_DISABLED", "billing disabled")
		return
	}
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
		if errors.Is(err, shop.ErrUnknownIAPSKU) || errors.Is(err, shop.ErrReceiptVerification) || errors.Is(err, database.ErrConflict) {
			writeError(w, http.StatusBadRequest, "ERR_BILLING_VERIFY", "purchase could not be verified")
		} else {
			writeError(w, http.StatusServiceUnavailable, "ERR_BILLING_RETRY", "purchase processing temporarily unavailable")
		}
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
	if q.Get("signature") != "" {
		req.UserID = q.Get("user_id")
		req.TransactionID = q.Get("transaction_id")
		req.RewardType = q.Get("custom_data")
		if req.RewardType == "" {
			req.RewardType = q.Get("reward_item")
		}
		if req.RewardType == "" {
			req.RewardType = q.Get("reward_type")
		}
		req.Signature = q.Get("signature")
		// Google AdMob Console "Verify URL" button sends a real ECDSA-signed synthetic probe
		// without user_id (and with Google's placeholder ad_unit like 1234567890).
		// Check ECDSA signature strictly BEFORE unit allowlist and return 200 without granting any reward.
		if strings.TrimSpace(req.UserID) == "" {
			if err := inst.Monetization.VerifyAdMobQueryURL(r.URL.RawQuery); err != nil {
				if inst.Logger != nil {
					inst.Logger.Warn("admob_ssv_verify_probe_rejected", "err", err, "ad_unit", q.Get("ad_unit"), "key_id", q.Get("key_id"))
				}
				writeError(w, http.StatusUnauthorized, "ERR_ADMOB_SSV", "invalid verification request")
				return
			}
			if inst.Logger != nil {
				inst.Logger.Info("admob_ssv_verify_probe_ok", "ad_unit", q.Get("ad_unit"), "key_id", q.Get("key_id"))
			}
			writeJSON(w, http.StatusOK, map[string]any{"status": "verified"})
			return
		}
		if inst.production {
			if !inst.adsEnabled {
				writeError(w, 503, "ERR_ADS_DISABLED", "ads disabled")
				return
			}
			placement, _, _ := strings.Cut(req.RewardType, ":")
			units := strings.Split(inst.AdMobAdUnitID, ",")
			placements := []string{"ticket_progress", "double_catch_gold", "free_rod_repair", "double_daily_reward", "emergency_bait_pack"}
			accepted := false
			for i, k := range placements {
				if k != placement || i >= len(units) {
					continue
				}
				expected := strings.TrimSpace(units[i])
				got := q.Get("ad_unit")
				accepted = got != "" && (got == expected || strings.HasSuffix(expected, "/"+got))
			}
			if !accepted {
				writeError(w, 401, "ERR_ADMOB_UNIT_MISMATCH", "incorrect ad placement")
				return
			}
		} else if expectedUnitsRaw := strings.TrimSpace(inst.AdMobAdUnitID); expectedUnitsRaw != "" {
			gotUnit := strings.TrimSpace(q.Get("ad_unit"))
			if gotUnit != "" {
				matched := false
				for _, part := range strings.Split(expectedUnitsRaw, ",") {
					expectedUnit := strings.TrimSpace(part)
					if expectedUnit == "" {
						continue
					}
					unitSuffix := expectedUnit
					if slash := strings.LastIndex(expectedUnit, "/"); slash >= 0 && slash+1 < len(expectedUnit) {
						unitSuffix = expectedUnit[slash+1:]
					}
					if gotUnit == expectedUnit || gotUnit == unitSuffix {
						matched = true
						break
					}
				}
				if !matched {
					if inst.Logger != nil {
						inst.Logger.Warn("admob_ssv_unit_mismatch", "got_unit", gotUnit)
					}
					writeError(w, http.StatusUnauthorized, "ERR_ADMOB_UNIT_MISMATCH", "unexpected AdMob ad_unit in SSV callback")
					return
				}
			}
		}
	} else if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	if inst.production && q.Get("signature") == "" {
		writeError(w, 401, "ERR_ADMOB_SSV", "signed callback required")
		return
	}
	pur, curr, err := inst.Monetization.VerifyAndFulfillAdMobSSVWithQuery(r.Context(), req.UserID, req.TransactionID, req.RewardType, req.Signature, r.URL.RawQuery)
	if err != nil {
		status := http.StatusUnauthorized
		if !errors.Is(err, shop.ErrInvalidAdMobReward) {
			status = http.StatusServiceUnavailable
		}
		code := "ERR_ADMOB_SSV"
		if errors.Is(err, shop.ErrAdDailyCapReached) {
			status = http.StatusTooManyRequests
			code = "ERR_AD_DAILY_CAP"
		} else if errors.Is(err, shop.ErrAdCatchAlreadyDoubled) {
			status = http.StatusConflict
			code = "ERR_AD_CATCH_ALREADY_DOUBLED"
		}
		writeError(w, status, code, http.StatusText(status))
		return
	}
	adSt := inst.Monetization.GetAdTicketStatus(req.UserID)
	if req.RewardType == "ticket_progress" {
		adSt.TicketGrantedNow = (adSt.AdsWatchedTowardNext == 0 && adSt.TicketsEarnedToday > 0)
	}
	resp := map[string]any{
		"purchase":         pur,
		"currencies":       curr,
		"ad_ticket_status": adSt,
	}
	writeJSON(w, http.StatusOK, resp)
}

func (inst *Instance) handleGetAdTicketStatus(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	writeJSON(w, http.StatusOK, map[string]any{
		"ad_ticket_status": inst.Monetization.GetAdTicketStatus(claims.Subject),
	})
}

func (inst *Instance) handleGetRetentionStatus(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	writeJSON(w, http.StatusOK, map[string]any{
		"retention":        inst.Retention.GetStatus(claims.Subject),
		"ad_ticket_status": inst.Monetization.GetAdTicketStatus(claims.Subject),
	})
}

func (inst *Instance) handleDailyCheckIn(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	tier, curr, status, err := inst.Retention.ClaimDailyCheckIn(r.Context(), claims.Subject)
	if err != nil {
		writeError(w, http.StatusConflict, "ERR_DAILY_CHECKIN", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"claimed_tier": tier,
		"currencies":   curr,
		"retention":    status,
	})
}

func (inst *Instance) handleClaimDailyQuest(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		QuestID string `json:"quest_id"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	q, curr, status, err := inst.Retention.ClaimQuest(r.Context(), claims.Subject, strings.TrimSpace(req.QuestID))
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_CLAIM_QUEST", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"claimed_quest": q,
		"currencies":    curr,
		"retention":     status,
	})
}

func (inst *Instance) handleClaimSeasonTier(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		Tier int `json:"tier"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	// Unified with canonical Season Pass claim path so both endpoints share one catalog and one claim lock.
	curr, view, def, statusCode, errCode, errMsg := inst.claimCanonicalSeasonPass(r.Context(), claims.Subject, req.Tier, "free")
	if errCode != "" {
		writeError(w, statusCode, errCode, errMsg)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"claimed_season_tier": def,
		"currencies":          curr,
		"season_pass":         view,
		"retention":           inst.Retention.GetStatus(claims.Subject),
	})
}

func (inst *Instance) handleUpdateMyProfile(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		DisplayName string `json:"display_name"`
		AvatarID    string `json:"avatar_id"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	cleanName := strings.TrimSpace(req.DisplayName)
	if cleanName != "" && (len(cleanName) < 3 || len(cleanName) > 24) {
		writeError(w, http.StatusBadRequest, "ERR_INVALID_NAME", "display_name must be 3-24 characters")
		return
	}
	cleanAv := strings.TrimSpace(req.AvatarID)
	if cleanAv != "" && len(cleanAv) > 48 {
		writeError(w, http.StatusBadRequest, "ERR_INVALID_AVATAR", "invalid avatar_id")
		return
	}
	prof, err := inst.Store.UpdatePlayerProfileDisplay(r.Context(), claims.Subject, cleanName, cleanAv)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_PROFILE_UPDATE", err.Error())
		return
	}
	inst.Matchmaking.SyncPlayerProfileInRoom(claims.Subject, prof)
	writeJSON(w, http.StatusOK, map[string]any{
		"profile": prof,
	})
}

func (inst *Instance) handleUpdateCharacterAppearance(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		Gender    string `json:"gender"`
		Hairstyle string `json:"hairstyle"`
		HairColor string `json:"hair_color"`
		SkinTone  string `json:"skin_tone"`
		WearCap   *bool  `json:"wear_cap"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	allowedGender := map[string]bool{"male": true, "female": true}
	allowedHair := map[string]bool{"short": true, "side_part": true, "ponytail": true, "bob": true}
	allowedColor := map[string]bool{"jet_black": true, "dark_brown": true, "chestnut": true, "burgundy": true, "ash_silver": true}
	allowedSkin := map[string]bool{"sawo_matang": true, "cerah": true, "kuning_langsat": true, "eksotis": true}
	gender := strings.TrimSpace(req.Gender)
	hair := strings.TrimSpace(req.Hairstyle)
	hcol := strings.TrimSpace(req.HairColor)
	skin := strings.TrimSpace(req.SkinTone)
	if !allowedGender[gender] {
		gender = "male"
	}
	if !allowedHair[hair] {
		hair = "short"
	}
	if !allowedColor[hcol] {
		hcol = "jet_black"
	}
	if !allowedSkin[skin] {
		skin = "sawo_matang"
	}
	wearCap := true
	if req.WearCap != nil {
		wearCap = *req.WearCap
	}
	prof, err := inst.Store.UpdateCharacterAppearance(r.Context(), claims.Subject, gender, hair, hcol, skin, wearCap)
	if err != nil {
		writeError(w, http.StatusBadRequest, "ERR_APPEARANCE_UPDATE", err.Error())
		return
	}
	inst.Matchmaking.SyncPlayerProfileInRoom(claims.Subject, prof)
	writeJSON(w, http.StatusOK, map[string]any{
		"profile": prof,
	})
}

func (inst *Instance) handleDeleteMyAccount(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	if roomID := inst.Matchmaking.ResumableRoomForPlayer(claims.Subject); roomID != "" {
		if rm, ok := inst.Matchmaking.GetRoom(roomID); ok {
			_ = rm.Leave(r.Context(), claims.Subject, "account_deleted")
		}
	}
	if err := inst.Store.DeleteUserAccount(r.Context(), claims.Subject); err != nil {
		if errors.Is(err, database.ErrNotFound) {
			writeError(w, http.StatusNotFound, "ERR_NOT_FOUND", "account not found")
			return
		}
		inst.Logger.Error("delete_account_failed", "user_id", claims.Subject, "error", err)
		writeError(w, http.StatusInternalServerError, "ERR_DELETE_ACCOUNT", "failed to delete account")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"deleted": true,
		"user_id": claims.Subject,
	})
}

func (inst *Instance) handleGetGlobalLeaderboard(w http.ResponseWriter, r *http.Request) {
	entries, err := inst.Store.ListGlobalLeaderboard(r.Context(), 50)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_GLOBAL_LB", err.Error())
		return
	}
	seasonName := "Musim Nusantara 1"
	seasonID := currentSeasonPassID
	if inst.Seasons != nil {
		cur, _ := inst.Seasons.EnsureCurrent(r.Context(), time.Now().UTC())
		seasonName = cur.SeasonName
		seasonID = cur.SeasonID
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"season":    seasonName,
		"season_id": seasonID,
		"entries":   entries,
	})
}

const currentSeasonPassID = "season_1_nusantara"

type seasonPassTierDef struct {
	Tier        int    `json:"tier"`
	RequiredXP  int64  `json:"required_xp"`
	FreeGold    int64  `json:"free_gold"`
	FreeTickets int    `json:"free_tickets"`
	FreeLabel   string `json:"free_label"`
	VIPGold     int64  `json:"vip_gold"`
	VIPDiamonds int64  `json:"vip_diamonds"`
	VIPTickets  int    `json:"vip_tickets"`
	VIPLabel    string `json:"vip_label"`
	FreeClaimed bool   `json:"free_claimed"`
	VIPClaimed  bool   `json:"vip_claimed"`
	Unlocked    bool   `json:"unlocked"`
}

func defaultSeasonPassTiers() []seasonPassTierDef {
	return []seasonPassTierDef{
		{Tier: 1, RequiredXP: 0, FreeGold: 150, FreeLabel: "+150 Gold", VIPTickets: 1, VIPLabel: "+1 Tiket"},
		{Tier: 2, RequiredXP: 250, FreeGold: 220, FreeLabel: "+220 Gold", VIPDiamonds: 8, VIPLabel: "+8 Berlian"},
		{Tier: 3, RequiredXP: 550, FreeTickets: 1, FreeLabel: "+1 Tiket", VIPGold: 450, VIPLabel: "+450 Gold"},
		{Tier: 4, RequiredXP: 900, FreeGold: 320, FreeLabel: "+320 Gold", VIPDiamonds: 12, VIPLabel: "+12 Berlian"},
		{Tier: 5, RequiredXP: 1300, FreeTickets: 1, FreeLabel: "+1 Tiket", VIPTickets: 2, VIPLabel: "+2 Tiket"},
		{Tier: 6, RequiredXP: 1750, FreeGold: 450, FreeLabel: "+450 Gold", VIPDiamonds: 16, VIPLabel: "+16 Berlian"},
		{Tier: 7, RequiredXP: 2250, FreeGold: 550, FreeLabel: "+550 Gold", VIPGold: 800, VIPLabel: "+800 Gold"},
		{Tier: 8, RequiredXP: 2800, FreeTickets: 2, FreeLabel: "+2 Tiket", VIPDiamonds: 22, VIPLabel: "+22 Berlian"},
		{Tier: 9, RequiredXP: 3400, FreeGold: 750, FreeLabel: "+750 Gold", VIPTickets: 3, VIPLabel: "+3 Tiket"},
		{Tier: 10, RequiredXP: 4100, FreeGold: 1200, FreeTickets: 2, FreeLabel: "+1200G & 2 Tiket", VIPDiamonds: 45, VIPLabel: "+45 Berlian"},
	}
}

func (inst *Instance) buildSeasonPassView(ctx context.Context, userID string) (map[string]any, error) {
	prof, _, err := inst.Store.GetProfileAndCurrencies(ctx, userID)
	if err != nil {
		return nil, err
	}
	seasonID := currentSeasonPassID
	seasonTitle := "Galatama Pass: Musim Nusantara 1"
	if inst.Seasons != nil {
		cur, _ := inst.Seasons.EnsureCurrent(ctx, time.Now().UTC())
		seasonID = cur.SeasonID
		seasonTitle = "Galatama Pass: " + cur.SeasonName
	}
	claims, err := inst.Store.ListSeasonPassClaims(ctx, userID, seasonID)
	if err != nil {
		return nil, err
	}
	claimed := make(map[string]bool, len(claims))
	for _, c := range claims {
		claimed[fmt.Sprintf("%d:%s", c.Tier, c.Track)] = true
	}
	tiers := defaultSeasonPassTiers()
	currentTier := 1
	for i := range tiers {
		if prof.XP >= tiers[i].RequiredXP {
			tiers[i].Unlocked = true
			currentTier = tiers[i].Tier
		}
		tiers[i].FreeClaimed = claimed[fmt.Sprintf("%d:free", tiers[i].Tier)]
		tiers[i].VIPClaimed = claimed[fmt.Sprintf("%d:vip", tiers[i].Tier)]
	}
	return map[string]any{
		"season_id":    seasonID,
		"season_name":  seasonTitle,
		"player_xp":    prof.XP,
		"current_tier": currentTier,
		"is_vip":       prof.IsVIPActive(time.Now().UTC()),
		"tiers":        tiers,
	}, nil
}

func (inst *Instance) handleGetSeasonPassStatus(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	view, err := inst.buildSeasonPassView(r.Context(), claims.Subject)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_SEASON_PASS", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"season_pass": view})
}

func (inst *Instance) claimCanonicalSeasonPass(ctx context.Context, userID string, tier int, track string) (*database.Currencies, map[string]any, seasonPassTierDef, int, string, string) {
	track = strings.ToLower(strings.TrimSpace(track))
	if track == "" {
		track = "free"
	}
	if tier < 1 || tier > 10 || (track != "free" && track != "vip") {
		return nil, nil, seasonPassTierDef{}, http.StatusBadRequest, "ERR_INVALID_TIER", "tier must be 1..10 and track free|vip"
	}
	prof, _, err := inst.Store.GetProfileAndCurrencies(ctx, userID)
	if err != nil {
		return nil, nil, seasonPassTierDef{}, http.StatusInternalServerError, "ERR_PROFILE", err.Error()
	}
	def := defaultSeasonPassTiers()[tier-1]
	if prof.XP < def.RequiredXP {
		return nil, nil, def, http.StatusBadRequest, "ERR_TIER_LOCKED", "season pass tier not yet unlocked"
	}
	if track == "vip" && !prof.IsVIPActive(time.Now().UTC()) {
		return nil, nil, def, http.StatusForbidden, "ERR_VIP_REQUIRED", "active VIP status required for VIP Season Pass track"
	}
	seasonID := currentSeasonPassID
	if inst.Seasons != nil {
		cur, _ := inst.Seasons.EnsureCurrent(ctx, time.Now().UTC())
		seasonID = cur.SeasonID
	}
	// Check existing claims before crediting so already-claimed requests fail fast.
	existingClaims, err := inst.Store.ListSeasonPassClaims(ctx, userID, seasonID)
	if err != nil {
		return nil, nil, def, http.StatusInternalServerError, "ERR_SEASON_PASS_CLAIM", err.Error()
	}
	for _, c := range existingClaims {
		if c.Tier == tier && c.Track == track {
			return nil, nil, def, http.StatusConflict, "ERR_ALREADY_CLAIMED", "season pass tier reward already claimed"
		}
	}

	var gDelta, dDelta int64
	var tDelta int
	if track == "free" {
		gDelta, tDelta = def.FreeGold, def.FreeTickets
	} else {
		gDelta, dDelta, tDelta = def.VIPGold, def.VIPDiamonds, def.VIPTickets
	}

	// Apply idempotent currency mutations BEFORE recording the claim row so a transient storage failure
	// leaves the tier safely retryable without losing rewards, while idempotency keys prevent double credit.
	var curr *database.Currencies
	applySP := func(cType database.CurrencyType, delta int64, suffix string) error {
		if delta <= 0 {
			return nil
		}
		_, c, errM := inst.Store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: fmt.Sprintf("sp:%s:%s:%d:%s:%s", seasonID, userID, tier, track, suffix),
			Currency:       cType,
			Delta:          delta,
			Reason:         "season_pass_claim",
			ReferenceType:  "season_pass",
			ReferenceID:    fmt.Sprintf("%s_t%d_%s", seasonID, tier, track),
		})
		if errM == nil && c != nil {
			curr = c
		}
		return errM
	}
	if err := applySP(database.CurrencyGold, gDelta, "g"); err != nil {
		return nil, nil, def, http.StatusInternalServerError, "ERR_SEASON_PASS_REWARD", err.Error()
	}
	if err := applySP(database.CurrencyDiamond, dDelta, "d"); err != nil {
		return nil, nil, def, http.StatusInternalServerError, "ERR_SEASON_PASS_REWARD", err.Error()
	}
	if err := applySP(database.CurrencyTicket, int64(tDelta), "t"); err != nil {
		return nil, nil, def, http.StatusInternalServerError, "ERR_SEASON_PASS_REWARD", err.Error()
	}

	inserted, err := inst.Store.RecordSeasonPassClaim(ctx, userID, seasonID, tier, track)
	if err != nil {
		return nil, nil, def, http.StatusInternalServerError, "ERR_SEASON_PASS_CLAIM", err.Error()
	}
	if !inserted {
		return nil, nil, def, http.StatusConflict, "ERR_ALREADY_CLAIMED", "season pass tier reward already claimed"
	}

	if curr == nil {
		_, curr, _ = inst.Store.GetProfileAndCurrencies(ctx, userID)
	}
	view, _ := inst.buildSeasonPassView(ctx, userID)
	return curr, view, def, http.StatusOK, "", ""
}

func (inst *Instance) handleClaimSeasonPassReward(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		Tier  int    `json:"tier"`
		Track string `json:"track"` // free | vip
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	curr, view, _, statusCode, errCode, errMsg := inst.claimCanonicalSeasonPass(r.Context(), claims.Subject, req.Tier, req.Track)
	if errCode != "" {
		writeError(w, statusCode, errCode, errMsg)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"currencies":  curr,
		"season_pass": view,
	})
}

func (inst *Instance) handleGetClanWarStandings(w http.ResponseWriter, r *http.Request) {
	entries, err := inst.Store.ListClanWarStandings(r.Context(), 25)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_CLAN_WAR", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"season":  "Perang Klan Nusantara 1",
		"entries": entries,
	})
}

func (inst *Instance) handleSecurityAuditEvents(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	allEvents := inst.Auditor.RecentEvents()

	// Only admin API key callers may view all players' security audit events.
	// Regular authenticated clients only see their own events (prevents cross-player information disclosure).
	isAdmin := false
	if inst.AdminAPIKey != "" {
		hdrKey := strings.TrimSpace(r.Header.Get("X-Admin-Key"))
		if len(hdrKey) == len(inst.AdminAPIKey) && subtle.ConstantTimeCompare([]byte(hdrKey), []byte(inst.AdminAPIKey)) == 1 {
			isAdmin = true
		}
	}
	if isAdmin {
		writeJSON(w, http.StatusOK, map[string]any{
			"scope":  "all",
			"events": allEvents,
		})
		return
	}
	scoped := make([]security.SecurityEvent, 0, len(allEvents))
	for _, ev := range allEvents {
		if claims != nil && ev.PlayerID == claims.Subject {
			scoped = append(scoped, ev)
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"scope":  "self",
		"events": scoped,
	})
}
