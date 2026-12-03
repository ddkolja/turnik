// Package i18n — английский текст интерфейса сайта. Словари перенесены из старого приложения и привязаны
// к русскому тексту: что есть в словаре — переводится, остальное (в том числе то, что написал пользователь) остаётся как есть.
package i18n

import (
	"bytes"
	_ "embed"
	"encoding/json"
	"html"
	"strings"
	"sync/atomic"

	xhtml "golang.org/x/net/html"
)

//go:embed en.json
var raw []byte

//go:embed extra.json
var extraRaw []byte // переводы новых страниц, которых не было в старом приложении

type tmpl struct {
	ru, en  []string
	numeric bool // переменные — только числа и знаки: шаблон про единицы («2 тренировки»), а не про любой текст
}

var (
	ui        map[string]string
	templates []tmpl
	catalog   map[string]string
	errs      map[string]string
	legal     map[string]string
)

func init() {
	var d struct {
		UI        map[string]string `json:"ui"`
		Templates [][][]string      `json:"templates"`
		Catalog   map[string]string `json:"catalog"`
		Errors    map[string]string `json:"errors"`
		Legal     map[string]string `json:"legal"`
	}
	if err := json.Unmarshal(raw, &d); err != nil {
		panic("i18n: en.json: " + err.Error()) // встроенный файл битым быть не может: ловится тестом при сборке
	}
	ui, catalog, errs, legal = d.UI, d.Catalog, d.Errors, d.Legal
	var x struct {
		UI        map[string]string `json:"ui"`
		Templates [][][]string      `json:"templates"`
	}
	if err := json.Unmarshal(extraRaw, &x); err != nil {
		panic("i18n: extra.json: " + err.Error())
	}
	for k, v := range x.UI {
		ui[k] = v
	}
	d.Templates = append(x.Templates, d.Templates...) // свои шаблоны проверяются первыми
	for _, t := range d.Templates {
		if (len(t) == 2 || len(t) == 3) && len(t[0]) == len(t[1]) && len(t[0]) >= 2 {
			templates = append(templates, tmpl{ru: t[0], en: t[1], numeric: len(t) == 3})
		}
	}
}

// T переводит одну строку: точное совпадение, затем без пробелов по краям (пробелы возвращаются на место),
// затем шаблоны с подставляемыми числами и именами.
func T(s string) string {
	if v, ok := ui[s]; ok {
		return v
	}
	if t := parts(s); t != s { // составная строка переводится по кускам, иначе шаблон вида «… мин» съест её целиком
		return t
	}
	return one(s)
}

// parts переводит строку вида «20 мин · сложность 3» по кускам между «·» и «•».
func parts(s string) string {
	if !strings.ContainsAny(s, "·•") {
		return s
	}
	var b strings.Builder
	changed, start := false, 0
	flush := func(end int) {
		piece := s[start:end]
		if t := one(piece); t != piece {
			changed = true
			piece = t
		}
		b.WriteString(piece)
	}
	for i, r := range s {
		if r == '·' || r == '•' {
			flush(i)
			b.WriteRune(r)
			start = i + len(string(r))
		}
	}
	flush(len(s))
	if !changed {
		return s
	}
	return b.String()
}

func one(s string) string {
	if s == "" {
		return s
	}
	if v, ok := ui[s]; ok {
		return v
	}
	core := strings.TrimSpace(s)
	if core == "" {
		return s
	}
	lead, trail := s[:strings.Index(s, core)], s[strings.Index(s, core)+len(core):]
	if v, ok := ui[core]; ok {
		return lead + v + trail
	}
	if v, ok := fromTemplate(core); ok {
		return lead + v + trail
	}
	return s
}

// fromTemplate: русская строка собрана из кусков вокруг переменных («5 мин назад» = "" + 5 + " мин назад").
func fromTemplate(s string) (string, bool) {
	for _, t := range templates {
		vars, ok := match(s, t.ru)
		if !ok || !trustworthy(t.ru, vars, t.numeric) {
			continue
		}
		var b strings.Builder
		for i, p := range t.en {
			b.WriteString(p)
			if i < len(vars) {
				b.WriteString(vars[i])
			}
		}
		return b.String(), true
	}
	return "", false
}

// trustworthy: шаблон со словом-опорой надёжен, когда в переменной есть цифра («5 мин назад», «Май 2026»); без цифры
// нужна длинная опора («Не указан …»), иначе он съест любое название на «… подряд» или «… с».
func trustworthy(parts, vars []string, numeric bool) bool {
	anchor := 0
	for _, p := range parts {
		anchor += len([]rune(strings.TrimSpace(p)))
	}
	digits, onlyNumbers := false, true
	for _, v := range vars {
		if strings.ContainsAny(v, "0123456789") {
			digits = true
		}
		if strings.Trim(v, "0123456789.,:/+-–− ") != "" {
			onlyNumbers = false
		}
	}
	switch {
	case numeric:
		return onlyNumbers
	case onlyNumbers:
		return true
	case digits:
		return anchor >= 3
	}
	return anchor >= 8
}

func match(s string, parts []string) ([]string, bool) {
	if !strings.HasPrefix(s, parts[0]) || !strings.HasSuffix(s, parts[len(parts)-1]) || len(s) < len(parts[0])+len(parts[len(parts)-1]) {
		return nil, false
	}
	rest := s[len(parts[0]) : len(s)-len(parts[len(parts)-1])]
	var vars []string
	for _, p := range parts[1 : len(parts)-1] {
		i := strings.Index(rest, p)
		if i < 0 || (p == "" && len(vars) > 0) {
			return nil, false
		}
		vars = append(vars, rest[:i])
		rest = rest[i+len(p):]
	}
	vars = append(vars, rest)
	for _, v := range vars {
		if v == "" {
			return nil, false
		}
	}
	return vars, true
}

var fromDB atomic.Pointer[map[string]string]

// SetCatalog подставляет переводы из базы (английские названия и описания каталога); они важнее встроенных.
func SetCatalog(m map[string]string) { fromDB.Store(&m) }

// Catalog переводит название, описание или подсказку из каталога (упражнения, тренировки).
func Catalog(s string) string {
	if m := fromDB.Load(); m != nil {
		if v, ok := (*m)[s]; ok {
			return v
		}
	}
	if v, ok := catalog[s]; ok {
		return v
	}
	return s
}

// Error переводит сообщение об ошибке.
func Error(s string) string {
	if v, ok := errs[s]; ok {
		return v
	}
	if v, ok := fromTemplate(s); ok {
		return v
	}
	return s
}

// Legal переводит заголовок и абзацы юридических страниц.
func Legal(s string) string {
	if v, ok := legal[s]; ok {
		return v
	}
	return s
}

var textAttrs = map[string]bool{"placeholder": true, "aria-label": true, "title": true, "alt": true}

// HTML переводит готовую страницу: текст между тегами и подписи в атрибутах (placeholder, aria-label, title, alt,
// value у кнопок). Скрипты, стили, поля ввода и адреса не трогаются, разметка остаётся прежней.
func HTML(page []byte) []byte {
	z := xhtml.NewTokenizer(bytes.NewReader(page))
	var out bytes.Buffer
	inTitle := false
	skip := "" // внутри script, style или textarea текст не переводим
	for {
		tt := z.Next()
		if tt == xhtml.ErrorToken {
			return out.Bytes()
		}
		rawTok := z.Raw()
		switch tt {
		case xhtml.TextToken:
			if skip != "" {
				out.Write(rawTok)
				continue
			}
			src := html.UnescapeString(string(rawTok))
			if tr := translateText(src, inTitle); tr != src {
				out.WriteString(html.EscapeString(tr))
			} else {
				out.Write(rawTok)
			}
		case xhtml.StartTagToken, xhtml.SelfClosingTagToken:
			tok := z.Token()
			inTitle = tok.Data == "title"
			if tt == xhtml.StartTagToken && (tok.Data == "script" || tok.Data == "style" || tok.Data == "textarea") {
				skip = tok.Data
			}
			changed := false
			isButton := false
			for _, a := range tok.Attr {
				if a.Key == "type" && (a.Val == "submit" || a.Val == "button") {
					isButton = true
				}
			}
			for i, a := range tok.Attr {
				if textAttrs[a.Key] || (a.Key == "value" && tok.Data == "input" && isButton) {
					if v := textOrCatalog(a.Val); v != a.Val {
						tok.Attr[i].Val, changed = v, true
					}
				}
			}
			if changed {
				out.WriteString(tok.String())
			} else {
				out.Write(rawTok)
			}
		case xhtml.EndTagToken:
			inTitle = false
			if name, _ := z.TagName(); skip != "" && string(name) == skip {
				skip = ""
			}
			out.Write(rawTok)
		default:
			out.Write(rawTok)
		}
	}
}

// translateText: у заголовка вкладки хвост « — Turnik» отделяется, иначе название страницы принимается за имя в шаблоне «Тренировки Ивана».
func translateText(s string, title bool) string {
	if title {
		if head, ok := strings.CutSuffix(s, " — Turnik"); ok {
			return T(head) + " — Turnik"
		}
	}
	return textOrCatalog(s)
}

// textOrCatalog: сначала словарь интерфейса, затем названия и описания каталога (упражнения, тренировки, программы).
func textOrCatalog(s string) string {
	if t := T(s); t != s {
		return t
	}
	core := strings.TrimSpace(s)
	if core == "" {
		return s
	}
	if v := Catalog(core); v != core {
		return strings.Replace(s, core, v, 1)
	}
	if head, ok := strings.CutSuffix(core, " ★"); ok { // звёздочка у любимых наборов
		if v := Catalog(head); v != head {
			return strings.Replace(s, core, v+" ★", 1)
		}
	}
	return s
}
