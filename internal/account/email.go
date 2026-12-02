// Package account содержит правила учётных записей: нормализация почты и
// защита от дублей (ADR-0007).
package account

import (
	"errors"
	"fmt"
	"strings"

	"golang.org/x/text/unicode/norm"
)

// ErrInvalidEmail возвращается, когда строка не похожа на адрес почты.
var ErrInvalidEmail = errors.New("некорректный адрес почты")

const applePrivateRelayDomain = "privaterelay.appleid.com"

// NormalizeEmail приводит адрес к виду для сравнения: обрезает пробелы,
// переводит в нижний регистр и в форму Unicode NFC. Точки и «+»-метки в
// локальной части НЕ меняются: заранее неизвестно, что у провайдера это один ящик.
func NormalizeEmail(raw string) (string, error) {
	s := norm.NFC.String(strings.ToLower(strings.TrimSpace(raw)))
	local, domain, ok := strings.Cut(s, "@")
	if !ok || local == "" || domain == "" || strings.Contains(domain, "@") {
		return "", fmt.Errorf("%w: %q", ErrInvalidEmail, raw)
	}
	return s, nil
}

// IsApplePrivateRelay сообщает, что адрес скрыт сервисом Apple. Такой адрес
// не считается признаком совпадения людей: у одного человека он разный для разных приложений.
func IsApplePrivateRelay(normalized string) bool {
	_, domain, ok := strings.Cut(normalized, "@")
	return ok && domain == applePrivateRelayDomain
}
