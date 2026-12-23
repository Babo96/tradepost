package store

import (
	"fmt"
	"strings"
)

// Item names are stored per client locale in items.names (a JSON object
// keyed by WoW locale codes such as enUS, deDE, zhCN, koKR), matched by item
// ID. items.name remains the English base name. Whatever locale a client
// uploads from is stored under that locale; website/API requests select a
// display locale and fall back to English when that translation is missing.

const (
	LocaleEnglish           = "enUS"
	LocaleSimplifiedChinese = "zhCN"
)

var defaultDisplayLocales = map[string]string{
	"en": "enUS",
	"de": "deDE",
	"fr": "frFR",
	"es": "esES",
	"pt": "ptBR",
	"it": "itIT",
	"ru": "ruRU",
	"ko": "koKR",
	"zh": "zhCN",
	"pl": "plPL",
	"cs": "csCZ",
	"tr": "trTR",
	"nl": "nlNL",
	"sv": "svSE",
	"da": "daDK",
	"fi": "fiFI",
	"nb": "nbNO",
	"ja": "jaJP",
}

// NormalizeItemLocale validates and normalizes a WoW client locale such as
// "enUS" or "zhCN". Unknown or malformed values return "".
func NormalizeItemLocale(locale string) string {
	locale = strings.TrimSpace(locale)
	if len(locale) != 4 {
		return ""
	}
	lang := strings.ToLower(locale[:2])
	region := strings.ToUpper(locale[2:])
	for _, r := range lang {
		if r < 'a' || r > 'z' {
			return ""
		}
	}
	for _, r := range region {
		if (r < 'A' || r > 'Z') && (r < '0' || r > '9') {
			return ""
		}
	}
	return lang + region
}

// NormalizeDisplayLocale accepts WoW locale codes (deDE) or browser language
// tags (de, de-DE, de_AT, zh-CN) and returns a canonical WoW-style locale.
func NormalizeDisplayLocale(raw string) string {
	raw = strings.TrimSpace(strings.ToLower(raw))
	if raw == "" {
		return ""
	}
	if len(raw) == 4 {
		if normalized := NormalizeItemLocale(raw); normalized != "" {
			// NormalizeItemLocale lowercases the language and uppercases the
			// region; both deDE and de-DE-like compact forms work here.
			if code := normalizeCompact(raw); code != "" {
				return code
			}
			return normalized
		}
	}
	raw = strings.ReplaceAll(raw, "_", "-")
	parts := strings.Split(raw, "-")
	lang := parts[0]
	if len(lang) != 2 {
		return ""
	}
	for _, r := range lang {
		if r < 'a' || r > 'z' {
			return ""
		}
	}
	region := ""
	if len(parts) > 1 && parts[1] != "" {
		reg := parts[1]
		if len(reg) < 2 {
			return ""
		}
		code := strings.ToUpper(reg[:2])
		for _, r := range code {
			if r < 'A' || r > 'Z' {
				return ""
			}
		}
		region = code
	}
	switch lang {
	case "en":
		if region == "GB" {
			return "enGB"
		}
		return "enUS"
	case "es":
		if region == "MX" || region == "US" {
			return "esMX"
		}
		return "esES"
	case "pt":
		if region == "PT" {
			return "ptPT"
		}
		return "ptBR"
	case "zh":
		if region == "TW" || region == "HK" || region == "MO" {
			return "zhTW"
		}
		return "zhCN"
	default:
		if def, ok := defaultDisplayLocales[lang]; ok {
			return def
		}
		if region != "" {
			return lang + region
		}
		return lang + "XX"
	}
}

func normalizeCompact(raw string) string {
	if len(raw) != 4 {
		return ""
	}
	lang := strings.ToLower(raw[:2])
	region := strings.ToUpper(raw[2:])
	for _, r := range lang {
		if r < 'a' || r > 'z' {
			return ""
		}
	}
	for _, r := range region {
		if (r < 'A' || r > 'Z') && (r < '0' || r > '9') {
			return ""
		}
	}
	return lang + region
}

// IsEnglishLocale reports whether a normalized locale is an English client.
func IsEnglishLocale(locale string) bool {
	locale = NormalizeItemLocale(locale)
	return strings.HasPrefix(locale, "en")
}

func marketRegion(market string) string {
	if idx := strings.IndexByte(market, ':'); idx > 0 {
		return market[:idx]
	}
	return market
}

// LocaleForMarket is the legacy fallback for companions/addons that do not
// send the client locale yet: CN uploads are Chinese, TW traditional Chinese,
// KR Korean, everything else English.
func LocaleForMarket(market string) string {
	switch marketRegion(market) {
	case "cn":
		return LocaleSimplifiedChinese
	case "tw":
		return "zhTW"
	case "kr":
		return "koKR"
	default:
		return LocaleEnglish
	}
}

// EnglishItemName picks the English display name from a names map, falling
// back to the legacy name column only for rows without any locale map yet.
func EnglishItemName(name string, names map[string]string) string {
	for _, key := range []string{"enUS", "enGB", "en"} {
		if value := strings.TrimSpace(names[key]); value != "" {
			return value
		}
	}
	if len(names) == 0 {
		return strings.TrimSpace(name)
	}
	return ""
}

// displayLocaleKeys returns the preferred lookup keys for a display locale,
// including same-language siblings (zhTW -> zhCN, esMX -> esES, ...).
func displayLocaleKeys(locale string) []string {
	locale = NormalizeDisplayLocale(locale)
	if locale == "" || IsEnglishLocale(locale) {
		return nil
	}
	keys := []string{locale}
	switch locale {
	case "zhTW":
		keys = append(keys, "zhCN")
	case "zhCN":
		keys = append(keys, "zhTW")
	case "esMX":
		keys = append(keys, "esES")
	case "esES":
		keys = append(keys, "esMX")
	case "ptPT":
		keys = append(keys, "ptBR")
	case "ptBR":
		keys = append(keys, "ptPT")
	}
	return keys
}

// DisplayItemName returns the item name in the requested user locale, falling
// back to English when no localization is available.
func DisplayItemName(name string, names map[string]string, locale string) string {
	for _, key := range displayLocaleKeys(locale) {
		if value := strings.TrimSpace(names[key]); value != "" {
			return value
		}
	}
	return EnglishItemName(name, names)
}

// englishItemNameSQL is the SQL counterpart of EnglishItemName for alias.
func englishItemNameSQL(alias string) string {
	return fmt.Sprintf(
		"COALESCE(NULLIF(%[1]s.names->>'enUS',''), NULLIF(%[1]s.names->>'enGB',''), NULLIF(%[1]s.names->>'en',''), CASE WHEN COALESCE(%[1]s.names,'{}'::jsonb) = '{}'::jsonb THEN %[1]s.name ELSE '' END)",
		alias,
	)
}

// displayNameSQL is the SQL counterpart of DisplayItemName: the requested
// locale's name if present, otherwise the English base name.
func displayNameSQL(alias, locale string) string {
	keys := displayLocaleKeys(locale)
	if len(keys) == 0 {
		return englishItemNameSQL(alias)
	}
	parts := make([]string, 0, len(keys)+1)
	for _, key := range keys {
		// Locale keys are normalized to [a-z]{2}[A-Z0-9]{2} before reaching
		// here, so embedding them in the JSON lookup is safe.
		parts = append(parts, fmt.Sprintf("NULLIF(%s.names->>'%s','')", alias, key))
	}
	parts = append(parts, englishItemNameSQL(alias))
	return "COALESCE(" + strings.Join(parts, ", ") + ")"
}

// localizedNameSearchSQL matches a substring in any stored localized name.
func localizedNameSearchSQL(alias, placeholder string) string {
	return fmt.Sprintf(
		"EXISTS (SELECT 1 FROM jsonb_each_text(%s.names) AS kv(key, value) WHERE kv.value ILIKE '%%' || %s || '%%')",
		alias, placeholder,
	)
}
