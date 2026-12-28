# Regression fixtures

The application and its existing tests were left untouched. These are source listings for the isolated checks. Use only in a disposable copy. The failure expectations are deliberate. The regional award and season rules need product confirmation. Do not point a harness at a shared service.

## Go

The copy had an additional file at `backend/audit/audit_test.go`. The memory run used `go test -count=1 -race -v ./audit` with the test database variable unset. For the database comparison, only `go test -count=1 -v ./audit -run '^TestStore$'` was run with TEST_DATABASE_URL pointing at an empty local gal_audit database migrated through 000008. The fixture checks the loopback host, port 39872 and disposable database name. No credential values are needed here. The only receipt verifier used in these added checks is a local test double.

```go
package audit_test

import (
	"context"
	"fmt"
	"galatama/backend/internal/database"
	"galatama/backend/internal/economy"
	"galatama/backend/internal/inventory"
	"galatama/backend/internal/leaderboard"
	"galatama/backend/internal/matchmaking"
	"galatama/backend/internal/room"
	"galatama/backend/internal/server"
	"galatama/backend/internal/shop"
	"github.com/jackc/pgx/v5"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"
)

var ctx = context.Background()

type player string

func (p player) PlayerID() string    { return string(p) }
func (p player) SessionID() string   { return "audit" + string(p) }
func (p player) SendRaw([]byte) bool { return true }
func check(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}
func fixture(t *testing.T, s database.Store) (*server.Instance, string, string) {
	c, cancel := context.WithCancel(ctx)
	inst := server.NewInstance(server.Options{RootCtx: c, Store: s})
	t.Cleanup(func() { inst.Matchmaking.ShutdownAllRooms(); cancel() })
	g, err := inst.Auth.RegisterOrRecoverGuest(ctx, "TestAngler", "", "")
	check(t, err)
	return inst, g.User.ID, g.AccessToken
}
func post(i *server.Instance, token, endpoint, body string) int {
	w := httptest.NewRecorder()
	r := httptest.NewRequest("POST", "/api/v1/"+endpoint, strings.NewReader(body))
	r.Header.Set("Authorization", "Bearer "+token)
	i.Handler.ServeHTTP(w, r)
	return w.Code
}
func balance(t *testing.T, i *server.Instance, u string) *database.Currencies {
	c, e := i.Economy.GetBalances(ctx, u)
	check(t, e)
	return c
}
func qty(t *testing.T, s database.Store, u string) int {
	a, e := s.ListPlayerInventory(ctx, u)
	check(t, e)
	n := 0
	for _, b := range a {
		if b.ItemType == "bait_ingredient" {
			n += b.Quantity
		}
	}
	return n
}

type fault struct{ database.Store }

func (s fault) ApplyCurrencyMutation(context.Context, database.CurrencyMutation) (*database.CurrencyTransaction, *database.Currencies, error) {
	return nil, nil, context.DeadlineExceeded
}
func (s fault) SaveBaitRecipe(context.Context, database.BaitRecipe) (*database.BaitRecipe, error) {
	return nil, context.DeadlineExceeded
}
func recipe(n int) inventory.CraftParams {
	return inventory.CraftParams{RecipeName: "Test Mix", Ingredients: map[string]int{"ing_pelet_halus": n, "ing_tepung_pengikat": 1, "ing_essen_lele": 1}, LiquidRatio: 0.5, KneadLevel: 0.55, BaitSize: "medium", SaveRecipe: true}
}
func TestDailyFailure(t *testing.T) {
	s := database.NewMemoryStore()
	i, u, _ := fixture(t, s)
	b := balance(t, i, u)
	_, _, _, e := economy.NewRetentionService(fault{s}).ClaimDailyCheckIn(ctx, u)
	if e == nil {
		t.Fatal("fault missing")
	}
	_, _, _, e = economy.NewRetentionService(s).ClaimDailyCheckIn(ctx, u)
	if e != nil {
		t.Errorf("retry=%v, net gold=%d", e, balance(t, i, u).GoldBalance-b.GoldBalance)
	}
}
func TestSeasonFailure(t *testing.T) {
	s := database.NewMemoryStore()
	i, u, token := fixture(t, fault{s})
	b := balance(t, i, u)
	a := post(i, token, "season-pass/claim", `{"tier":1}`)
	i.Store = s
	r := post(i, token, "season-pass/claim", `{"tier":1}`)
	if r != 200 {
		t.Errorf("first=%d retry=%d net gold=%d", a, r, balance(t, i, u).GoldBalance-b.GoldBalance)
	}
}
func TestRecipeFailure(t *testing.T) {
	s := database.NewMemoryStore()
	_, u, _ := fixture(t, s)
	before := qty(t, s, u)
	_, _, _, e := inventory.NewService(fault{s}).CraftOplosanWithParams(ctx, u, recipe(2))
	if e != nil && qty(t, s, u) != before {
		t.Errorf("error=%v ingredient delta=%d", e, qty(t, s, u)-before)
	}
}
func TestBadResponseToUnavailableGuest(t *testing.T) {
	i, u, _ := fixture(t, nil)
	g, e := i.Auth.RegisterOrRecoverGuest(ctx, "TestAngler", "", "")
	check(t, e)
	j, _, _ := fixture(t, nil)
	h, e := j.Auth.RegisterOrRecoverGuest(ctx, "TestAngler", g.GuestDeviceID, g.GuestSecret)
	if e == nil && h.User.ID != g.User.ID && h.User.ID != u {
		t.Error("unknown recovery silently created a replacement account")
	}
}
func join(i *server.Instance, rm *room.Room, u string) error {
	_, _, e := i.Matchmaking.JoinPlayerToRoom(ctx, "direct", "pond_subang", room.TypeTournament, rm.ID(), "", "", room.JoinRequest{PlayerID: u, DisplayName: "Tester", Subscriber: player(u)})
	return e
}
func TestFullRoom(t *testing.T) {
	i, _, _ := fixture(t, nil)
	rm, e := i.Matchmaking.CreateRoom(ctx, matchmaking.CreateRoomSpec{PondID: "pond_subang", RoomType: room.TypeTournament, MaxPlayers: 2, DurationSeconds: 600})
	check(t, e)
	for n := 0; n < 3; n++ {
		g, e := i.Auth.RegisterOrRecoverGuest(ctx, fmt.Sprintf("Tester%d", n), "", "")
		check(t, e)
		u := g.User.ID
		b := balance(t, i, u).TicketBalance
		e = join(i, rm, u)
		if n < 2 {
			check(t, e)
		} else if e == nil || balance(t, i, u).TicketBalance != b {
			t.Errorf("admission=%v tickets %d -> %d", e, b, balance(t, i, u).TicketBalance)
		}
	}
}
func TestStore(t *testing.T) {
	var s database.Store = database.NewMemoryStore()
	var conn *pgx.Conn
	if url := os.Getenv("TEST_DATABASE_URL"); url != "" {
		if !strings.HasSuffix(url, "/gal_audit?sslmode=disable") || !strings.Contains(url, "@127.0.0.1:39872/") {
			t.Fatal("use disposable local gal_audit database only")
		}
		pg, e := database.NewPostgresStore(ctx, url)
		check(t, e)
		s = pg
		conn, e = pgx.Connect(ctx, url)
		check(t, e)
		t.Cleanup(func() { conn.Close(ctx); pg.Close() })
	}
	i, u, token := fixture(t, s)
	t.Run("IngredientRetry", func(t *testing.T) {
		before := balance(t, i, u).GoldBalance
		n := qty(t, s, u)
		for j := 0; j < 2; j++ {
			_, _, e := i.Shop.BuyBaitIngredient(ctx, u, "ing_pelet_halus", 1, "restock-"+u)
			check(t, e)
		}
		if qty(t, s, u) != n+1 {
			t.Errorf("one logical purchase, ingredient delta=%d gold delta=%d", qty(t, s, u)-n, balance(t, i, u).GoldBalance-before)
		}
	})
	t.Run("VIPDuration", func(t *testing.T) {
		_, e := s.SetVIPStatus(ctx, u, 1, time.Now().Add(-time.Hour))
		check(t, e)
		if status := post(i, token, "season-pass/claim", `{"tier":1,"track":"vip"}`); status == 200 {
			t.Error("expired membership still gets VIP reward")
		}
		_, _, e = s.ApplyCurrencyMutation(ctx, database.CurrencyMutation{UserID: u, IdempotencyKey: "fund-" + u, Currency: database.CurrencyDiamond, Delta: 250, Reason: "test"})
		check(t, e)
		a, _, e := i.Shop.BuyVIPPass(ctx, u, 30, "thirty-"+u)
		check(t, e)
		b, _, e := i.Shop.BuyVIPPass(ctx, u, 7, "seven-"+u)
		check(t, e)
		if b.VIPExpiresAt.Before(*a.VIPExpiresAt) {
			t.Errorf("7-day renewal reduced remaining time by %.1f days", a.VIPExpiresAt.Sub(*b.VIPExpiresAt).Hours()/24)
		}
	})
	t.Run("SeasonCatalog", func(t *testing.T) {
		b := balance(t, i, u).GoldBalance
		a := post(i, token, "season-pass/claim", `{"tier":1}`)
		c := post(i, token, "retention/claim-season-tier", `{"tier":1}`)
		if a == 200 && c == 200 {
			t.Errorf("two independent tier-1 grants, gold delta=%d", balance(t, i, u).GoldBalance-b)
		}
	})
	t.Run("RecipeHistory", func(t *testing.T) {
		a, _, p, e := i.Inventory.CraftOplosanWithParams(ctx, u, recipe(2))
		check(t, e)
		b, _, _, e := i.Inventory.CraftOplosanWithParams(ctx, u, recipe(1))
		check(t, e)
		if b.ItemID == a.ItemID {
			t.Fatal("need distinct items")
		}
		after := inventory.NewService(s).LookupBaitProfileForPlayer(u, a.ItemID)
		if len(after.IngredientIDs) != len(p.IngredientIDs) {
			t.Errorf("original ingredient count %d after cold reload %d", len(p.IngredientIDs), len(after.IngredientIDs))
		}
	})
	t.Run("History", func(t *testing.T) {
		a := database.FishingAttempt{UserID: u, EncounterID: "fish-" + u, PondID: "pond_subang", RodID: "rod_bamboo_starter", Outcome: "landed", StationNumber: 1}
		c := database.CatchRecord{EncounterID: a.EncounterID, UserID: u, PondID: a.PondID, SpeciesID: "ikan_mas", SpeciesName: "Ikan Mas", Rarity: "common", WeightKg: 2, LengthCm: 35, HookLocation: "mouth", IsValidCatch: true, GoldAwarded: 20, XPAwarded: 5, CaughtAt: time.Now()}
		_, _, _, _, e := s.RecordLandedCatch(ctx, a, c, "reward-"+u)
		check(t, e)
		h, e := s.ListRecentCatches(ctx, u, 2)
		check(t, e)
		if len(h) != 1 {
			t.Fatalf("got %d history rows", len(h))
		}
		if !h[0].IsValidCatch || h[0].HookLocation != "mouth" || h[0].SpeciesName == "" {
			t.Errorf("valid=%v hook=%q species name=%q", h[0].IsValidCatch, h[0].HookLocation, h[0].SpeciesName)
		}
		for _, o := range []string{"foul_hooked", "rod_snapped", "bait_dissolved", "rejected_bait", "hook_slipped", "escaped"} {
			a.Outcome = o
			a.EncounterID = o + "-" + u
			if e := s.RecordFishingAttempt(ctx, a); e != nil {
				t.Errorf("%s -> %v", o, e)
			}
		}
	})
	t.Run("ClanExit", func(t *testing.T) {
		c, e := i.Clan.Create(ctx, u, strings.ToUpper(u[:5]), "TestClan"+u[:6], "")
		check(t, e)
		check(t, i.Clan.Leave(ctx, u))
		cs, e := i.Clan.List(ctx)
		check(t, e)
		for _, v := range cs {
			if c.ID == v.ID {
				t.Errorf("empty clan remains with count=%d", v.MemberCount)
			}
		}
	})
	if conn != nil {
		t.Run("TournamentEntry", func(t *testing.T) {
			rm, e := i.Matchmaking.CreateRoom(ctx, matchmaking.CreateRoomSpec{PondID: "pond_subang", RoomType: room.TypeTournament, MaxPlayers: 50, DurationSeconds: 600, RankingMode: "heaviest_single"})
			check(t, e)
			b := balance(t, i, u).TicketBalance
			check(t, join(i, rm, u))
			var n, m int
			check(t, conn.QueryRow(ctx, "select count(distinct t.id),count(e.user_id) from tournaments t left join tournament_entries e on e.tournament_id=t.id where t.room_id=$1", rm.ID()).Scan(&n, &m))
			if m != 1 {
				t.Errorf("tournaments=%d entry rows=%d ticket delta=%d", n, m, balance(t, i, u).TicketBalance-b)
			}
		})
	}
}
func TestConcurrentRetry(t *testing.T) {
	i, u, _ := fixture(t, nil)
	n := qty(t, i.Store, u)
	g := balance(t, i, u).GoldBalance
	results := make(chan error, 8)
	for j := 0; j < 8; j++ {
		go func() {
			_, _, e := i.Shop.BuyBaitIngredient(ctx, u, "ing_pelet_halus", 1, "one-request-"+u)
			results <- e
		}()
	}
	for j := 0; j < 8; j++ {
		check(t, <-results)
	}
	if delta := qty(t, i.Store, u) - n; delta != 1 {
		t.Errorf("8 copies of same purchase returned %d items for %d gold", delta, g-balance(t, i, u).GoldBalance)
	}
}
func TestExpiredTournament(t *testing.T) {
	i, _, _ := fixture(t, nil)
	rm, e := i.Matchmaking.CreateRoom(ctx, matchmaking.CreateRoomSpec{PondID: "pond_subang", RoomType: room.TypeTournament, MaxPlayers: 2, DurationSeconds: 10})
	check(t, e)
	time.Sleep(12 * time.Second)
	rooms := i.Matchmaking.ListPublicRooms("pond_subang", room.TypeTournament)
	for _, r := range rooms {
		if r.RoomID == rm.ID() {
			t.Errorf("listed state=%s, remaining=%d, players=%d", r.State, r.RemainingSec, r.CurrentPlayers)
		}
	}
}

type paidOrder struct{}

func (paidOrder) VerifyGooglePlayPurchase(context.Context, string, string) (string, error) {
	return "order-1", nil
}
func TestRepeatedOrder(t *testing.T) {
	i, u, _ := fixture(t, nil)
	m := shop.NewMonetizationService(i.Store, paidOrder{}, "")
	_, a, p, e := m.VerifyAndFulfillGooglePlay(ctx, u, "com.galatama.vip_monthly", "test-order")
	check(t, e)
	first := *p.VIPExpiresAt
	time.Sleep(20 * time.Millisecond)
	_, b, p2, e := m.VerifyAndFulfillGooglePlay(ctx, u, "com.galatama.vip_monthly", "test-order")
	check(t, e)
	if b.DiamondBalance != a.DiamondBalance || !p2.VIPExpiresAt.Equal(first) {
		t.Errorf("same verified purchase changes VIP expiry by %v, diamond delta=%d", p2.VIPExpiresAt.Sub(first), b.DiamondBalance-a.DiamondBalance)
	}
}
func TestFinalizeRetry(t *testing.T) {
	i, u, _ := fixture(t, nil)
	check(t, i.Store.CreateTournamentRecord(ctx, database.TournamentRecord{ID: "round1"}))
	result := []database.TournamentResultRecord{{UserID: u, FinalRank: 1, TournamentID: "round1"}}
	for j := 0; j < 2; j++ {
		check(t, i.Store.FinalizeTournamentResults(ctx, "round1", result))
	}
	p, _, e := i.Store.GetProfileAndCurrencies(ctx, u)
	check(t, e)
	if p.TournamentsWon != 1 {
		t.Errorf("one tournament wins=%d", p.TournamentsWon)
	}
}
func TestBankTotals(t *testing.T) {
	b := leaderboard.NewBoard(leaderboard.ModeTotalWeight)
	b.RecordCatchWithMeta("p", "Player", "", "ikan_mas", 4, 3, false, time.Now())
	b.RecordCatchWithMeta("p", "Player", "", "ikan_mas", 1, 40, false, time.Now())
	c := b.CategoriesSnapshot()
	if c.TotalWilayahA == nil || c.TotalWilayahB == nil || c.TotalWilayahB.TotalWeightKg != 1 {
		t.Errorf("station 3 catch 4kg, station 40 catch 1kg, A=%v B=%v", c.TotalWilayahA, c.TotalWilayahB)
	}
}

```

## Client transition tests

Use the script as an external Godot 4.5.1 SceneTree with the copied client, an isolated HOME and a fresh test profile. The event check needs a fresh loopback server selected with --server after the Godot argument separator. The renderer check needs a window and writes its screenshot to user:// in this listing. The other checks can use --headless. Keep the controller test disconnected.

```gdscript
extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	change_scene_to_file("res://scenes/main/Main.tscn")
	await scene_changed
	await process_frame
	var ui=current_scene.get_node("MultiplayerHUD")
	var fc=current_scene.get_node("GameplayControllers/FightController")
	var tc=current_scene.get_node("GameplayControllers/TournamentController")
	var rm=root.get_node("RoomManager")
	var net=root.get_node("NetworkManager")
	var inv=root.get_node("InventoryController")
	var auth=root.get_node("AuthenticationManager")
	rm.current_mode=rm.GameMode.ONLINE_MULTIPLAYER
	rm.current_room_id="fixture"
	rm.current_room_type="tournament"
	ui._on_room_joined({})
	tc._on_ws_message("TOURNAMENT_STATE",{"state":"ENDING","remaining_sec":0},{})
	print("END frame=",ui._round_clock_lbl.text)
	await process_frame
	await process_frame
	print("END after process=",ui._round_clock_lbl.text)
	fc._on_ws_message("FIGHT_STATE",{"encounter_id":"fixture","can_land":true},{})
	rm.leave_online_room()
	await process_frame
	print("AFTER_LEAVE mode=",rm.current_mode," is_fighting=",fc.is_fighting," can_land=",fc.can_land," retains_id=",fc.active_encounter_id=="fixture")
	rm.current_mode=rm.GameMode.ONLINE_MULTIPLAYER
	rm.current_room_id="expired_room"
	ui._on_room_joined({})
	ui._on_ws_disconnected("offline")
	rm._on_socket_authenticated({})
	ui._on_ws_authenticated({})
	print("NORESUME mode=",rm.current_mode," stale_id=",rm.current_room_id=="expired_room"," lobby=",ui._lobby_panel.visible," HUD=",ui._ingame_hud_root.visible," reconnect=",ui._reconnect_banner.visible)
	rm.leave_online_room()
	var feedback=[]
	inv.action_feedback.connect(func(m): feedback.append(m))
	auth.refresh_token="fixture"
	inv._mut_inflight=true
	inv._on_mut_completed(0,401,PackedStringArray(),"{}".to_utf8_buffer())
	print("401 inflight=",inv._mut_inflight," queue=",inv._mut_queue.size()," feedback=",feedback.size())
	auth.refresh_token=""
	inv._on_mut_completed(0,200,PackedStringArray(),"{}".to_utf8_buffer())
	print("EMPTY_MUTATION feedback=",feedback)
	current_scene.queue_free()
	await create_timer(0.25).timeout
	quit()

```

## Upcoming event button

Use the script as an external Godot 4.5.1 SceneTree with the copied client, an isolated HOME and a fresh test profile. The event check needs a fresh loopback server selected with --server after the Godot argument separator. The renderer check needs a window and writes its screenshot to user:// in this listing. The other checks can use --headless. Keep the controller test disconnected.

```gdscript
extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	change_scene_to_file("res://scenes/main/Main.tscn")
	await scene_changed
	await process_frame
	var ui=current_scene.get_node("MultiplayerHUD")
	var auth=root.get_node("AuthenticationManager")
	var eco=root.get_node("EconomyController")
	var rm=root.get_node("RoomManager")
	var net=root.get_node("NetworkManager")
	var inv=root.get_node("InventoryController")
	ui._name_input.text="EventTester"
	ui._on_guest_login_pressed()
	for n in range(100):
		if net.is_socket_authenticated() and not rm.scheduled_event.is_empty(): break
		await create_timer(0.1).timeout
	await create_timer(0.4).timeout
	print("AUTH_SOCKET=",net.is_socket_authenticated()," upcoming=",not ui._event_is_live," seconds=",int(ui._event_countdown_sec)," enabled=",not ui._event_join_btn.disabled," visible=",ui._event_join_btn.is_visible_in_tree()," tickets=",eco.ticket_balance)
	if ui._event_join_btn.is_visible_in_tree() and not ui._event_join_btn.disabled:
		ui._event_join_btn.pressed.emit()
		await create_timer(1.6).timeout
		print("JOIN type=",rm.current_room_type," HUD tickets=",eco.ticket_balance," timer=",ui._round_clock_lbl.text)
		inv.fetch_inventory()
		await create_timer(0.4).timeout
		print("AFTER MANUAL REFRESH tickets=",eco.ticket_balance)
		ui._on_leave_pressed()
		await create_timer(0.25).timeout
		print("LEFT lobby=",ui._lobby_panel.visible)
	net.disconnect_cleanly()
	current_scene.queue_free()
	await create_timer(0.3).timeout
	quit()

```

## Renderer scaling

Use the script as an external Godot 4.5.1 SceneTree with the copied client, an isolated HOME and a fresh test profile. The event check needs a fresh loopback server selected with --server after the Godot argument separator. The renderer check needs a window and writes its screenshot to user:// in this listing. The other checks can use --headless. Keep the controller test disconnected.

```gdscript
extends SceneTree
func _initialize():
	call_deferred("run")
func snap(n):
	await process_frame
	await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image()
	img.save_png("user://"+n+".png")
func run():
	root.size=Vector2i(1280,720)
	var t0 = Time.get_ticks_msec()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	while current_scene == null or current_scene.name!="Main":
		await process_frame
	await RenderingServer.frame_post_draw
	print("AUTH ms=",Time.get_ticks_msec()-t0," size=",root.size)
	var ui=current_scene.get_node("MultiplayerHUD")
	var auth=root.get_node("AuthenticationManager")
	var rm=root.get_node("RoomManager")
	var gfx=root.get_node("GraphicsSettingsManager")
	var net=root.get_node("NetworkManager")
	var loc=root.get_node("LocalizationManager")
	loc.set_language("en")
	await create_timer(0.28).timeout
	var ts=Time.get_ticks_msec()
	ui._on_offline_practice_pressed()
	await RenderingServer.frame_post_draw
	print("PRACTICE ms=",Time.get_ticks_msec()-ts)
	if ui._tutorial_overlay!=null: ui._tutorial_overlay.visible=false
	await create_timer(1.0).timeout
	var h=rm._local_player._humanoid
	print("MESHES peci=",h._peci_mesh!=null," bucket=",h._bucket_mesh!=null," glasses=",h._glasses_mesh!=null," lids=",h._eyelid_mesh!=null," faces=",h._face_materials.size())
	for size in [0,9,24,49]:
		var level=0
		gfx.apply_preset(0,false)
		if size>0:
			var spawn=Time.get_ticks_msec()
			for j in range(1,51):
				if j==13 or rm._remote_players.has("sim"+str(j)): continue
				if rm._remote_players.size()>=size: break
				var pos=rm.get_station_world_position(j)
				rm._upsert_remote_player({"player_id":"sim"+str(j),"display_name":"Fixture "+str(j),"station_id":j,"x":pos.x,"y":pos.y,"z":pos.z,"yaw":rm.get_station_yaw(j),"rod_equipped":true,"has_bobber":true,"bobber_x":pos.x,"bobber_z":pos.z*0.25,"fishing_state":"waiting_bite"})
			await RenderingServer.frame_post_draw
			print("REMOTE=",rm._remote_players.size()," first frame ms=",Time.get_ticks_msec()-spawn)
			await create_timer(0.6).timeout
			if size==49: await snap("crowd49")
		gfx.apply_preset(level,false)
		await create_timer(1.0).timeout
		var dt=[]
		var now=Time.get_ticks_usec()
		var start=now
		while Time.get_ticks_usec()-start<5000000:
			await process_frame
			var next=Time.get_ticks_usec()
			dt.append((next-now)*0.001)
			now=next
		dt.sort()
		print("PROFILE ",gfx.preset_name()," n=",dt.size()," fps=",snappedf(dt.size()*1000000.0/(now-start),0.1)," median_ms=",dt[dt.size()/2]," p95_ms=",dt[int(dt.size()*0.95)]," p99_ms=",dt[int(dt.size()*0.99)]," draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," prim=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," vram=",Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)," tex=",Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)," nodes=",get_node_count()," ram=",Performance.get_monitor(Performance.MEMORY_STATIC)," physics=",Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))
	ui._on_leave_pressed()
	await create_timer(0.35).timeout
	print("LEAVE practice auth=",ui._auth_panel.visible," lobby=",ui._lobby_panel.visible," HUD=",ui._ingame_hud_root.visible," mode=",rm.current_mode)
	print("AFTER LEAVE nodes=",get_node_count()," ram=",Performance.get_monitor(Performance.MEMORY_STATIC))
	current_scene.queue_free()
	await create_timer(0.35).timeout
	quit()

```

## Startup timing

Use the script as an external Godot 4.5.1 SceneTree with the copied client, an isolated HOME and a fresh test profile. The event check needs a fresh loopback server selected with --server after the Godot argument separator. The renderer check needs a window and writes its screenshot to user:// in this listing. The other checks can use --headless. Keep the controller test disconnected.

```gdscript
extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	var start = Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 5500:
		await process_frame
		if current_scene != null and current_scene.name == "Main":
			var pond = current_scene.get_node_or_null("PondArena")
			print("MAIN_READY ms=", Time.get_ticks_msec()-start, " pond_script=", pond != null and pond.get_script() != null, " hud=", current_scene.has_node("MultiplayerHUD"))
			await create_timer(0.2).timeout
			quit(0)
			return
	print("NO_MAIN ",current_scene)
	quit(2)

```
