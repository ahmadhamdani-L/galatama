package economy

import (
	"context"
	"errors"
	"sync"
	"time"

	"galatama/backend/internal/database"
)

var (
	ErrAlreadyClaimedToday = errors.New("daily check-in already claimed today")
	ErrQuestNotFound       = errors.New("daily quest not found")
	ErrQuestIncomplete     = errors.New("daily quest progress has not reached target")
	ErrQuestAlreadyClaimed = errors.New("daily quest reward already claimed today")
	ErrSeasonTierNotFound  = errors.New("season pass tier not found")
	ErrSeasonTierLocked    = errors.New("season pass XP has not reached this tier")
	ErrSeasonTierClaimed   = errors.New("season pass tier reward already claimed")
)

type SeasonPassTier struct {
	Tier          int    `json:"tier"`
	RequiredXP    int64  `json:"required_xp"`
	RewardGold    int64  `json:"reward_gold"`
	RewardDiamond int64  `json:"reward_diamonds"`
	RewardTickets int    `json:"reward_tickets"`
	Label         string `json:"label"`
	Claimed       bool   `json:"claimed"`
	Unlocked      bool   `json:"unlocked"`
}

type SeasonPassStatus struct {
	SeasonID   string           `json:"season_id"`
	SeasonName string           `json:"season_name"`
	CurrentXP  int64            `json:"current_xp"`
	CurrentTier int             `json:"current_tier"`
	MaxTier    int              `json:"max_tier"`
	Tiers      []SeasonPassTier `json:"tiers"`
}

var Season1Tiers = []SeasonPassTier{
	{Tier: 1, RequiredXP: 0, RewardGold: 200, Label: "+200 Gold"},
	{Tier: 2, RequiredXP: 120, RewardGold: 350, Label: "+350 Gold"},
	{Tier: 3, RequiredXP: 280, RewardTickets: 1, Label: "+1 Tiket"},
	{Tier: 4, RequiredXP: 500, RewardDiamond: 15, Label: "+15 Berlian"},
	{Tier: 5, RequiredXP: 800, RewardGold: 650, RewardTickets: 1, Label: "+650 Gold & +1 Tiket"},
	{Tier: 6, RequiredXP: 1200, RewardDiamond: 25, Label: "+25 Berlian"},
	{Tier: 7, RequiredXP: 1700, RewardGold: 1000, Label: "+1.000 Gold"},
	{Tier: 8, RequiredXP: 2300, RewardTickets: 2, Label: "+2 Tiket"},
	{Tier: 9, RequiredXP: 3000, RewardDiamond: 40, Label: "+40 Berlian"},
	{Tier: 10, RequiredXP: 4000, RewardGold: 2500, RewardDiamond: 60, Label: "+2.500 Gold & +60 Berlian"},
}

type DailyLoginTier struct {
	Day           int    `json:"day"`
	RewardGold    int64  `json:"reward_gold"`
	RewardTickets int    `json:"reward_tickets"`
	RewardDiamond int64  `json:"reward_diamonds"`
	Label         string `json:"label"`
}

var SevenDayRewards = []DailyLoginTier{
	{Day: 1, RewardGold: 150, Label: "+150 Gold"},
	{Day: 2, RewardGold: 250, Label: "+250 Gold"},
	{Day: 3, RewardTickets: 1, Label: "+1 Tiket"},
	{Day: 4, RewardGold: 400, Label: "+400 Gold"},
	{Day: 5, RewardDiamond: 15, Label: "+15 Berlian"},
	{Day: 6, RewardGold: 600, Label: "+600 Gold"},
	{Day: 7, RewardGold: 500, RewardTickets: 2, Label: "+2 Tiket & 500 Gold"},
}

type DailyQuestState struct {
	ID            string `json:"id"`
	TitleID       string `json:"title_id"`
	TitleEN       string `json:"title_en"`
	Progress      int    `json:"progress"`
	Target        int    `json:"target"`
	RewardGold    int64  `json:"reward_gold"`
	RewardTickets int    `json:"reward_tickets"`
	Claimed       bool   `json:"claimed"`
}

type RetentionStatus struct {
	UTCDate          string            `json:"utc_date"`
	LoginStreakDay   int               `json:"login_streak_day"` // 1..7
	CheckedInToday   bool              `json:"checked_in_today"`
	SevenDaySchedule []DailyLoginTier  `json:"seven_day_schedule"`
	DailyQuests      []DailyQuestState `json:"daily_quests"`
	SeasonPass       SeasonPassStatus  `json:"season_pass"`
}

type userRetentionState struct {
	lastCheckInDate string
	streakDay       int
	questDate       string
	catchCount      int
	craftCount      int
	heavyCatchCount int
	claimedQuests   map[string]bool
}

// RetentionService manages server-authoritative 7-day login streaks and Daily Quests ("Misi Harian").
type RetentionService struct {
	store database.Store
	mu    sync.Mutex
	users map[string]*userRetentionState
}

func NewRetentionService(store database.Store) *RetentionService {
	return &RetentionService{
		store: store,
		users: make(map[string]*userRetentionState),
	}
}

func utcDateKey(t time.Time) string {
	return t.UTC().Format("2006-01-02")
}

func (r *RetentionService) getOrInitLocked(userID, today string) *userRetentionState {
	st, ok := r.users[userID]
	if !ok {
		st = &userRetentionState{
			questDate:     today,
			claimedQuests: make(map[string]bool),
		}
		if r.store != nil {
			lctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
			if persisted, err := r.store.LoadRetentionState(lctx, userID); err == nil && persisted != nil {
				st.lastCheckInDate = persisted.LastCheckInDate
				st.streakDay = persisted.StreakDay
				st.questDate = persisted.QuestDate
				st.catchCount = persisted.CatchCount
				st.craftCount = persisted.CraftCount
				st.heavyCatchCount = persisted.HeavyCatchCount
				if persisted.ClaimedQuests != nil {
					st.claimedQuests = persisted.ClaimedQuests
				}
			}
			cancel()
		}
		r.users[userID] = st
	}
	if st.questDate != today {
		st.questDate = today
		st.catchCount = 0
		st.craftCount = 0
		st.heavyCatchCount = 0
		// Preserve permanent Season Pass claims ("sp_s1_t*") across daily UTC rollovers!
		nextClaimed := make(map[string]bool)
		for k, v := range st.claimedQuests {
			if len(k) >= 6 && k[:6] == "sp_s1_" {
				nextClaimed[k] = v
			}
		}
		st.claimedQuests = nextClaimed
	}
	return st
}

func (r *RetentionService) snapshotRecordLocked(userID string, st *userRetentionState) database.RetentionStateRecord {
	claimed := make(map[string]bool, len(st.claimedQuests))
	for k, v := range st.claimedQuests {
		claimed[k] = v
	}
	return database.RetentionStateRecord{
		UserID:          userID,
		LastCheckInDate: st.lastCheckInDate,
		StreakDay:       st.streakDay,
		QuestDate:       st.questDate,
		CatchCount:      st.catchCount,
		CraftCount:      st.craftCount,
		HeavyCatchCount: st.heavyCatchCount,
		ClaimedQuests:   claimed,
	}
}

func (r *RetentionService) persistRecord(rec database.RetentionStateRecord) {
	if r.store == nil || rec.UserID == "" {
		return
	}
	pctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	_ = r.store.SaveRetentionState(pctx, rec)
	cancel()
}

func (r *RetentionService) buildQuestsLocked(st *userRetentionState) []DailyQuestState {
	clamp := func(v, max int) int {
		if v > max {
			return max
		}
		return v
	}
	return []DailyQuestState{
		{
			ID:         "q_catch_3",
			TitleID:    "Tangkap 3 Ikan Sah (Kail di Mulut)",
			TitleEN:    "Land 3 Valid Mouth-Hooked Fish",
			Progress:   clamp(st.catchCount, 3),
			Target:     3,
			RewardGold: 300,
			Claimed:    st.claimedQuests["q_catch_3"],
		},
		{
			ID:         "q_craft_1",
			TitleID:    "Racik 1 Umpan Oplosan Sendiri",
			TitleEN:    "Mix 1 Custom Oplosan Bait Recipe",
			Progress:   clamp(st.craftCount, 1),
			Target:     1,
			RewardGold: 150,
			Claimed:    st.claimedQuests["q_craft_1"],
		},
		{
			ID:            "q_heavy_4kg",
			TitleID:       "Tangkap 1 Ikan Besar (>= 4.0 kg)",
			TitleEN:       "Land 1 Big Fish (>= 4.0 kg)",
			Progress:      clamp(st.heavyCatchCount, 1),
			Target:        1,
			RewardTickets: 1,
			Claimed:       st.claimedQuests["q_heavy_4kg"],
		},
	}
}

func (r *RetentionService) buildSeasonPassLocked(userID string, st *userRetentionState) SeasonPassStatus {
	var xp int64
	if r.store != nil && userID != "" {
		lctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		if prof, _, err := r.store.GetProfileAndCurrencies(lctx, userID); err == nil && prof != nil {
			xp = prof.XP
		}
		cancel()
	}
	tiers := make([]SeasonPassTier, len(Season1Tiers))
	curTier := 0
	for i, base := range Season1Tiers {
		t := base
		t.Unlocked = xp >= t.RequiredXP
		if t.Unlocked {
			curTier = t.Tier
		}
		t.Claimed = st.claimedQuests[seasonClaimKey(t.Tier)]
		tiers[i] = t
	}
	return SeasonPassStatus{
		SeasonID:    "season_1_arapaima",
		SeasonName:  "Musim 1: Raja Arapaima",
		CurrentXP:   xp,
		CurrentTier: curTier,
		MaxTier:     len(Season1Tiers),
		Tiers:       tiers,
	}
}

func seasonClaimKey(tier int) string {
	return "sp_s1_t" + string(rune('0'+(tier/10))) + string(rune('0'+(tier%10)))
}

func (r *RetentionService) GetStatus(userID string) RetentionStatus {
	today := utcDateKey(time.Now())
	r.mu.Lock()
	defer r.mu.Unlock()
	st := r.getOrInitLocked(userID, today)
	checked := st.lastCheckInDate == today
	nextDay := st.streakDay
	if !checked {
		nextDay = (st.streakDay % 7) + 1
	}
	if nextDay < 1 {
		nextDay = 1
	}
	return RetentionStatus{
		UTCDate:          today,
		LoginStreakDay:   nextDay,
		CheckedInToday:   checked,
		SevenDaySchedule: SevenDayRewards,
		DailyQuests:      r.buildQuestsLocked(st),
		SeasonPass:       r.buildSeasonPassLocked(userID, st),
	}
}

func (r *RetentionService) RecordValidCatch(userID string, weightKg float64) {
	if userID == "" {
		return
	}
	today := utcDateKey(time.Now())
	r.mu.Lock()
	st := r.getOrInitLocked(userID, today)
	st.catchCount++
	if weightKg >= 4.0 {
		st.heavyCatchCount++
	}
	rec := r.snapshotRecordLocked(userID, st)
	r.mu.Unlock()
	r.persistRecord(rec)
}

func (r *RetentionService) RecordBaitCrafted(userID string) {
	if userID == "" {
		return
	}
	today := utcDateKey(time.Now())
	r.mu.Lock()
	st := r.getOrInitLocked(userID, today)
	st.craftCount++
	rec := r.snapshotRecordLocked(userID, st)
	r.mu.Unlock()
	r.persistRecord(rec)
}

func (r *RetentionService) ClaimDailyCheckIn(ctx context.Context, userID string) (DailyLoginTier, *database.Currencies, RetentionStatus, error) {
	now := time.Now().UTC()
	today := utcDateKey(now)
	yesterday := utcDateKey(now.AddDate(0, 0, -1))

	r.mu.Lock()
	st := r.getOrInitLocked(userID, today)
	if st.lastCheckInDate == today {
		status := RetentionStatus{
			UTCDate:          today,
			LoginStreakDay:   st.streakDay,
			CheckedInToday:   true,
			SevenDaySchedule: SevenDayRewards,
			DailyQuests:      r.buildQuestsLocked(st),
		}
		r.mu.Unlock()
		return DailyLoginTier{}, nil, status, ErrAlreadyClaimedToday
	}
	var nextStreak int
	if st.lastCheckInDate == yesterday {
		nextStreak = (st.streakDay % 7) + 1
	} else {
		nextStreak = 1
	}
	tier := SevenDayRewards[nextStreak-1]
	r.mu.Unlock()

	// Credit idempotent currency rewards BEFORE committing the daily claim marker,
	// so any storage failure leaves the check-in safely retryable with zero lost rewards!
	var latestCurr *database.Currencies
	if tier.RewardGold > 0 {
		_, c, err := r.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: "daily_login_gold:" + userID + ":" + today,
			Currency:       database.CurrencyGold,
			Delta:          tier.RewardGold,
			Reason:         "daily_login_reward",
			ReferenceType:  "daily_login",
			ReferenceID:    today,
		})
		if err != nil {
			return tier, nil, r.GetStatus(userID), err
		}
		latestCurr = c
	}
	if tier.RewardTickets > 0 {
		_, c, err := r.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: "daily_login_ticket:" + userID + ":" + today,
			Currency:       database.CurrencyTicket,
			Delta:          int64(tier.RewardTickets),
			Reason:         "daily_login_reward",
			ReferenceType:  "daily_login",
			ReferenceID:    today,
		})
		if err != nil {
			return tier, latestCurr, r.GetStatus(userID), err
		}
		latestCurr = c
	}
	if tier.RewardDiamond > 0 {
		_, c, err := r.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: "daily_login_diamond:" + userID + ":" + today,
			Currency:       database.CurrencyDiamond,
			Delta:          tier.RewardDiamond,
			Reason:         "daily_login_reward",
			ReferenceType:  "daily_login",
			ReferenceID:    today,
		})
		if err != nil {
			return tier, latestCurr, r.GetStatus(userID), err
		}
		latestCurr = c
	}

	r.mu.Lock()
	st = r.getOrInitLocked(userID, today)
	st.streakDay = nextStreak
	st.lastCheckInDate = today
	rec := r.snapshotRecordLocked(userID, st)
	r.mu.Unlock()
	r.persistRecord(rec)

	if latestCurr == nil {
		_, latestCurr, _ = r.store.GetProfileAndCurrencies(ctx, userID)
	}
	return tier, latestCurr, r.GetStatus(userID), nil
}

func (r *RetentionService) ClaimQuest(ctx context.Context, userID, questID string) (DailyQuestState, *database.Currencies, RetentionStatus, error) {
	today := utcDateKey(time.Now())
	r.mu.Lock()
	st := r.getOrInitLocked(userID, today)
	quests := r.buildQuestsLocked(st)
	var target *DailyQuestState
	for i := range quests {
		if quests[i].ID == questID {
			target = &quests[i]
			break
		}
	}
	if target == nil {
		r.mu.Unlock()
		return DailyQuestState{}, nil, r.GetStatus(userID), ErrQuestNotFound
	}
	if target.Claimed {
		r.mu.Unlock()
		return *target, nil, r.GetStatus(userID), ErrQuestAlreadyClaimed
	}
	if target.Progress < target.Target {
		r.mu.Unlock()
		return *target, nil, r.GetStatus(userID), ErrQuestIncomplete
	}
	rewardCopy := *target
	r.mu.Unlock()

	// Credit idempotent currency rewards BEFORE marking quest claimed!
	var latestCurr *database.Currencies
	if rewardCopy.RewardGold > 0 {
		_, c, err := r.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: "daily_quest_gold:" + userID + ":" + today + ":" + questID,
			Currency:       database.CurrencyGold,
			Delta:          rewardCopy.RewardGold,
			Reason:         "daily_quest_reward",
			ReferenceType:  "daily_quest",
			ReferenceID:    questID,
		})
		if err != nil {
			return rewardCopy, nil, r.GetStatus(userID), err
		}
		latestCurr = c
	}
	if rewardCopy.RewardTickets > 0 {
		_, c, err := r.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: "daily_quest_ticket:" + userID + ":" + today + ":" + questID,
			Currency:       database.CurrencyTicket,
			Delta:          int64(rewardCopy.RewardTickets),
			Reason:         "daily_quest_reward",
			ReferenceType:  "daily_quest",
			ReferenceID:    questID,
		})
		if err != nil {
			return rewardCopy, latestCurr, r.GetStatus(userID), err
		}
		latestCurr = c
	}

	r.mu.Lock()
	st = r.getOrInitLocked(userID, today)
	st.claimedQuests[questID] = true
	rewardCopy.Claimed = true
	rec := r.snapshotRecordLocked(userID, st)
	r.mu.Unlock()
	r.persistRecord(rec)

	if latestCurr == nil {
		_, latestCurr, _ = r.store.GetProfileAndCurrencies(ctx, userID)
	}
	return rewardCopy, latestCurr, r.GetStatus(userID), nil
}

func (r *RetentionService) ClaimSeasonTier(ctx context.Context, userID string, tierNum int) (SeasonPassTier, *database.Currencies, RetentionStatus, error) {
	today := utcDateKey(time.Now())
	r.mu.Lock()
	st := r.getOrInitLocked(userID, today)
	sp := r.buildSeasonPassLocked(userID, st)
	var target *SeasonPassTier
	for i := range sp.Tiers {
		if sp.Tiers[i].Tier == tierNum {
			target = &sp.Tiers[i]
			break
		}
	}
	if target == nil {
		r.mu.Unlock()
		return SeasonPassTier{}, nil, r.GetStatus(userID), ErrSeasonTierNotFound
	}
	if target.Claimed {
		r.mu.Unlock()
		return *target, nil, r.GetStatus(userID), ErrSeasonTierClaimed
	}
	if !target.Unlocked {
		r.mu.Unlock()
		return *target, nil, r.GetStatus(userID), ErrSeasonTierLocked
	}
	ckey := seasonClaimKey(tierNum)
	targetCopy := *target
	r.mu.Unlock()

	var latestCurr *database.Currencies
	if targetCopy.RewardGold > 0 {
		_, c, err := r.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: "season_pass_gold:" + userID + ":" + ckey,
			Currency:       database.CurrencyGold,
			Delta:          targetCopy.RewardGold,
			Reason:         "season_pass_reward",
			ReferenceType:  "season_pass",
			ReferenceID:    ckey,
		})
		if err != nil {
			return targetCopy, nil, r.GetStatus(userID), err
		}
		latestCurr = c
	}
	if targetCopy.RewardDiamond > 0 {
		_, c, err := r.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: "season_pass_diamond:" + userID + ":" + ckey,
			Currency:       database.CurrencyDiamond,
			Delta:          targetCopy.RewardDiamond,
			Reason:         "season_pass_reward",
			ReferenceType:  "season_pass",
			ReferenceID:    ckey,
		})
		if err != nil {
			return targetCopy, latestCurr, r.GetStatus(userID), err
		}
		latestCurr = c
	}
	if targetCopy.RewardTickets > 0 {
		_, c, err := r.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: "season_pass_ticket:" + userID + ":" + ckey,
			Currency:       database.CurrencyTicket,
			Delta:          int64(targetCopy.RewardTickets),
			Reason:         "season_pass_reward",
			ReferenceType:  "season_pass",
			ReferenceID:    ckey,
		})
		if err != nil {
			return targetCopy, latestCurr, r.GetStatus(userID), err
		}
		latestCurr = c
	}

	r.mu.Lock()
	st = r.getOrInitLocked(userID, today)
	st.claimedQuests[ckey] = true
	targetCopy.Claimed = true
	rec := r.snapshotRecordLocked(userID, st)
	r.mu.Unlock()
	r.persistRecord(rec)

	if latestCurr == nil {
		_, latestCurr, _ = r.store.GetProfileAndCurrencies(ctx, userID)
	}
	return targetCopy, latestCurr, r.GetStatus(userID), nil
}
