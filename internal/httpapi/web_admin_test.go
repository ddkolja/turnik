package httpapi

import (
	"context"
	"net/url"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/ddkolja/turnik/internal/admin"
	"github.com/ddkolja/turnik/internal/auth"
	"github.com/ddkolja/turnik/internal/profile"
	"github.com/ddkolja/turnik/internal/store/sqlcgen"
)

type adminAccounts struct{ fakeAccounts }

func (adminAccounts) ResolveUser(_ context.Context, ref string) (sqlcgen.User, error) {
	u := testUser
	u.IsAdmin = true
	return u, nil
}

type fakeAdmin struct {
	rows  []admin.ArchiveRow
	over  admin.Overview
	calls []string
}

func (f *fakeAdmin) Overview(_ context.Context, isAdmin bool) (admin.Overview, error) {
	if !isAdmin {
		return admin.Overview{}, admin.ErrForbidden
	}
	return f.over, nil
}

func (f *fakeAdmin) Archive(_ context.Context, isAdmin bool) ([]admin.ArchiveRow, error) {
	if !isAdmin {
		return nil, admin.ErrForbidden
	}
	return f.rows, nil
}

func (f *fakeAdmin) SetArchived(_ context.Context, isAdmin bool, kind string, id uuid.UUID, archived bool, reason string) error {
	if !isAdmin {
		return admin.ErrForbidden
	}
	f.calls = append(f.calls, kind+" "+id.String()+" "+reason)
	return nil
}

func TestWebAdmin_ArchiveHiddenFromNonAdmin(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	f := &fakeAdmin{}
	h := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: xssCatalog{}, Admin: f, Profiles: &fakeProfiles{p: profile.Profile{}}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	c := "session_token=" + tok
	if w := get(h, "/admin/archive", c); w.Code != 404 {
		t.Fatalf("обычному человеку /admin/archive — 404, пришло %d", w.Code)
	}
	id := uuid.New().String()
	w := postForm(h, "/admin/archive", url.Values{"kind": {"workout"}, "id": {id}, "archived": {"1"}}, c, map[string]string{"Origin": "http://example.com"})
	if w.Code != 404 || len(f.calls) != 0 {
		t.Fatalf("обычный человек не архивирует: %d %v", w.Code, f.calls)
	}
}

func TestWebAdmin_ArchiveListAndToggle(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	id := uuid.New()
	f := &fakeAdmin{rows: []admin.ArchiveRow{
		{ID: id, Kind: "workout", Name: "<b>Старая</b>", Meta: "5 · 2", Archived: true, Reason: "Дубль"},
		{ID: uuid.New(), Kind: "routine", Name: "Разминка", Meta: "разминка · 8"},
	}}
	h := New(Deps{Accounts: adminAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: xssCatalog{}, Admin: f, Profiles: &fakeProfiles{p: profile.Profile{}}, Signer: signer})
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	c := "session_token=" + tok
	w := get(h, "/admin/archive", c)
	if w.Code != 200 {
		t.Fatalf("админу страница открывается: %d", w.Code)
	}
	body := w.Body.String()
	if strings.Contains(body, "<b>Старая</b>") || !strings.Contains(body, "&lt;b&gt;Старая&lt;/b&gt;") {
		t.Fatal("название должно экранироваться")
	}
	if !strings.Contains(body, "Дубль") || !strings.Contains(body, "Разминка") {
		t.Fatal("в списке нет причины или набора")
	}
	if w := postForm(h, "/admin/archive", url.Values{"kind": {"workout"}, "id": {id.String()}, "archived": {"0"}}, c, map[string]string{"Sec-Fetch-Site": "cross-site"}); w.Code != 403 {
		t.Fatalf("межсайтовый запрос — 403, пришло %d", w.Code)
	}
	w = postForm(h, "/admin/archive", url.Values{"kind": {"workout"}, "id": {id.String()}, "archived": {"1"}, "reason": {"Дубль"}}, c, nil)
	if w.Code != 303 || w.Header().Get("Location") != "/admin/archive" || len(f.calls) != 1 || f.calls[0] != "workout "+id.String()+" Дубль" {
		t.Fatalf("архивация: %d %s %v", w.Code, w.Header().Get("Location"), f.calls)
	}
	if w := postForm(h, "/admin/archive", url.Values{"kind": {"workout"}, "id": {"не-uuid"}, "archived": {"1"}}, c, nil); w.Code != 404 {
		t.Fatalf("плохой id — 404, пришло %d", w.Code)
	}
}

func TestWebAdmin_Overview(t *testing.T) {
	signer := auth.NewSigner([]byte("k"))
	f := &fakeAdmin{over: admin.Overview{Users: 12, Sessions: 340, TotalMin: 5400, Top: []admin.Top{{Name: "<i>Топ</i>", N: 7}}, Recent: []admin.Recent{{Name: "Круг", Who: "Аня"}}}}
	tok, _ := signer.Sign(testUser.ID.String(), auth.KindSession)
	c := "session_token=" + tok
	user := New(Deps{Accounts: fakeAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: xssCatalog{}, Admin: f, Profiles: &fakeProfiles{p: profile.Profile{}}, Signer: signer})
	if w := get(user, "/admin", c); w.Code != 404 {
		t.Fatalf("обычному человеку /admin — 404, пришло %d", w.Code)
	}
	h := New(Deps{Accounts: adminAccounts{}, Sessions: &fakeSessions{seen: map[string]bool{}}, Catalog: xssCatalog{}, Admin: f, Profiles: &fakeProfiles{p: profile.Profile{}}, Signer: signer})
	w := get(h, "/admin", c)
	if w.Code != 200 {
		t.Fatalf("админу сводка открывается: %d", w.Code)
	}
	b := w.Body.String()
	for _, want := range []string{"340", "&lt;i&gt;Топ&lt;/i&gt;", "Аня", `href="/admin/archive"`} {
		if !strings.Contains(b, want) {
			t.Fatalf("в сводке нет %q", want)
		}
	}
	if strings.Contains(b, "<i>Топ</i>") {
		t.Fatal("название не экранировано")
	}
}
