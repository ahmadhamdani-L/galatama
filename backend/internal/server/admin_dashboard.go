package server

import (
	"crypto/subtle"
	"errors"
	"net/http"
	"strings"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/tournament"
)

func (inst *Instance) isValidAdminKey(r *http.Request) bool {
	if inst.AdminAPIKey == "" {
		return false
	}
	hdrKey := strings.TrimSpace(r.Header.Get("X-Admin-Key"))
	return len(hdrKey) == len(inst.AdminAPIKey) && subtle.ConstantTimeCompare([]byte(hdrKey), []byte(inst.AdminAPIKey)) == 1
}

func (inst *Instance) requireAdmin(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if !inst.isValidAdminKey(r) {
			writeError(w, http.StatusForbidden, "ERR_ADMIN_FORBIDDEN", "valid X-Admin-Key header required")
			return
		}
		next(w, r)
	}
}

func (inst *Instance) handleAdminOverview(w http.ResponseWriter, r *http.Request) {
	season, _ := inst.Seasons.EnsureCurrent(r.Context(), time.Now().UTC())
	funnel, errCount, _ := inst.LiveOps.TelemetrySummary(10)
	rmm := inst.Matchmaking.AggregateRoomMetrics()
	m := inst.Gateway.Metrics()

	var reportOpen int
	if ms, ok := inst.Store.(database.ModerationStore); ok {
		if reps, err := ms.ListChatReports(r.Context(), 100); err == nil {
			for _, rep := range reps {
				if rep.Status == "" || rep.Status == "open" {
					reportOpen++
				}
			}
		}
	}

	writeJSON(w, http.StatusOK, map[string]any{
		"uptime_sec":          int64(time.Since(inst.StartedAt).Seconds()),
		"storage_mode":        inst.Store.Mode(),
		"coordinator_mode":    inst.Coordinator.Mode(),
		"active_rooms":        inst.Matchmaking.ActiveRoomCount(),
		"active_players":      inst.Matchmaking.ActivePlayerCount(),
		"connected_sockets":   m.ConnectedSockets.Load(),
		"active_encounters":   rmm.ActiveEncounters,
		"valid_catches_total": rmm.ValidCatches,
		"foul_hooks_total":    rmm.FoulHooks,
		"open_chat_reports":   reportOpen,
		"security_events":     len(inst.Auditor.RecentEvents()),
		"push_devices":        inst.LiveOps.PushTokenCount(),
		"client_errors_total": errCount,
		"funnel_counts":       funnel,
		"season":              season,
		"scheduled_event":     tournament.BuildDailySchedule(time.Now().UTC()),
		"rooms":               inst.Matchmaking.ListAllRooms(),
	})
}

func (inst *Instance) handleAdminListPlayers(w http.ResponseWriter, r *http.Request) {
	ms, ok := inst.Store.(database.ModerationStore)
	if !ok {
		writeError(w, http.StatusNotImplemented, "ERR_UNSUPPORTED", "store does not support player directory")
		return
	}
	players, err := ms.ListUsersSummary(r.Context(), 150)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_PLAYERS", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"players": players})
}

func (inst *Instance) handleAdminBanPlayer(w http.ResponseWriter, r *http.Request) {
	inst.setAdminBanState(w, r, true)
}

func (inst *Instance) handleAdminUnbanPlayer(w http.ResponseWriter, r *http.Request) {
	inst.setAdminBanState(w, r, false)
}

func (inst *Instance) setAdminBanState(w http.ResponseWriter, r *http.Request, suspended bool) {
	targetID := strings.TrimSpace(r.PathValue("id"))
	if targetID == "" {
		writeError(w, http.StatusBadRequest, "ERR_MISSING_ID", "player id is required")
		return
	}
	ms, ok := inst.Store.(database.ModerationStore)
	if !ok {
		writeError(w, http.StatusNotImplemented, "ERR_UNSUPPORTED", "store does not support moderation bans")
		return
	}
	var req struct {
		Reason string `json:"reason"`
	}
	_ = decodeJSONBody(r, &req)
	reason := strings.TrimSpace(req.Reason)
	if suspended && reason == "" {
		reason = "Suspended by moderator"
	}
	u, err := ms.SetUserSuspended(r.Context(), targetID, suspended, reason)
	if err != nil {
		writeError(w, http.StatusNotFound, "ERR_NOT_FOUND", err.Error())
		return
	}
	if suspended {
		// Evict from any active room immediately and drop live WebSocket so banned player cannot keep fishing.
		if rid := inst.Matchmaking.ResumableRoomForPlayer(targetID); rid != "" {
			if rm, ok := inst.Matchmaking.GetRoom(rid); ok {
				_ = rm.Leave(r.Context(), targetID, "account_suspended")
			}
		}
		if inst.Gateway != nil {
			inst.Gateway.KickPlayer(targetID, reason)
		}
		inst.Auditor.Record(targetID, "", "admin_ban_player", "high", map[string]any{"reason": reason})
	} else {
		inst.Auditor.Record(targetID, "", "admin_unban_player", "low", nil)
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"user_id":           u.ID,
		"is_suspended":      u.IsSuspended,
		"suspension_reason": u.SuspensionReason,
	})
}

func (inst *Instance) handleAdminListChatReports(w http.ResponseWriter, r *http.Request) {
	ms, ok := inst.Store.(database.ModerationStore)
	if !ok {
		writeJSON(w, http.StatusOK, map[string]any{"reports": []any{}})
		return
	}
	reps, err := ms.ListChatReports(r.Context(), 100)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "ERR_REPORTS", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"reports": reps})
}

func (inst *Instance) handleAdminResolveChatReport(w http.ResponseWriter, r *http.Request) {
	reportID := strings.TrimSpace(r.PathValue("id"))
	if reportID == "" {
		writeError(w, http.StatusBadRequest, "ERR_MISSING_ID", "report id is required")
		return
	}
	var req struct {
		Status string `json:"status"` // resolved | dismissed | banned
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", "invalid request")
		return
	}
	status := strings.TrimSpace(req.Status)
	if status != "resolved" && status != "dismissed" && status != "banned" {
		writeError(w, http.StatusBadRequest, "ERR_STATUS", "invalid report status")
		return
	}
	ms, ok := inst.Store.(database.ModerationStore)
	if !ok {
		writeError(w, http.StatusNotImplemented, "ERR_UNSUPPORTED", "moderation unavailable")
		return
	}
	if err := ms.ResolveChatReport(r.Context(), reportID, status); err != nil {
		if errors.Is(err, database.ErrNotFound) {
			writeError(w, http.StatusNotFound, "ERR_NOT_FOUND", "unknown report")
		} else {
			writeError(w, http.StatusServiceUnavailable, "ERR_REPORTS", "update failed")
		}
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"id": reportID, "status": status})
}

func (inst *Instance) handleAdminTelemetry(w http.ResponseWriter, _ *http.Request) {
	counts, errCount, recent := inst.LiveOps.TelemetrySummary(100)
	writeJSON(w, http.StatusOK, map[string]any{
		"funnel_counts":       counts,
		"client_errors_total": errCount,
		"push_devices":        inst.LiveOps.ListPushTokens(),
		"recent_events":       recent,
	})
}

func (inst *Instance) handleAdminSecurityEvents(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{
		"events": inst.Auditor.RecentEvents(),
	})
}

func (inst *Instance) handleAdminSeasonReset(w http.ResponseWriter, r *http.Request) {
	var req struct {
		NextSeasonName string `json:"next_season_name"`
	}
	_ = decodeJSONBody(r, &req)
	arch, next := inst.Seasons.TriggerRollover(r.Context(), time.Now().UTC(), req.NextSeasonName)
	inst.Auditor.Record("admin", "", "admin_season_reset", "medium", map[string]any{
		"closed_season":   arch.SeasonID,
		"players_awarded": arch.PlayersAwarded,
		"next_season":     next.SeasonID,
	})
	writeJSON(w, http.StatusOK, map[string]any{
		"archived_season": arch,
		"current_season":  next,
	})
}

func (inst *Instance) handleAdminDashboardUI(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write([]byte(adminDashboardHTML))
}

const adminDashboardHTML = `<!doctype html>
<html lang="id">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1"/>
<title>Galatama Indonesia Online — Admin & Moderation Console</title>
<style>
:root{--bg:#0b151e;--card:#122230;--line:#234157;--text:#e8f2f5;--muted:#8bb0c2;--accent:#f2bd3a;--ok:#2ecc71;--bad:#e74c3c}
*{box-sizing:border-box}
body{margin:0;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:var(--bg);color:var(--text)}
header{display:flex;flex-wrap:wrap;gap:12px;align-items:center;justify-content:space-between;padding:16px 24px;border-bottom:1px solid var(--line);background:#0e1b26}
h1{margin:0;font-size:18px;color:var(--accent)}
.auth-bar{display:flex;gap:8px;align-items:center}
input,button{padding:8px 12px;border-radius:8px;border:1px solid var(--line);background:#0b151e;color:var(--text);font-size:13px}
button{cursor:pointer;background:#193549;font-weight:600}
button.primary{background:var(--accent);color:#0b151e;border-color:var(--accent)}
button.danger{background:#6e1e1e;border-color:var(--bad)}
main{padding:20px 24px;max-width:1360px;margin:0 auto;display:grid;gap:18px}
.kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:12px}
.card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:14px 16px}
.kpi-label{font-size:12px;color:var(--muted)}
.kpi-val{font-size:24px;font-weight:700;margin-top:4px}
.grid2{display:grid;grid-template-columns:repeat(auto-fit,minmax(420px,1fr));gap:16px}
table{width:100%;border-collapse:collapse;font-size:12.5px}
th,td{padding:8px 6px;border-bottom:1px solid #1d3547;text-align:left;vertical-align:top}
th{color:var(--muted);font-weight:600}
.pill{display:inline-block;padding:2px 8px;border-radius:999px;font-size:11px;font-weight:700}
.pill.ok{background:#153d29;color:var(--ok)}
.pill.bad{background:#471c1c;color:#ff8a80}
.pill.warn{background:#473715;color:var(--accent)}
#status{font-size:12.5px;color:var(--muted)}
</style>
</head>
<body>
<header>
  <div>
    <h1>Galatama Live-Ops &amp; Moderation Dashboard</h1>
    <div id="status">Masukkan ADMIN_API_KEY untuk memuat data live server.</div>
  </div>
  <div class="auth-bar">
    <input id="adminKey" type="password" placeholder="X-Admin-Key" size="26"/>
    <button class="primary" onclick="connectAdmin()">Muat Data</button>
    <button onclick="resetSeason()">Reset Season</button>
  </div>
</header>
<main>
  <section class="kpis" id="kpis"></section>
  <section class="grid2">
    <div class="card">
      <h3>Active Rooms &amp; Duel 1v1</h3>
      <table><thead><tr><th>Room</th><th>Pond</th><th>Type</th><th>Players</th><th>State</th></tr></thead><tbody id="roomsBody"></tbody></table>
    </div>
    <div class="card">
      <h3>Chat Moderation Reports</h3>
      <table><thead><tr><th>Reported</th><th>Excerpt</th><th>Reason</th><th>Status</th><th>Action</th></tr></thead><tbody id="reportsBody"></tbody></table>
    </div>
  </section>
  <section class="grid2">
    <div class="card">
      <h3>Player Directory &amp; Ban Control</h3>
      <table><thead><tr><th>Angler</th><th>Lvl / Catch</th><th>Status</th><th>Action</th></tr></thead><tbody id="playersBody"></tbody></table>
    </div>
    <div class="card">
      <h3>Telemetry Funnel &amp; Crash Reports</h3>
      <div id="funnelBox" style="margin-bottom:10px;font-size:12.5px;color:var(--muted)"></div>
      <table><thead><tr><th>Time</th><th>Cat</th><th>Event</th><th>Error / Info</th></tr></thead><tbody id="telBody"></tbody></table>
    </div>
  </section>
  <section class="card">
    <h3>Anti-Cheat &amp; Security Audit Events</h3>
    <table><thead><tr><th>Time</th><th>Severity</th><th>Player</th><th>Event</th></tr></thead><tbody id="secBody"></tbody></table>
  </section>
</main>
<script>
const keyInput = document.getElementById('adminKey');
keyInput.value = sessionStorage.getItem('galatama_admin_key') || '';
function hdrs(){return {'Content-Type':'application/json','X-Admin-Key':keyInput.value.trim()};}
async function api(path, opts={}){
  const res = await fetch(path, {...opts, headers:{...hdrs(), ...(opts.headers||{})}});
  const data = await res.json().catch(()=>({}));
  if(!res.ok) throw new Error((data.error&&data.error.message)||('HTTP '+res.status));
  return data;
}
function esc(s){return String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));}
async function connectAdmin(){
  sessionStorage.setItem('galatama_admin_key', keyInput.value.trim());
  const st = document.getElementById('status');
  try{
    st.textContent = 'Memuat metrik live...';
    const [ov, pl, rep, tel, sec] = await Promise.all([
      api('/api/v1/admin/overview'),
      api('/api/v1/admin/players'),
      api('/api/v1/admin/chat-reports'),
      api('/api/v1/admin/telemetry'),
      api('/api/v1/admin/security-events'),
    ]);
    st.textContent = 'Terhubung • Storage: '+ov.storage_mode+' • Season: '+ov.season.season_name;
    const kpiData = [
      ['Online Players', ov.active_players],
      ['Active Rooms', ov.active_rooms],
      ['WebSockets', ov.connected_sockets],
      ['Valid Catches', ov.valid_catches_total],
      ['Open Reports', ov.open_chat_reports],
      ['Push Devices', ov.push_devices],
      ['Client Errors', ov.client_errors_total],
      ['Security Events', ov.security_events],
    ];
    document.getElementById('kpis').innerHTML = kpiData.map(([k,v])=>'<div class="card"><div class="kpi-label">'+esc(k)+'</div><div class="kpi-val">'+esc(v)+'</div></div>').join('');
    document.getElementById('roomsBody').innerHTML = (ov.rooms||[]).map(r=>'<tr><td>'+esc(r.room_id)+'</td><td>'+esc(r.pond_id)+'</td><td>'+esc(r.room_type)+'</td><td>'+r.current_players+'/'+r.max_players+'</td><td>'+esc(r.state)+'</td></tr>').join('') || '<tr><td colspan="5">Tidak ada room aktif</td></tr>';
    document.getElementById('reportsBody').innerHTML = (rep.reports||[]).map(r=>'<tr><td>'+esc(r.reported_user_id)+'</td><td>'+esc(r.message_excerpt)+'</td><td>'+esc(r.reason)+'</td><td><span class="pill '+(r.status==='open'?'warn':'ok')+'">'+esc(r.status||'open')+'</span></td><td><button onclick="resolveReport(\''+esc(r.id)+'\',\'resolved\')">Resolve</button> <button class="danger" onclick="banPlayer(\''+esc(r.reported_user_id)+'\',true)">Ban</button></td></tr>').join('') || '<tr><td colspan="5">Belum ada laporan chat</td></tr>';
    document.getElementById('playersBody').innerHTML = (pl.players||[]).map(p=>'<tr><td><b>'+esc(p.display_name||p.user_id)+'</b><br/><small>'+esc(p.user_id)+'</small></td><td>Lv.'+p.level+' / '+p.total_catches+'</td><td><span class="pill '+(p.is_suspended?'bad':'ok')+'">'+(p.is_suspended?'BANNED':'ACTIVE')+'</span></td><td>'+(p.is_suspended?'<button onclick="banPlayer(\''+esc(p.user_id)+'\',false)">Unban</button>':'<button class="danger" onclick="banPlayer(\''+esc(p.user_id)+'\',true)">Ban</button>')+'</td></tr>').join('') || '<tr><td colspan="4">Belum ada pemain</td></tr>';
    const fc = tel.funnel_counts||{};
    document.getElementById('funnelBox').textContent = 'Funnel: ' + (Object.keys(fc).map(k=>k+'='+fc[k]).join(' | ') || 'belum ada event');
    document.getElementById('telBody').innerHTML = (tel.recent_events||[]).slice(0,20).map(e=>'<tr><td>'+esc((e.created_at||'').slice(11,19))+'</td><td>'+esc(e.category)+'</td><td>'+esc(e.event_name)+'</td><td>'+esc(e.error_message||JSON.stringify(e.metadata||{}))+'</td></tr>').join('') || '<tr><td colspan="4">Belum ada telemetry</td></tr>';
    document.getElementById('secBody').innerHTML = (sec.events||[]).slice(-20).reverse().map(e=>'<tr><td>'+esc((e.timestamp||'').slice(11,19))+'</td><td>'+esc(e.severity)+'</td><td>'+esc(e.player_id)+'</td><td>'+esc(e.event_type)+'</td></tr>').join('') || '<tr><td colspan="4">Tidak ada insiden keamanan</td></tr>';
  }catch(e){
    st.textContent = 'Gagal memuat: ' + e.message;
  }
}
async function banPlayer(uid, suspend){
  const reason = suspend ? (prompt('Alasan ban untuk '+uid+':', 'Pelanggaran aturan / perilaku toksik') || 'Suspended by admin') : '';
  await api('/api/v1/admin/players/'+encodeURIComponent(uid)+'/'+(suspend?'ban':'unban'), {method:'POST', body:JSON.stringify({reason})});
  connectAdmin();
}
async function resolveReport(id, status){
  await api('/api/v1/admin/chat-reports/'+encodeURIComponent(id)+'/resolve', {method:'POST', body:JSON.stringify({status})});
  connectAdmin();
}
async function resetSeason(){
  const nextName = prompt('Nama season baru (kosongkan untuk default otomatis):', '');
  if(nextName === null) return;
  const res = await api('/api/v1/admin/season/reset', {method:'POST', body:JSON.stringify({next_season_name: nextName})});
  alert('Season direset! Hadiah dibagikan ke '+(res.archived_season.players_awarded||0)+' pemain. Season baru: '+res.current_season.season_name);
  connectAdmin();
}
if(keyInput.value) connectAdmin();
</script>
</body>
</html>`
