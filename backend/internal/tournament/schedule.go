package tournament

import "time"

// ScheduledEvent represents a daily recurring Galatama Akbar tournament slot in WIB (UTC+7).
type ScheduledEvent struct {
	EventID         string `json:"event_id"`
	Title           string `json:"title"`
	PondID          string `json:"pond_id"`
	RankingMode     string `json:"ranking_mode"`
	StartHourWIB    int    `json:"start_hour_wib"`
	StartMinuteWIB  int    `json:"start_minute_wib"`
	DurationMinutes int    `json:"duration_minutes"`
	EntryTicketCost int    `json:"entry_ticket_cost"`
	BonusGoldPot    int64  `json:"bonus_gold_pot"`
	StartsAtISO     string `json:"starts_at_iso"`
	EndsAtISO       string `json:"ends_at_iso"`
	IsActive        bool   `json:"is_active"`
}

// DailyScheduleView is returned to clients so Lobby can show live countdown & 1-tap Join Event.
type DailyScheduleView struct {
	Timezone      string           `json:"timezone"`
	ServerTimeWIB string           `json:"server_time_wib"`
	ActiveEvent   *ScheduledEvent  `json:"active_event,omitempty"`
	NextEvent     *ScheduledEvent  `json:"next_event,omitempty"`
	StartsInSec   int              `json:"starts_in_sec"`
	EndsInSec     int              `json:"ends_in_sec"`
	Schedule      []ScheduledEvent `json:"schedule"`
}

type slotSpec struct {
	id          string
	title       string
	pondID      string
	rankingMode string
	hour        int
	minute      int
	durationMin int
	ticketCost  int
	bonusGold   int64
}

var dailyAkbarSlots = []slotSpec{
	{
		id:          "galatama_pagi_subang",
		title:       "Galatama Pagi Subang Jaya",
		pondID:      "pond_subang",
		rankingMode: "heaviest_single",
		hour:        9,
		minute:      0,
		durationMin: 120,
		ticketCost:  1,
		bonusGold:   400,
	},
	{
		id:          "galatama_sore_jakarta",
		title:       "Galatama Sore Piala Jakarta",
		pondID:      "pond_jakarta_lele",
		rankingMode: "heaviest_single",
		hour:        16,
		minute:      0,
		durationMin: 120,
		ticketCost:  1,
		bonusGold:   500,
	},
	{
		id:          "galatama_malam_bogor_vip",
		title:       "Galatama Akbar Indukan Bogor VIP",
		pondID:      "pond_bogor_vip",
		rankingMode: "heaviest_single",
		hour:        19,
		minute:      30,
		durationMin: 90,
		ticketCost:  1,
		bonusGold:   800,
	},
	{
		id:          "galatama_monster_bekasi",
		title:       "Galatama Monster Malam Bekasi",
		pondID:      "pond_bekasi",
		rankingMode: "total_weight",
		hour:        21,
		minute:      30,
		durationMin: 120,
		ticketCost:  1,
		bonusGold:   650,
	},
}

// BuildDailySchedule computes active and upcoming Galatama Akbar windows in WIB (UTC+7).
func BuildDailySchedule(now time.Time) DailyScheduleView {
	wib := time.FixedZone("WIB", 7*3600)
	local := now.In(wib)
	y, m, d := local.Date()

	view := DailyScheduleView{
		Timezone:      "WIB (UTC+7)",
		ServerTimeWIB: local.Format("15:04:05 WIB"),
		Schedule:      make([]ScheduledEvent, 0, len(dailyAkbarSlots)),
	}

	var active *ScheduledEvent
	var next *ScheduledEvent
	var nextStart time.Time
	var activeEnd time.Time

	for _, sp := range dailyAkbarSlots {
		st := time.Date(y, m, d, sp.hour, sp.minute, 0, 0, wib)
		en := st.Add(time.Duration(sp.durationMin) * time.Minute)
		isAct := !local.Before(st) && local.Before(en)
		ev := ScheduledEvent{
			EventID:         sp.id,
			Title:           sp.title,
			PondID:          sp.pondID,
			RankingMode:     sp.rankingMode,
			StartHourWIB:    sp.hour,
			StartMinuteWIB:  sp.minute,
			DurationMinutes: sp.durationMin,
			EntryTicketCost: sp.ticketCost,
			BonusGoldPot:    sp.bonusGold,
			StartsAtISO:     st.Format(time.RFC3339),
			EndsAtISO:       en.Format(time.RFC3339),
			IsActive:        isAct,
		}
		view.Schedule = append(view.Schedule, ev)
		if isAct && active == nil {
			cp := ev
			active = &cp
			activeEnd = en
		} else if st.After(local) && next == nil {
			cp := ev
			next = &cp
			nextStart = st
		}
	}

	// If all slots today have passed, wrap to tomorrow's first slot
	if next == nil && len(dailyAkbarSlots) > 0 {
		sp := dailyAkbarSlots[0]
		st := time.Date(y, m, d+1, sp.hour, sp.minute, 0, 0, wib)
		en := st.Add(time.Duration(sp.durationMin) * time.Minute)
		cp := ScheduledEvent{
			EventID:         sp.id,
			Title:           sp.title,
			PondID:          sp.pondID,
			RankingMode:     sp.rankingMode,
			StartHourWIB:    sp.hour,
			StartMinuteWIB:  sp.minute,
			DurationMinutes: sp.durationMin,
			EntryTicketCost: sp.ticketCost,
			BonusGoldPot:    sp.bonusGold,
			StartsAtISO:     st.Format(time.RFC3339),
			EndsAtISO:       en.Format(time.RFC3339),
			IsActive:        false,
		}
		next = &cp
		nextStart = st
	}

	view.ActiveEvent = active
	view.NextEvent = next
	if active != nil {
		rem := int(activeEnd.Sub(local).Seconds())
		if rem < 0 {
			rem = 0
		}
		view.EndsInSec = rem
	}
	if next != nil {
		rem := int(nextStart.Sub(local).Seconds())
		if rem < 0 {
			rem = 0
		}
		view.StartsInSec = rem
	}
	return view
}

// IsScheduledEventActive validates whether a given scheduled Galatama Akbar event_id is currently within its active WIB window.
func IsScheduledEventActive(eventID string, now time.Time) (*ScheduledEvent, bool) {
	if eventID == "" {
		return nil, false
	}
	view := BuildDailySchedule(now)
	for i := range view.Schedule {
		if view.Schedule[i].EventID == eventID {
			ev := view.Schedule[i]
			return &ev, ev.IsActive
		}
	}
	return nil, false
}
