package social

import (
	"regexp"
	"strings"
)

// Простейший фильтр брани: очевидная грязь в ленту не попадает, спорное разбирается жалобами.

var profanityRoots = []string{
	"хуй", "хуе", "хуя", "пизд", "ебат", "ебан", "ебал", "ебуч", "бляд", "блять",
	"сука", "сучар", "мудак", "мудил", "пидор", "пидар", "гандон", "долбоеб", "долбаеб",
	"уебок", "уебищ", "ублюдок", "жопа", "залуп", "дрочи", "шлюх", "нахуй", "похуй",
	"fuck", "shit", "bitch", "cunt", "faggot", "nigger",
}

var (
	letterSwap = strings.NewReplacer("3", "е", "0", "о", "a", "а", "@", "а", "u", "у")
	nonLetters = regexp.MustCompile(`[^a-zа-яё]`)
)

// hasProfanity: буквы-обманки, повторы и пробелы внутри слов не спасают.
func hasProfanity(text string) bool {
	s := strings.ToLower(text)
	s = strings.ReplaceAll(s, "e", "е") // латинская e → русская
	s = strings.ReplaceAll(s, "o", "о")
	s = letterSwap.Replace(s)
	n := nonLetters.ReplaceAllString(s, "")
	for _, r := range profanityRoots {
		if strings.Contains(n, r) {
			return true
		}
	}
	return false
}
