package server

import (
	_ "embed"
	"net/http"
	"net/mail"
	"strings"
	"time"
	"unicode/utf8"

	"galatama/backend/internal/database"
)

//go:embed privacy.html
var privacyPage string

func (inst *Instance) privacyRoutes(mux *http.ServeMux) {
	inbox, ok := inst.Store.(database.PrivacyInbox)
	mux.HandleFunc("GET /privacy", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'")
		_, _ = w.Write([]byte(privacyPage))
	})
	mux.HandleFunc("GET /delete-account", func(w http.ResponseWriter, r *http.Request) { http.Redirect(w, r, "/privacy#hapus", http.StatusFound) })
	mux.HandleFunc("POST /privacy/request", inst.rateLimitHTTP(4, time.Hour, func(w http.ResponseWriter, r *http.Request) {
		if !ok {
			http.Error(w, "Layanan sedang tidak tersedia. Coba lagi nanti.", 503)
			return
		}
		r.Body = http.MaxBytesReader(w, r.Body, 12<<10)
		if r.ParseForm() != nil {
			http.Error(w, "Formulir tidak valid.", 400)
			return
		}
		input := func(k string) string { return strings.TrimSpace(r.PostForm.Get(k)) }
		p := database.PrivacyRequest{Kind: input("kind"), Contact: input("contact"), PlayerRef: input("player"), Message: input("message")}
		addr, err := mail.ParseAddress(p.Contact)
		if err != nil || addr.Address != p.Contact || len(p.Contact) > 254 || utf8.RuneCountInString(p.PlayerRef) > 128 || utf8.RuneCountInString(p.Message) > 600 || (p.Kind != "delete" && p.Kind != "privacy") {
			http.Error(w, "Periksa kembali alamat email dan isian Anda.", 400)
			return
		}
		if err := inbox.EnqueuePrivacy(r.Context(), p); err != nil {
			http.Error(w, "Permintaan belum tersimpan. Coba lagi nanti.", 503)
			return
		}
		http.Redirect(w, r, "/privacy/received", http.StatusSeeOther)
	}))
	mux.HandleFunc("GET /privacy/received", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_, _ = w.Write([]byte(`<meta name="viewport" content="width=device-width,initial-scale=1"><title>Galatama Indonesia Online</title><main style="max-width:38rem;margin:10vh auto;padding:2rem;font:18px/1.5 system-ui;color:#00584e"><h1>Permintaan diterima</h1><p>Tim Galatama akan menghubungi Anda melalui email. Jika Anda meminta penghapusan akun, kami perlu memeriksa kepemilikan terlebih dahulu.</p><a href="/privacy">Kembali ke kebijakan privasi</a></main>`))
	})
	mux.HandleFunc("GET /api/v1/admin/privacy", inst.requireAdmin(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		if !ok {
			http.Error(w, "unavailable", 503)
			return
		}
		list, err := inbox.PrivacyQueue(r.Context())
		if err != nil {
			http.Error(w, "inbox unavailable", 503)
			return
		}
		writeJSON(w, 200, list)
	}))
	mux.HandleFunc("DELETE /api/v1/admin/privacy/{id}", inst.requireAdmin(func(w http.ResponseWriter, r *http.Request) {
		if !ok {
			http.Error(w, "unavailable", 503)
			return
		}
		if err := inbox.ResolvePrivacy(r.Context(), r.PathValue("id")); err != nil {
			http.Error(w, "unresolved", 409)
			return
		}
		w.WriteHeader(http.StatusNoContent)
	}))
}
